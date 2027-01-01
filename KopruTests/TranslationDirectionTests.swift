import XCTest

final class TranslationDirectionTests: XCTestCase {

    func testAllDirectionsAndLabels() {
        XCTAssertEqual(TranslationDirection.allCases.count, 4)
        XCTAssertEqual(TranslationDirection.englishToTurkish.directionLabel, "EN → TR")
        XCTAssertEqual(TranslationDirection.turkishToEnglish.directionLabel, "TR → EN")
        XCTAssertEqual(TranslationDirection.englishToIndonesian.directionLabel, "EN → ID")
        XCTAssertEqual(TranslationDirection.indonesianToEnglish.directionLabel, "ID → EN")
    }

    func testSourceTargetAndPartner() {
        let enToId = TranslationDirection.englishToIndonesian
        XCTAssertEqual(enToId.source, .english)
        XCTAssertEqual(enToId.target, .indonesian)
        XCTAssertEqual(enToId.partner, .indonesian)
        XCTAssertEqual(enToId.reversed, .indonesianToEnglish)
        XCTAssertEqual(enToId.pairName, "English ↔ Bahasa Indonesia")

        let trToEn = TranslationDirection.turkishToEnglish
        XCTAssertEqual(trToEn.source, .turkish)
        XCTAssertEqual(trToEn.target, .english)
        XCTAssertEqual(trToEn.partner, .turkish)
        XCTAssertEqual(trToEn.reversed, .englishToTurkish)
        XCTAssertEqual(trToEn.pairName, "English ↔ Türkçe")
    }

    func testDirectionInitializers() {
        XCTAssertEqual(TranslationDirection(source: .english, target: .indonesian), .englishToIndonesian)
        XCTAssertEqual(TranslationDirection(source: .indonesian, target: .english), .indonesianToEnglish)
        XCTAssertNil(TranslationDirection(source: .english, target: .english))
        XCTAssertNil(TranslationDirection(source: .turkish, target: .indonesian))
        XCTAssertEqual(TranslationDirection(partner: .indonesian, fromEnglish: true), .englishToIndonesian)
        XCTAssertEqual(TranslationDirection(partner: .indonesian, fromEnglish: false), .indonesianToEnglish)
        XCTAssertEqual(TranslationDirection(partner: .turkish, fromEnglish: true), .englishToTurkish)
        XCTAssertEqual(TranslationDirection(partner: .turkish, fromEnglish: false), .turkishToEnglish)
    }

    func testDirectionsForPartners() {
        XCTAssertEqual(
            TranslationDirection.directions(for: .turkish),
            [.englishToTurkish, .turkishToEnglish]
        )
        XCTAssertEqual(
            TranslationDirection.directions(for: .indonesian),
            [.englishToIndonesian, .indonesianToEnglish]
        )
        XCTAssertEqual(TranslationDirection.directions(for: .english), [])
        XCTAssertEqual(
            TranslationDirection.directions(forPartners: [.turkish, .indonesian]),
            [.englishToTurkish, .turkishToEnglish, .englishToIndonesian, .indonesianToEnglish]
        )
    }

    func testCallLanguageMetadata() {
        XCTAssertEqual(CallLanguage.partnerLanguages, [.turkish, .indonesian])
        XCTAssertEqual(CallLanguage.english.shortCode, "EN")
        XCTAssertEqual(CallLanguage.turkish.shortCode, "TR")
        XCTAssertEqual(CallLanguage.indonesian.shortCode, "ID")
        XCTAssertEqual(CallLanguage.indonesian.nativeName, "Bahasa Indonesia")
        XCTAssertEqual(CallLanguage.indonesian.languageCode, "id")
        XCTAssertEqual(CallLanguage.indonesian.locale.identifier, "id_ID")
        XCTAssertEqual(CallLanguage.indonesian.sourceLanguage.minimalIdentifier, "id")
        XCTAssertFalse(CallLanguage.english.isPartnerLanguage)
        XCTAssertTrue(CallLanguage.turkish.isPartnerLanguage)
        XCTAssertTrue(CallLanguage.indonesian.isPartnerLanguage)
    }
}
