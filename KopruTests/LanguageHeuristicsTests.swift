import XCTest

final class LanguageHeuristicsTests: XCTestCase {

    // MARK: - Final arbitration (pairs)

    func testEnglishWinsOverGarbageTurkish() {
        let result = LanguageHeuristics.resolveFinal(
            enText: "Hello, it is so nice to finally meet you. How has your day been so far?",
            enConfidence: 0.97,
            trText: "Hello birisi ona iste Final You How You than Surfer I Tonkin",
            trConfidence: 0.13
        )
        XCTAssertEqual(result?.language, .english)
        XCTAssertEqual(
            result?.text,
            "Hello, it is so nice to finally meet you. How has your day been so far?"
        )
    }

    func testTurkishWinsOverGarbageEnglishAndRepairsCasing() {
        // Real log data: the Turkish dictation model sometimes emits "tANIştIğıMıZa".
        let result = LanguageHeuristics.resolveFinal(
            enText: "Hubba Sonam Tash joke saving them block show me Sonu Planza in the corner abilities.",
            enConfidence: 0.27,
            trText: " merhaba sonunda tANIştIğıMıZa çok sevindim bugün günün nasıl geçti bu akşam yemekleri hafta sonu planlarımız hakkında konuşabiliriz",
            trConfidence: 0.79
        )
        XCTAssertEqual(result?.language, .turkish)
        XCTAssertEqual(
            result?.text,
            "Merhaba sonunda tanıştığımıza çok sevindim bugün günün nasıl geçti bu akşam yemekleri hafta sonu planlarımız hakkında konuşabiliriz"
        )
        XCTAssertEqual(result?.confidence ?? 0, 0.79, accuracy: 0.0001)
    }

    func testSecondEnglishTurnWins() {
        let result = LanguageHeuristics.resolveFinal(
            enText: " Sounds great I would love to visit Istanbul next summer. Which place do you recommend?",
            enConfidence: 0.88,
            trText: " sound Great I wood Love the wes a the Stan Next Some which Play do you Back and",
            trConfidence: 0.09
        )
        XCTAssertEqual(result?.language, .english)
        XCTAssertEqual(
            result?.text,
            "Sounds great I would love to visit Istanbul next summer. Which place do you recommend?"
        )
    }

    func testSecondTurkishTurnWinsWithSuffixAwareStem() {
        // "İstanbul'u" must count as a Turkish hit through the stem "istanbul".
        let result = LanguageHeuristics.resolveFinal(
            enText: " Hari Ka go to New York Vitan to make his stadium dancing.",
            enConfidence: 0.26,
            trText: " evet harika görünüyor gelecek yaz İstanbul'u ziyaret etmek isterim hangi yerleri tavsiye edersin",
            trConfidence: 0.91
        )
        XCTAssertEqual(result?.language, .turkish)
        XCTAssertTrue(result?.text.hasPrefix("Evet harika görünüyor gelecek yaz İstanbul'u") ?? false)
    }

    // MARK: - Final arbitration (lone finals)

    func testLoneClearTurkishFinalIsAccepted() {
        let result = LanguageHeuristics.resolveFinal(
            enText: "",
            enConfidence: nil,
            trText: " çok sevindim bugün nasılsın",
            trConfidence: 0.73
        )
        XCTAssertEqual(result?.language, .turkish)
        XCTAssertEqual(result?.text, "Çok sevindim bugün nasılsın")
    }

    func testLoneLowConfidenceFinalIsRejected() {
        // A weak, single-recognizer fragment (the classic post-cut hallucination).
        let result = LanguageHeuristics.resolveFinal(
            enText: "And.",
            enConfidence: 0.31,
            trText: "",
            trConfidence: nil
        )
        XCTAssertNil(result)
    }

    func testMissingConfidenceFallsBackToTextEvidence() {
        // Real mic run: a genuine Turkish final arrived with no confidence attribute and the
        // English recognizer produced nothing. Text evidence should still let it through.
        let result = LanguageHeuristics.resolveFinal(
            enText: "",
            enConfidence: nil,
            trText: "Merhaba seninle tANIştIğıMıZa çok çok sevindim bugün nasılsın",
            trConfidence: nil
        )
        XCTAssertEqual(result?.language, .turkish)
        XCTAssertEqual(result?.text, "Merhaba seninle tanıştığımıza çok çok sevindim bugün nasılsın")
    }

    func testMissingConfidenceGarbageBlipIsStillRejected() {
        let result = LanguageHeuristics.resolveFinal(
            enText: "",
            enConfidence: nil,
            trText: "Birisi ona",
            trConfidence: nil
        )
        XCTAssertNil(result)
    }

    func testMissingConfidenceSentenceWithoutDictionaryWordsStillRejected() {
        // Two words, no recognizable words in either language: not enough to trust alone.
        let result = LanguageHeuristics.resolveFinal(
            enText: "",
            enConfidence: nil,
            trText: "Zorblax quimby",
            trConfidence: nil
        )
        XCTAssertNil(result)
    }

    func testEmptyAndPunctuationOnlyInputReturnsNil() {
        XCTAssertNil(LanguageHeuristics.resolveFinal(enText: " ... ", enConfidence: 0.9, trText: "", trConfidence: nil))
        XCTAssertNil(LanguageHeuristics.resolveFinal(enText: "", enConfidence: nil, trText: "?!", trConfidence: 0.9))
    }

    // MARK: - Live partial arbitration

    func testLiveChoicePrefersTurkishWhenEnglishHearsGarbage() {
        let choice = LanguageHeuristics.liveChoice(
            enText: "Hubba Sonam Tash joke saving them to block",
            trText: "evet harika görünüyor",
            lastLanguage: .english
        )
        XCTAssertEqual(choice?.language, .turkish)
        XCTAssertEqual(choice?.text, "Evet harika görünüyor")
    }

    func testLiveChoiceSuppressesEvidenceFreeTwoWordBlip() {
        // "Hari Ka" for "Harika": the wrong recognizer warming up on the first syllables.
        let choice = LanguageHeuristics.liveChoice(
            enText: "Hari Ka",
            trText: "",
            lastLanguage: .english
        )
        XCTAssertNil(choice)
    }

    func testLiveChoiceAcceptsClearEnglishPartial() {
        let choice = LanguageHeuristics.liveChoice(
            enText: "Sounds great I would love to visit Istanbul next summer",
            trText: "Hubba Sonam",
            lastLanguage: .turkish
        )
        XCTAssertEqual(choice?.language, .english)
        XCTAssertEqual(choice?.text, "Sounds great I would love to visit Istanbul next summer")
    }

    func testLiveChoiceStickyLanguageKeepsCardStable() {
        // Almost tied text (one English hit vs one Turkish hit): whichever language is already
        // on screen should keep the card instead of letting a noisy volatile flip it.
        let english = LanguageHeuristics.liveChoice(
            enText: "hello zorblax",
            trText: "tamam zorblax",
            lastLanguage: nil,
            stickyLanguage: .english
        )
        let turkish = LanguageHeuristics.liveChoice(
            enText: "hello zorblax",
            trText: "tamam zorblax",
            lastLanguage: nil,
            stickyLanguage: .turkish
        )
        XCTAssertEqual(english?.language, .english)
        XCTAssertEqual(turkish?.language, .turkish)
    }

    func testLiveChoiceRejectsEmptyInput() {
        XCTAssertNil(LanguageHeuristics.liveChoice(enText: " ... ", trText: "", lastLanguage: nil))
    }

    // MARK: - Text cleanup

    func testCleanSegmentTightensPunctuationAndTrimsEdges() {
        XCTAssertEqual(
            LanguageHeuristics.cleanSegment("  hello , it is so nice .  ", language: .english),
            "Hello, it is so nice."
        )
        XCTAssertEqual(
            LanguageHeuristics.cleanSegment(" - ...merhaba , nasılsın , ", language: .turkish),
            "Merhaba, nasılsın"
        )
    }

    func testComparisonKeyIgnoresPunctuationAndCase() {
        XCTAssertEqual(
            LanguageHeuristics.comparisonKey("Hello, it is so nice to finally meet you. How has your day"),
            LanguageHeuristics.comparisonKey("hello it is so nice to finally meet you how has your day.")
        )
    }

    func testWordCount() {
        XCTAssertEqual(LanguageHeuristics.wordCount("İstanbul'u ziyaret etmek isterim"), 4)
        XCTAssertEqual(LanguageHeuristics.wordCount("  ...  "), 0)
    }
}
