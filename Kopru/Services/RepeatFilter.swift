import Foundation

/// Matches newly recognized text against the latest conversation line and its translation so the
/// opt-in "skip repeated lines" setting can ignore echoes — someone reading or playing the
/// translation back into the microphone would otherwise be translated right back.
enum RepeatFilter {
    enum Match: String, Equatable {
        case lastMessage = "last message"
        case lastTranslation = "last translation"
    }

    /// A fragment must span at least this many words before it counts as a repeat. Shorter
    /// phrases (e.g. "thank you") are too common to treat as echoes on their own.
    private static let minimumFragmentTokens = 3
    private static let fuzzyThreshold = 0.82
    private static let shortThreshold = 0.90
    /// A two-word tail of the previous line only counts when it is long enough to be distinctive
    /// (e.g. the last words of a played translation that was cut off mid-sentence).
    private static let minimumShortTailCharacters = 12
    private static let shortTailThreshold = 0.85
    /// A longer tail considered during live partials needs at least this many characters.
    private static let minimumTailCharacters = 15

    /// Returns whether `text` repeats the last message or its translation.
    static func match(_ text: String, lastMessage: String, lastTranslation: String?) -> Match? {
        let candidate = tokens(in: text)
        guard !candidate.isEmpty else { return nil }
        if repeats(candidate, reference: tokens(in: lastMessage)) {
            return .lastMessage
        }
        if let lastTranslation, repeats(candidate, reference: tokens(in: lastTranslation)) {
            return .lastTranslation
        }
        return nil
    }

    /// Live partials arrive while someone is still speaking, so an echo of the previous line or
    /// its translation shows up either as a prefix (reading or playing from the start) or as the
    /// tail (leftover words after playback was cut off mid-sentence). Returns true while the
    /// partial still looks like an echo; if the speaker continues with something new, the partial
    /// stops matching and the live card reappears.
    static func isEchoInProgress(_ text: String, lastMessage: String, lastTranslation: String?) -> Bool {
        let candidate = tokens(in: text)
        guard candidate.count >= 2 else { return false }
        let message = tokens(in: lastMessage)
        if prefixMatches(candidate, reference: message) || tailMatches(candidate, reference: message) {
            return true
        }
        if let lastTranslation {
            let translation = tokens(in: lastTranslation)
            if prefixMatches(candidate, reference: translation)
                || tailMatches(candidate, reference: translation) {
                return true
            }
        }
        return false
    }

    // MARK: - Normalization

    /// Lowercased, diacritic-folded, punctuation-free words. Folding keeps Turkish letters
    /// comparable across recognizers (`İstanbul'u`, `istanbulu`, `Istanbul` all become
    /// `istanbulu` / `istanbul`) so punctuation and casing differences never hide an echo.
    private static func tokens(in text: String) -> [String] {
        var normalized = text
            .folding(
                options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            .lowercased()
        // Turkish dotless ı survives diacritic folding; treat it like i so both spellings meet.
        normalized = normalized.replacingOccurrences(of: "ı", with: "i")
        // Join apostrophe forms into one word: "İstanbul'u" → "istanbulu", "don't" → "dont".
        normalized = normalized
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
        return normalized
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    // MARK: - Whole utterances

    private static func repeats(_ candidate: [String], reference: [String]) -> Bool {
        guard !candidate.isEmpty, !reference.isEmpty else { return false }
        if candidate == reference { return true }

        let candidateText = candidate.joined(separator: " ")
        let referenceText = reference.joined(separator: " ")
        let whole = similarity(candidateText, referenceText)
        // A repeat may lose a few words to recognition, but it may not grow by a new sentence:
        // repeating a line and then adding something new is new speech and must not be skipped.
        let lengthDelta = candidate.count - reference.count
        let maxShorter = max(1, reference.count / 5)

        // Whole-line repeats tolerate small recognition differences. Very short lines stay strict
        // because a single changed word is most of the text there.
        if candidate.count <= 2 || reference.count <= 2 {
            if lengthDelta == 0, whole >= shortThreshold { return true }
        } else if lengthDelta <= 1, lengthDelta >= -maxShorter, whole >= fuzzyThreshold {
            return true
        }

        // A long translation played aloud can be split into several recognized utterances at
        // sentence pauses or the 10 s cut, so a substantial fragment of the previous line also
        // counts — even a short tail like "… konuşabileceğimizi düşünüyordum". A longer utterance
        // that merely contains the previous line is new speech and is not skipped.
        let m = candidate.count
        if m == 2 {
            return tailMatches(candidate, reference: reference)
        }
        guard m >= minimumFragmentTokens, m <= reference.count else { return false }
        let windowSizes = max(1, m - 1)...min(reference.count, m + 1)
        return bestWindowSimilarity(candidate: candidateText, windowSizes: windowSizes, tokens: reference) >= fuzzyThreshold
    }

    // MARK: - Live prefixes

    private static func prefixMatches(_ candidate: [String], reference: [String]) -> Bool {
        guard candidate.count >= 2, !reference.isEmpty else { return false }
        let m = candidate.count
        if m <= reference.count, Array(reference.prefix(m)) == candidate {
            return true
        }
        let lower = max(1, m - 1)
        let upper = min(reference.count, m + 1)
        guard lower <= upper else { return false }

        let candidateText = candidate.joined(separator: " ")
        let threshold = m <= 2 ? shortThreshold : fuzzyThreshold
        for windowSize in lower...upper {
            let prefix = reference.prefix(windowSize).joined(separator: " ")
            if similarity(candidateText, prefix) >= threshold { return true }
        }
        return false
    }

    /// Matches a short candidate against the end of a reference. Used for two-word fragments and
    /// for live partials of a cut-off playback tail.
    private static func tailMatches(_ candidate: [String], reference: [String]) -> Bool {
        let m = candidate.count
        guard m >= 2, !reference.isEmpty else { return false }
        let characters = candidate.reduce(0) { $0 + $1.count }
        let threshold: Double
        if m == 2 {
            guard characters >= minimumShortTailCharacters else { return false }
            threshold = shortTailThreshold
        } else {
            guard characters >= minimumTailCharacters else { return false }
            threshold = fuzzyThreshold
        }
        let lower = max(1, m - 1)
        let upper = min(reference.count, m + 1)
        guard lower <= upper else { return false }
        let candidateText = candidate.joined(separator: " ")
        for windowSize in lower...upper {
            let suffix = reference.suffix(windowSize).joined(separator: " ")
            if similarity(candidateText, suffix) >= threshold { return true }
        }
        return false
    }

    // MARK: - Similarity

    private static func bestWindowSimilarity(
        candidate: String,
        windowSizes: ClosedRange<Int>,
        tokens: [String]
    ) -> Double {
        var best = 0.0
        for windowSize in windowSizes {
            guard windowSize <= tokens.count else { continue }
            for start in 0...(tokens.count - windowSize) {
                let window = tokens[start..<start + windowSize].joined(separator: " ")
                best = max(best, similarity(candidate, window))
                if best >= 1 { return best }
            }
        }
        return best
    }

    /// Character-level similarity in `0...1` (`1` means identical).
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a)
        let y = Array(b)
        if x.isEmpty && y.isEmpty { return 1 }
        if x.isEmpty || y.isEmpty { return 0 }
        let distance = levenshtein(x, y)
        return 1 - Double(distance) / Double(max(x.count, y.count))
    }

    private static func levenshtein(_ x: [Character], _ y: [Character]) -> Int {
        guard !x.isEmpty else { return y.count }
        guard !y.isEmpty else { return x.count }
        var previous = Array(0...y.count)
        var current = Array(repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            current[0] = i
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,          // deletion
                    current[j - 1] + 1,       // insertion
                    previous[j - 1] + cost    // substitution
                )
            }
            swap(&previous, &current)
        }
        return previous[y.count]
    }
}
