import XCTest

final class RepeatFilterTests: XCTestCase {
    private let englishLine = "Sounds great I would love to visit Istanbul next summer. Which place do you recommend?"
    private let turkishTranslation = "Harika geliyor, gelecek yaz İstanbul'u ziyaret etmek isterim. Hangi yeri önerirsin?"
    private let longEnglish = "Hello, it is so nice to finally meet you. How has your day been so far? I was thinking we could grab dinner tonight and talk about our plans for the weekend."
    private let longTurkish = "Merhaba, sonunda seninle tanışmak çok güzel. Günün şimdiye kadar nasıl geçti? Bu akşam akşam yemeği yiyip hafta sonu planlarımız hakkında konuşabileceğimizi düşünüyordum."

    // MARK: - Whole utterances

    func testExactLastMessageIsSkipped() {
        XCTAssertEqual(
            RepeatFilter.match(englishLine, lastMessage: englishLine, lastTranslation: turkishTranslation),
            .lastMessage
        )
    }

    func testPunctuationCasingAndTurkishLettersAreIgnored() {
        // Recognizer output without punctuation and with ASCII-ish Turkish spelling still matches
        // the translation ("İstanbul'u" → "istanbulu", "önerirsin" → "onerirsin").
        let spoken = "harika geliyor gelecek yaz istanbulu ziyaret etmek isterim hangi yeri onerirsin"
        XCTAssertEqual(
            RepeatFilter.match(spoken, lastMessage: englishLine, lastTranslation: turkishTranslation),
            .lastTranslation
        )
    }

    func testRecognitionVariantOfTranslationIsSkipped() {
        // Dictation often differs by a suffix or a word ("yeri" → "yerleri").
        let spoken = "Harika geliyor gelecek yaz İstanbul'u ziyaret etmek isterim hangi yerleri önerirsin"
        XCTAssertEqual(
            RepeatFilter.match(spoken, lastMessage: englishLine, lastTranslation: turkishTranslation),
            .lastTranslation
        )
    }

    func testFragmentOfPlayedTranslationIsSkipped() {
        // Playing a long translation through speakers can split it into several recognized lines
        // at sentence pauses; each substantial fragment is still an echo.
        let fragment = "Merhaba sonunda seninle tanışmak çok güzel"
        XCTAssertEqual(
            RepeatFilter.match(fragment, lastMessage: longEnglish, lastTranslation: longTurkish),
            .lastTranslation
        )
    }

    func testFuzzyFragmentWithRecognitionSlipIsSkipped() {
        let fragment = "Merhaba sonunda seninle tanışmayı çok güzel"
        XCTAssertEqual(
            RepeatFilter.match(fragment, lastMessage: longEnglish, lastTranslation: longTurkish),
            .lastTranslation
        )
    }

    func testTailFragmentAfterForcedCutIsSkipped() {
        // Real log data: when the played translation hits the 10 s forced cut, the leftover tail
        // can arrive as a short final with a stray leading syllable ("…hakkında" → "…da").
        XCTAssertEqual(
            RepeatFilter.match(
                "Da konuşabileceğimizi düşünüyordum",
                lastMessage: longEnglish,
                lastTranslation: longTurkish
            ),
            .lastTranslation
        )
        XCTAssertEqual(
            RepeatFilter.match(
                "hakkında konuşabileceğimizi düşünüyordum",
                lastMessage: longEnglish,
                lastTranslation: longTurkish
            ),
            .lastTranslation
        )
        // Another real split landed after "konuşabileceğimizi": just the final two long words.
        XCTAssertEqual(
            RepeatFilter.match(
                "Konuşabileceğimizi düşünüyordum",
                lastMessage: longEnglish,
                lastTranslation: longTurkish
            ),
            .lastTranslation
        )
    }

    func testShortCommonTailIsNotSkipped() {
        // Common short sign-offs are not distinctive enough to be treated as echo tails.
        XCTAssertNil(RepeatFilter.match(
            "Thank you",
            lastMessage: "I just wanted to say thank you.",
            lastTranslation: nil
        ))
        XCTAssertNil(RepeatFilter.match(
            "See you",
            lastMessage: "See you tomorrow.",
            lastTranslation: nil
        ))
        XCTAssertNil(RepeatFilter.match(
            "Evet",
            lastMessage: "Evet, harika görünüyor",
            lastTranslation: nil
        ))
    }

    func testDifferentReplyIsNotSkipped() {
        XCTAssertNil(RepeatFilter.match(
            "Sounds good, see you at eight.",
            lastMessage: englishLine,
            lastTranslation: turkishTranslation
        ))
    }

    func testNewContinuedSentenceIsNotSkipped() {
        // Repeating a line and then adding something new is not a pure repeat.
        let continued = longEnglish + " Let's meet at seven."
        XCTAssertNil(RepeatFilter.match(continued, lastMessage: longEnglish, lastTranslation: longTurkish))

        let turkishContinued = longTurkish + " Ayrıca yarın görüşelim."
        XCTAssertNil(RepeatFilter.match(turkishContinued, lastMessage: longEnglish, lastTranslation: longTurkish))
    }

    func testShortExactLineIsSkippedButShortFragmentIsNot() {
        XCTAssertEqual(
            RepeatFilter.match("Evet!", lastMessage: "Evet", lastTranslation: nil),
            .lastMessage
        )
        XCTAssertEqual(
            RepeatFilter.match("thank you", lastMessage: "Thank you.", lastTranslation: nil),
            .lastMessage
        )
        // A single common word that merely appears inside a longer line is not an echo.
        XCTAssertNil(RepeatFilter.match("Evet", lastMessage: "Evet, harika görünüyor", lastTranslation: nil))
        // Two-word fragments are too common to treat as echoes on their own.
        XCTAssertNil(RepeatFilter.match(
            "Thank you",
            lastMessage: "Thank you so much for your help today.",
            lastTranslation: nil
        ))
    }

    func testShortLegitimatePhraseIsNotSkipped() {
        XCTAssertNil(RepeatFilter.match(
            "I would like",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
        XCTAssertNil(RepeatFilter.match(
            "Could we meet",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testTranslationIsOnlyCheckedWhenPresent() {
        XCTAssertNil(RepeatFilter.match(turkishTranslation, lastMessage: englishLine, lastTranslation: nil))
        XCTAssertEqual(
            RepeatFilter.match(turkishTranslation, lastMessage: englishLine, lastTranslation: turkishTranslation),
            .lastTranslation
        )
    }

    func testIndonesianTranslationEchoIsSkipped() {
        let indonesianTranslation = "Kedengarannya bagus. Saya ingin sekali mengunjungi Bali musim panas depan. Tempat mana yang Anda rekomendasikan?"
        let spoken = "kedengarannya bagus saya ingin sekali mengunjungi bali musim panas depan tempat mana yang anda rekomendasikan"
        XCTAssertEqual(
            RepeatFilter.match(spoken, lastMessage: englishLine, lastTranslation: indonesianTranslation),
            .lastTranslation
        )
        // A live partial of the Indonesian translation is suppressed while it is being spoken.
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Kedengarannya bagus saya ingin",
            lastMessage: englishLine,
            lastTranslation: indonesianTranslation
        ))
    }

    // MARK: - Live partial prefixes

    func testPrefixOfLastTranslationIsAnEcho() {
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Merhaba sonunda",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Merhaba sonunda seninle tanışmak çok güzel",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testPrefixOfLastMessageIsAnEcho() {
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Hello, it is",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testFuzzyPrefixIsAnEcho() {
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Merhaba sonunda seninle tanışmayı",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testDivergingPartialIsNotAnEcho() {
        XCTAssertFalse(RepeatFilter.isEchoInProgress(
            "Merhaba nasılsın",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
        XCTAssertFalse(RepeatFilter.isEchoInProgress(
            "Hello, how are",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testOneWordPartialIsNotSuppressed() {
        XCTAssertFalse(RepeatFilter.isEchoInProgress(
            "Merhaba",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testRepeatedLineWithNewContentIsNotAPrefix() {
        let continued = longEnglish + " Let's meet at seven."
        XCTAssertFalse(RepeatFilter.isEchoInProgress(
            continued,
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }

    func testTailOfCutPlaybackIsAnEchoInProgress() {
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Konuşabileceğimizi düşünüyordum",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
        XCTAssertTrue(RepeatFilter.isEchoInProgress(
            "Da konuşabileceğimizi düşünüyordum",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
        // A single long word is not enough evidence on its own.
        XCTAssertFalse(RepeatFilter.isEchoInProgress(
            "Konuşabileceğimizi",
            lastMessage: longEnglish,
            lastTranslation: longTurkish
        ))
    }
}
