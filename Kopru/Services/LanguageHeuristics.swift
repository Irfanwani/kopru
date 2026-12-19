import Foundation
import Speech

/// Text-level signals that help decide which of the two simultaneous recognizers heard the speaker.
enum LanguageHeuristics {
    struct TextFeatures {
        let tokens: [String]
        let turkishLetters: Int
        let turkishHits: Int
        let englishHits: Int
        var wordCount: Int { tokens.count }
    }

    struct FinalResolution {
        let language: CallLanguage
        let text: String
        let confidence: Double
    }

    struct LiveChoice {
        let language: CallLanguage
        let text: String
    }

    private static let turkishLocale = Locale(identifier: "tr_TR")

    private static let tokenRegex: NSRegularExpression = {
        // Unicode letters, with optional internal apostrophe (İstanbul'u, don't).
        try! NSRegularExpression(pattern: "[\\p{L}]+(?:['’][\\p{L}]+)?")
    }()

    private static let turkishLetters: Set<Unicode.Scalar> = Set(
        "ğşıöçüâîûĞŞİÖÇÜÂÎÛ".unicodeScalars
    )

    private static let turkishWords: Set<String> = [
        "merhaba", "selam", "günaydın", "iyi", "akşamlar", "geceler", "hoşça", "hoşçakal", "kal",
        "görüşürüz", "görüşmek", "nasılsın", "nasılsınız", "nasıl", "teşekkür", "teşekkürler",
        "ederim", "sağol", "sağolun", "evet", "hayır", "tamam", "tamamdır", "peki", "lütfen",
        "özür", "affedersin", "affedersiniz", "ben", "beni", "bana", "benim", "sen", "seni",
        "sana", "senin", "siz", "sizi", "size", "sizin", "biz", "bizi", "bize", "bizim", "bu",
        "bunu", "bunun", "bunlar", "şu", "şunu", "şunun", "o", "onu", "onun", "onlar", "var",
        "yok", "için", "ama", "fakat", "çünkü", "ve", "veya", "ya", "bir", "iki", "üç", "çok",
        "az", "daha", "en", "ne", "neden", "niçin", "niye", "nerede", "nereye", "nereden",
        "neresi", "nerelisin", "nerelisiniz", "kim", "kime", "kimi", "kaç", "zaman", "bugün",
        "yarın", "dün", "şimdi", "sonra", "önce", "sabah", "akşam", "gece", "hafta", "hafta",
        "sonu", "sonunda", "plan", "planı", "planım", "planımız", "planlar", "planları",
        "planlarım", "planlarımız", "hakkında", "konuşmak", "konuşabiliriz", "konuşalım",
        "konuşuyorum", "tanıştığımıza", "tanışmak", "tanıştım", "sevindim", "memnun", "oldum",
        "istiyorum", "isterim", "istersen", "istiyorsun", "istemek", "gitmek", "gidelim",
        "gidiyorum", "gelmek", "gelelim", "geliyorum", "yemek", "yemekleri", "yiyelim", "içmek",
        "kahve", "çay", "su", "ev", "evde", "iş", "işte", "okul", "arkadaş", "arkadaşım", "aile",
        "anne", "baba", "kardeş", "sevgili", "aşk", "güzel", "harika", "mükemmel", "kötü",
        "büyük", "küçük", "yeni", "eski", "doğru", "yanlış", "belki", "tabii", "tabi",
        "gerçekten", "kesinlikle", "aynen", "anladım", "anlamadım", "anlıyorum", "biliyorum",
        "bilmiyorum", "düşünüyorum", "sanıyorum", "galiba", "herhalde", "şey", "işte", "değil",
        "misin", "mısın", "musun", "müsün", "misiniz", "mısınız", "musunuz", "müsünüz",
        "neredesin", "kaç", "yaşında", "adın", "ismin", "ismim", "adım", "yapmak", "yapıyorum",
        "yapalım", "yaparız", "yerleri", "yer", "ziyaret", "etmek", "ediyorum", "tavsiye",
        "edersin", "edersiniz", "önerir", "önerirsin", "söylemek", "söyle", "söylüyorum",
        "dinlemek", "dinliyorum", "anlamak", "yardım", "edebilir", "edebilirsin", "görünüyor",
        "görünüyor", "gelecek", "yaz", "kış", "bahar", "sonbahar", "tatil", "yolculuk", "uçak",
        "otobüs", "telefon", "numara", "mesaj", "arama", "arıyorum", "aradım", "meşgul",
        "kendine", "bak", "dikkat", "et", "kolay", "gelsin", "geçmiş", "olsun", "kutlu", "mutlu",
        "yıllar", "doğum", "günü", "bayram", "sevgililer", "günün", "geçti", "geçiyor", "geldin",
        "geldiniz", "hoş", "geldiniz", "görüşürüz", "başka", "başlamak", "başlayalım", "hazır",
        "hazırım", "musun", "bekle", "bekliyorum", "hemen", "sonra", "şimdi", "nerede",
        "yaşıyorum", "oturuyorum", "çalışıyorum", "seviyorum", "sevmiyorum", "anlat",
        "anlatıyorum", "hikaye", "film", "müzik", "şarkı", "kitap", "okumak", "oyun", "hava",
        "güneşli", "yağmurlu", "sıcak", "soğuk", "deniz", "şehir", "köy", "ülke", "Türkiye",
        "türkiye", "türkçe", "türk", "ingilizce", "ingiliz", "amerika", "istanbul", "ankara",
        "izmir", "gelin", "buyurun", "efendim", "canım", "tatlım", "kanka", "abicim", "abla",
        "abi", "kardeşim", "hocam", "inşallah", "maşallah", "Allah", "allah", "yani", "hani",
        "işte", "diye", "diyecektim", "sanki", "madem", "halbuki", "oysa", "üzere", "karşı",
        "tarafından", "kadar", "gibi", "göre", "rağmen", "birlikte", "beraber", "yalnız", "tek",
        "başka", "diğer", "her", "herkes", "hiç", "hiçbir", "bazı", "birçok", "birkaç", "tüm",
        "bütün", "kendi", "kendim", "kendisi", "birbirimizi", "birbirimize", "seninle", "benimle",
        "onunla", "bununla", "şununla", "nerede", "neredeysen", "burada", "orada", "şurada"
    ]

    private static let englishWords: Set<String> = [
        "the", "be", "to", "of", "and", "a", "in", "that", "have", "it", "for", "not", "on",
        "with", "he", "as", "you", "do", "at", "this", "but", "his", "by", "from", "they", "we",
        "say", "her", "she", "or", "an", "will", "my", "one", "all", "would", "there", "their",
        "what", "so", "up", "out", "if", "about", "who", "get", "which", "go", "me", "when",
        "make", "can", "like", "time", "no", "just", "him", "know", "take", "into", "could",
        "some", "them", "see", "other", "than", "then", "now", "look", "only", "come", "its",
        "over", "also", "back", "after", "use", "two", "how", "our", "work", "first", "well",
        "way", "even", "new", "want", "because", "any", "these", "give", "day", "most", "us",
        "is", "are", "was", "were", "am", "been", "has", "had", "did", "does", "doing", "don't",
        "i'm", "i'd", "i'll", "i've", "it's", "that's", "let's", "we're", "you're", "they're",
        "can't", "won't", "didn't", "doesn't", "isn't", "aren't", "wasn't", "weren't", "couldn't",
        "wouldn't", "shouldn't", "haven't", "hasn't", "hadn't", "hello", "hi", "hey", "yes",
        "yeah", "yep", "okay", "ok", "thanks", "thank", "please", "sorry", "good", "great",
        "nice", "love", "really", "very", "much", "think", "thinking", "thought", "feel",
        "happy", "glad", "meet", "meeting", "finally", "far", "grab", "dinner", "tonight",
        "talk", "talking", "plans", "plan", "weekend", "sounds", "sound", "visit", "summer",
        "places", "place", "recommend", "morning", "afternoon", "evening", "night", "today",
        "tomorrow", "yesterday", "bye", "goodbye", "welcome", "sure", "right", "fine", "cool",
        "awesome", "great", "wonderful", "excited", "amazing", "beautiful", "friend", "friends",
        "family", "mother", "father", "brother", "sister", "food", "eat", "drink", "coffee",
        "tea", "water", "home", "house", "school", "work", "job", "name", "live", "living",
        "from", "where", "when", "why", "who", "what", "how", "old", "years", "year", "speak",
        "speaking", "english", "turkish", "turkey", "istanbul", "america", "call", "phone",
        "number", "message", "later", "soon", "already", "still", "yet", "ever", "never",
        "always", "often", "sometimes", "maybe", "probably", "definitely", "absolutely",
        "exactly", "actually", "basically", "literally", "anyway", "anywhere", "something",
        "anything", "nothing", "everything", "someone", "anyone", "everyone", "together",
        "another", "around", "before", "between", "both", "each", "enough", "little", "many",
        "more", "much", "must", "need", "off", "once", "own", "same", "should", "since", "such",
        "through", "too", "under", "until", "while", "without", "world", "best", "better",
        "big", "small", "long", "short", "high", "low", "hot", "cold", "warm", "sunny", "rainy",
        "weather", "city", "country", "trip", "travel", "flight", "bus", "car", "movie", "music",
        "song", "book", "read", "reading", "game", "play", "cook", "cooking", "restaurant",
        "lunch", "breakfast", "hungry", "thirsty", "tired", "busy", "free", "ready", "wait",
        "waiting", "listen", "listening", "understand", "understanding", "help", "explain",
        "story", "tell", "ask", "answer", "question", "idea", "problem", "thing", "things",
        "stuff", "lot", "bit", "kind", "sort", "part", "fun", "funny", "interesting", "special"
    ]

    // MARK: - Features

    static func tokens(in text: String) -> [String] {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        return tokenRegex.matches(in: text, range: range).map { ns.substring(with: $0.range) }
    }

    static func features(_ text: String, language: CallLanguage) -> TextFeatures {
        let rawTokens = tokens(in: text)
        let trHits = rawTokens.reduce(into: 0) { count, token in
            let lowered = token.lowercased(with: turkishLocale)
            if turkishWords.contains(lowered) {
                count += 1
            } else if let base = lowered.split(separator: "'").first, turkishWords.contains(String(base)) {
                // "İstanbul'u", "Ankara'ya" — the suffix isn't in the list, the stem is.
                count += 1
            }
        }
        let enHits = rawTokens.reduce(into: 0) { count, token in
            if englishWords.contains(token.lowercased()) { count += 1 }
        }
        let trLetters = text.unicodeScalars.reduce(into: 0) { count, scalar in
            if turkishLetters.contains(scalar) { count += 1 }
        }
        return TextFeatures(tokens: rawTokens, turkishLetters: trLetters, turkishHits: trHits, englishHits: enHits)
    }

    static func hasLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }

    static func wordCount(_ text: String) -> Int {
        tokens(in: text).count
    }

    // MARK: - Text cleanup

    static func collapseWhitespace(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func repairTurkishCasing(_ text: String) -> String {
        let parts = text.split(separator: " ", omittingEmptySubsequences: true)
        let repaired = parts.map { part -> String in
            let token = String(part)
            let letters = token.filter { $0.isLetter }
            guard letters.count >= 4, let first = letters.first, first.isLowercase else { return token }
            let hasInnerUppercase = letters.dropFirst().contains { $0.isUppercase }
            guard hasInnerUppercase else { return token }
            // The Turkish dictation model occasionally emits things like "tANIştIğıMıZa".
            return token.lowercased(with: turkishLocale)
        }
        return repaired.joined(separator: " ")
    }

    private static func capitalizeFirst(_ text: String, language: CallLanguage) -> String {
        guard let first = text.first, first.isLetter else { return text }
        return String(first).uppercased(with: language.locale) + text.dropFirst()
    }

    /// Removes spaces that recognizers sometimes leave before punctuation.
    private static func tightenPunctuation(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+([,.!?;:])", with: "$1", options: .regularExpression)
    }

    /// Cleanup for a finalized segment: whitespace, edges, casing. Keeps terminal `.?!` because
    /// question marks and sentence breaks measurably help translation quality.
    static func cleanSegment(_ raw: String, language: CallLanguage) -> String {
        var text = tightenPunctuation(collapseWhitespace(raw))
        // Strip leading punctuation that split windows sometimes inherit.
        while let first = text.first, " .,;:!?-–—…".contains(first) {
            text.removeFirst()
        }
        // Strip trailing commas, dashes and ellipses, but keep sentence-ending punctuation.
        while let last = text.last, " ,;:-–—…".contains(last) {
            text.removeLast()
        }
        guard hasLetters(text) else { return "" }
        if language == .turkish {
            text = repairTurkishCasing(text)
        }
        return capitalizeFirst(text, language: language)
    }

    /// Cleanup for an in-progress hypothesis. Keeps trailing punctuation while the speaker is mid-sentence.
    static func cleanPartial(_ raw: String, language: CallLanguage) -> String {
        var text = tightenPunctuation(collapseWhitespace(raw))
        // Drop stray punctuation-only tokens at the beginning while preserving the live tail.
        while let first = text.first, " .,;:!?-–—…".contains(first) {
            text.removeFirst()
        }
        guard hasLetters(text) else { return "" }
        if language == .turkish {
            text = repairTurkishCasing(text)
        }
        return capitalizeFirst(text, language: language)
    }

    static func comparisonKey(_ text: String) -> String {
        tokens(in: text).map { $0.lowercased() }.joined(separator: " ")
    }

    // MARK: - Confidence

    /// Average per-token transcription confidence carried by a finalized Speech result.
    static func confidence(of text: AttributedString) -> Double? {
        var values: [Double] = []
        for run in text.runs {
            if let value = run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self] {
                values.append(value)
            }
        }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Finals normally carry a transcription confidence, but a result occasionally arrives without
    /// the attribute. In that case estimate a score from how much dictionary evidence the text has,
    /// so a clear sentence can still win (and pass on its own) while a stray blip cannot.
    private static func effectiveConfidence(
        _ confidence: Double?,
        hits: Int,
        hasTurkishLetters: Bool,
        wordCount: Int
    ) -> Double {
        if let confidence { return confidence }
        let base = wordCount >= 2 ? 0.42 : 0.28
        let evidence = 0.10 * Double(min(2, hits)) + (hasTurkishLetters ? 0.04 : 0)
        return min(0.9, base + evidence)
    }

    // MARK: - Arbitrating the two recognizers

    /// Decides which finalized transcript is genuine and returns the cleaned, winning text.
    static func resolveFinal(
        enText: String,
        enConfidence: Double?,
        trText: String,
        trConfidence: Double?
    ) -> FinalResolution? {
        let enPresent = hasLetters(enText)
        let trPresent = hasLetters(trText)
        guard enPresent || trPresent else { return nil }

        var enScore = -100.0
        var trScore = -100.0
        var enConf = 0.0
        var trConf = 0.0

        if enPresent {
            let f = features(enText, language: .english)
            enConf = effectiveConfidence(
                enConfidence, hits: f.englishHits, hasTurkishLetters: false, wordCount: f.wordCount
            )
            enScore = enConf
                + 0.025 * Double(min(2, f.englishHits))
                - 0.06 * Double(min(2, f.turkishLetters))
                - 0.015 * Double(min(2, f.turkishHits))
        }
        if trPresent {
            let f = features(trText, language: .turkish)
            trConf = effectiveConfidence(
                trConfidence, hits: f.turkishHits, hasTurkishLetters: f.turkishLetters > 0, wordCount: f.wordCount
            )
            let bonus = 0.025 * Double(min(2, f.turkishHits)) + (f.turkishLetters > 0 ? 0.035 : 0)
            let penalty = f.turkishLetters == 0 ? 0.015 * Double(min(2, f.englishHits)) : 0
            trScore = trConf + bonus - penalty
        }

        let bothPresent = enPresent && trPresent
        let winnerIsEnglish = enScore >= trScore
        let winner: CallLanguage = winnerIsEnglish ? .english : .turkish
        let winnerScore = winnerIsEnglish ? enScore : trScore
        let winnerConfidence = winnerIsEnglish ? enConf : trConf
        let rawText = winnerIsEnglish ? enText : trText

        // A lone recognizer needs strong confidence; with both present, compare them relatively.
        let minConfidence = bothPresent ? 0.42 : 0.58
        guard winnerConfidence >= minConfidence || winnerScore >= 0.58 else { return nil }

        let cleaned = cleanSegment(rawText, language: winner)
        guard !cleaned.isEmpty, hasLetters(cleaned) else { return nil }
        return FinalResolution(language: winner, text: cleaned, confidence: winnerConfidence)
    }

    /// Picks the more plausible live hypothesis from the two recognizers while speech is still in flight.
    /// `lastLanguage` is the last finalized speaker; `stickyLanguage` is the language currently on
    /// screen. Both add hysteresis so a stray volatile from the wrong recognizer can't flip the card.
    static func liveChoice(
        enText: String,
        trText: String,
        lastLanguage: CallLanguage?,
        stickyLanguage: CallLanguage? = nil
    ) -> LiveChoice? {
        let enPresent = hasLetters(enText)
        let trPresent = hasLetters(trText)
        guard enPresent || trPresent else { return nil }

        var enScore = -100.0
        var trScore = -100.0

        if enPresent {
            let f = features(enText, language: .english)
            enScore = Double(f.englishHits) + 0.2
                - 1.2 * Double(min(2, f.turkishLetters))
                - 0.5 * Double(min(2, f.turkishHits))
                + (lastLanguage == .english ? 0.55 : 0)
                + (stickyLanguage == .english ? 0.7 : 0)
        }
        if trPresent {
            let f = features(trText, language: .turkish)
            trScore = Double(f.turkishHits)
                + 0.75 * Double(min(2, f.turkishLetters))
                - 0.55 * Double(min(2, f.englishHits))
                + (lastLanguage == .turkish ? 0.55 : 0)
                + (stickyLanguage == .turkish ? 0.7 : 0)
        }

        let language: CallLanguage
        if enScore == trScore {
            language = stickyLanguage ?? lastLanguage ?? (enPresent ? .english : .turkish)
        } else if enScore > trScore {
            language = enPresent ? .english : .turkish
        } else {
            language = trPresent ? .turkish : .english
        }

        let raw = language == .english ? enText : trText
        let text = cleanPartial(raw, language: language)
        guard !text.isEmpty, hasLetters(text) else { return nil }

        // A two-word blip with no recognizable words at all is almost always the wrong recognizer
        // warming up on the first syllables of the other language (e.g. "Hari Ka" for "Harika").
        // Wait for a clearer signal before showing it.
        let evidence = features(text, language: language)
        let hits = language == .english
            ? evidence.englishHits
            : evidence.turkishHits + evidence.turkishLetters
        if hits == 0, evidence.wordCount < 3 { return nil }

        return LiveChoice(language: language, text: text)
    }
}
