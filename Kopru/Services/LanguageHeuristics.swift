import Foundation
import Speech

/// Text-level signals that help decide which of the simultaneous recognizers heard the speaker.
/// English is arbitrated against Turkish and Indonesian, so up to three hypotheses compete.
enum LanguageHeuristics {
    /// One recognizer's candidate transcript for an utterance.
    struct Hypothesis: Sendable {
        let language: CallLanguage
        let text: String
        let confidence: Double?

        init(language: CallLanguage, text: String, confidence: Double? = nil) {
            self.language = language
            self.text = text
            self.confidence = confidence
        }
    }

    struct TextFeatures {
        let tokens: [String]
        let hitsByLanguage: [CallLanguage: Int]
        let markersByLanguage: [CallLanguage: Int]

        var wordCount: Int { tokens.count }
        func hits(_ language: CallLanguage) -> Int { hitsByLanguage[language] ?? 0 }
        func markers(_ language: CallLanguage) -> Int { markersByLanguage[language] ?? 0 }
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
        "yarın", "dün", "şimdi", "sonra", "önce", "sabah", "akşam", "gece", "hafta",
        "sonu", "sonunda", "plan", "planı", "planım", "planımız", "planlar", "planları",
        "planlarım", "planlarımız", "hakkında", "konuşmak", "konuşabiliriz", "konuşalım",
        "konuşuyorum", "tanıştığımıza", "tanışmak", "tanıştım", "sevindim", "memnun", "oldum",
        "istiyorum", "isterim", "istersen", "istiyorsun", "istemek", "gitmek", "gidelim",
        "gidiyorum", "gelmek", "gelelim", "geliyorum", "yemek", "yemekleri", "yiyelim", "içmek",
        "kahve", "çay", "su", "ev", "evde", "iş", "işte", "okul", "arkadaş", "arkadaşım", "aile",
        "anne", "baba", "kardeş", "sevgili", "aşk", "güzel", "harika", "mükemmel", "kötü",
        "büyük", "küçük", "yeni", "eski", "doğru", "yanlış", "belki", "tabii", "tabi",
        "gerçekten", "kesinlikle", "aynen", "anladım", "anlamadım", "anlıyorum", "biliyorum",
        "bilmiyorum", "düşünüyorum", "sanıyorum", "galiba", "herhalde", "şey", "değil",
        "misin", "mısın", "musun", "müsün", "misiniz", "mısınız", "musunuz", "müsünüz",
        "neredesin", "yaşında", "adın", "ismin", "ismim", "adım", "yapmak", "yapıyorum",
        "yapalım", "yaparız", "yerleri", "yer", "ziyaret", "etmek", "ediyorum", "tavsiye",
        "edersin", "edersiniz", "önerir", "önerirsin", "söylemek", "söyle", "söylüyorum",
        "dinlemek", "dinliyorum", "anlamak", "yardım", "edebilir", "edebilirsin", "görünüyor",
        "gelecek", "yaz", "kış", "bahar", "sonbahar", "tatil", "yolculuk", "uçak",
        "otobüs", "telefon", "numara", "mesaj", "arama", "arıyorum", "aradım", "meşgul",
        "kendine", "bak", "dikkat", "et", "kolay", "gelsin", "geçmiş", "olsun", "kutlu", "mutlu",
        "yıllar", "doğum", "günü", "bayram", "sevgililer", "günün", "geçti", "geçiyor", "geldin",
        "geldiniz", "hoş", "başka", "başlamak", "başlayalım", "hazır",
        "hazırım", "bekle", "bekliyorum", "hemen", "yaşıyorum", "oturuyorum", "çalışıyorum",
        "seviyorum", "sevmiyorum", "anlat", "anlatıyorum", "hikaye", "film", "müzik", "şarkı",
        "kitap", "okumak", "oyun", "hava", "güneşli", "yağmurlu", "sıcak", "soğuk", "deniz",
        "şehir", "köy", "ülke", "türkiye", "türkçe", "türk", "ingilizce", "ingiliz", "amerika",
        "istanbul", "ankara", "izmir", "gelin", "buyurun", "efendim", "canım", "tatlım", "kanka",
        "abicim", "abla", "abi", "kardeşim", "hocam", "inşallah", "maşallah", "allah", "yani",
        "hani", "diye", "diyecektim", "sanki", "madem", "halbuki", "oysa", "üzere", "karşı",
        "tarafından", "kadar", "gibi", "göre", "rağmen", "birlikte", "beraber", "yalnız", "tek",
        "diğer", "her", "herkes", "hiç", "hiçbir", "bazı", "birçok", "birkaç", "tüm",
        "bütün", "kendi", "kendim", "kendisi", "birbirimizi", "birbirimize", "seninle", "benimle",
        "onunla", "bununla", "şununla", "neredeysen", "burada", "orada", "şurada"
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
        "awesome", "wonderful", "excited", "amazing", "beautiful", "friend", "friends",
        "family", "mother", "father", "brother", "sister", "food", "eat", "drink", "coffee",
        "tea", "water", "home", "house", "school", "job", "name", "live", "living",
        "where", "why", "old", "years", "year", "speak",
        "speaking", "english", "turkish", "turkey", "indonesian", "indonesia", "jakarta", "bali",
        "istanbul", "america", "call", "phone",
        "number", "message", "later", "soon", "already", "still", "yet", "ever", "never",
        "always", "often", "sometimes", "maybe", "probably", "definitely", "absolutely",
        "exactly", "actually", "basically", "literally", "anyway", "anywhere", "something",
        "anything", "nothing", "everything", "someone", "anyone", "everyone", "together",
        "another", "around", "before", "between", "both", "each", "enough", "little", "many",
        "more", "must", "need", "off", "once", "own", "same", "should", "since", "such",
        "through", "too", "under", "until", "while", "without", "world", "best", "better",
        "big", "small", "long", "short", "high", "low", "hot", "cold", "warm", "sunny", "rainy",
        "weather", "city", "country", "trip", "travel", "flight", "bus", "car", "movie", "music",
        "song", "book", "read", "reading", "game", "play", "cook", "cooking", "restaurant",
        "lunch", "breakfast", "hungry", "thirsty", "tired", "busy", "free", "ready", "wait",
        "waiting", "listen", "listening", "understand", "understanding", "help", "explain",
        "story", "tell", "ask", "answer", "question", "idea", "problem", "thing", "things",
        "stuff", "lot", "bit", "kind", "sort", "part", "fun", "funny", "interesting", "special"
    ]

    private static let indonesianWords: Set<String> = [
        // Greetings, politeness, thanks
        "halo", "hai", "selamat", "pagi", "siang", "sore", "malam", "kabar", "apa", "bagaimana",
        "gimana", "terima", "kasih", "sama", "maaf", "permisi", "tolong", "silakan", "bantu",
        "bantuan", "sampai", "jumpa", "datang", "tinggal", "salam", "kenal", "senang", "senang",
        "sekali", "mari", "ayo", "siap", "baik", "bagus", "oke", "okey", "ya", "betul", "benar",
        "salah", "tidak", "bukan", "jangan", "enggak", "nggak", "gak", "ga", "ndak", "tak", "iya",
        "belum", "sudah", "udah", "masih", "pernah", "selalu", "sering", "jarang", "kadang",
        "mungkin", "pasti", "tentu", "jelas",
        // Pronouns and demonstratives
        "saya", "aku", "kamu", "anda", "dia", "beliau", "kami", "kita", "kalian", "mereka",
        "ini", "itu", "sini", "situ", "sana", "sendiri", "siapa", "siapakah", "yang", "punya",
        "milik", "nama", "panggil", "orang", "manusia",
        // Function words and connectors
        "dan", "atau", "tapi", "tetapi", "namun", "karena", "sebab", "jadi", "kalau", "jika",
        "bila", "ketika", "saat", "waktu", "juga", "lagi", "sedang", "akan", "hanya", "saja",
        "aja", "sangat", "banget", "lebih", "paling", "cukup", "agak", "terlalu", "semua",
        "setiap", "beberapa", "banyak", "sedikit", "lain", "beda", "tanpa", "dengan", "untuk",
        "dari", "ke", "di", "pada", "dalam", "luar", "atas", "bawah", "depan", "belakang",
        "samping", "antara", "tentang", "seperti", "sebagai", "oleh", "agar", "supaya",
        "walaupun", "meskipun", "lalu", "kemudian", "terus", "bahkan", "malah", "memang",
        "sebenarnya", "kayak", "gitu", "gini", "begitu", "begini", "deh", "sih", "kok", "lho",
        "loh", "yah", "oh", "eh", "wah", "aduh", "ataukah", "apakah", "bukankah",
        // Question words
        "kapan", "mana", "dimana", "kemana", "darimana", "kenapa", "mengapa", "berapa",
        // Numbers
        "nol", "satu", "dua", "tiga", "empat", "lima", "enam", "tujuh", "delapan", "sembilan",
        "sepuluh", "sebelas", "puluh", "ratus", "ribu", "juta", "setengah",
        // Time
        "hari", "minggu", "bulan", "tahun", "jam", "menit", "detik", "sekarang", "nanti", "tadi",
        "besok", "kemarin", "lusa", "subuh", "senin", "selasa", "rabu", "kamis", "jumat", "sabtu",
        "akhir", "awal", "libur", "liburan", "kerja", "sekolah", "kuliah", "kantor",
        // People and family
        "anak", "laki", "perempuan", "cowok", "cewek", "pria", "wanita", "teman", "sahabat",
        "keluarga", "ibu", "ayah", "mama", "papa", "bapak", "kakak", "adik", "nenek", "kakek",
        "suami", "istri", "pacar", "kekasih", "guru", "dosen", "murid", "mahasiswa", "bos",
        "atasan", "tetangga", "tamu",
        // Places and geography
        "rumah", "kamar", "dapur", "mandi", "kampus", "toko", "pasar", "warung", "restoran",
        "kafe", "hotel", "pantai", "gunung", "taman", "jalan", "kota", "desa", "kampung",
        "negara", "provinsi", "pulau", "jawa", "bali", "jakarta", "bandung", "surabaya", "medan",
        "yogyakarta", "jogja", "semarang", "makassar", "palembang", "denpasar", "indonesia",
        "bahasa", "inggris", "amerika", "turki", "eropa", "asia",
        // Food and drink
        "makan", "minum", "makanan", "minuman", "sarapan", "nasi", "mie", "ayam", "ikan",
        "daging", "sayur", "buah", "telur", "roti", "kopi", "teh", "air", "susu", "jus", "gula",
        "garam", "sambal", "enak", "lezat", "sedap", "pedas", "manis", "pahit", "asin", "asam",
        "panas", "dingin", "sejuk", "hangat", "masak", "memasak", "beli", "membeli", "bayar",
        "harga", "murah", "mahal", "uang", "rupiah", "utang",
        // Verbs and activities
        "pergi", "berangkat", "pulang", "kembali", "lari", "naik", "turun", "masuk", "keluar",
        "buka", "tutup", "tidur", "bangun", "duduk", "berdiri", "lihat", "melihat", "dengar",
        "mendengar", "bicara", "berbicara", "ngomong", "ngobrol", "kata", "bilang", "tanya",
        "jawab", "cerita", "ceritakan", "tahu", "mengerti", "paham", "belajar", "mengajar",
        "bekerja", "main", "bermain", "olahraga", "baca", "membaca", "tulis", "menulis",
        "nonton", "menonton", "film", "musik", "lagu", "nyanyi", "menyanyi", "dansa", "jual",
        "membantu", "bawa", "ambil", "beri", "buat", "membuat", "cuci", "bersih", "bersihkan",
        "pakai", "memakai", "butuh", "perlu", "mau", "ingin", "suka", "cinta", "sayang", "rindu",
        "tunggu", "menunggu", "cari", "mencari", "dapat", "menemukan", "ketemu", "bertemu",
        "janji", "telepon", "hubungi", "kirim",
        // Adjectives and states
        "buruk", "jelek", "besar", "kecil", "tinggi", "rendah", "panjang", "pendek", "lebar",
        "sempit", "cepat", "lambat", "baru", "lama", "muda", "tua", "mudah", "gampang", "sulit",
        "susah", "berat", "ringan", "kuat", "lemah", "sehat", "sakit", "lelah", "capek", "lapar",
        "haus", "ngantuk", "bahagia", "gembira", "sedih", "kecewa", "marah", "kesal", "takut",
        "berani", "tenang", "santai", "sibuk", "kosong", "penuh", "ramai", "sepi", "cantik",
        "tampan", "cakep", "indah", "seru", "asik", "asyik", "menyenangkan", "lucu", "keren",
        "mantap",
        // Ability and common state words
        "bisa", "boleh", "harus", "wajib", "mampu", "sanggup", "ada", "adalah", "ialah",
        "merupakan", "terjadi", "menjadi", "bersama", "bareng", "doang", "dulu", "selesai",
        "habis", "mulai", "tanpa", "cuma", "pula", "alhamdulillah", "insyaallah",
        // Everyday objects, travel, work and more connective words
        "buku", "meja", "kursi", "pintu", "jendela", "mobil", "motor", "sepeda", "kereta", "kapal",
        "pesawat", "bandara", "stasiun", "tiket", "rapat", "proyek", "gaji", "lupa", "ingat",
        "minta", "pinjam", "dekat", "jauh", "hujan", "angin", "awan", "matahari", "bintang",
        "langit", "laut", "sungai", "hutan", "kebun", "pohon", "bunga", "tanah", "batu", "emas",
        "kayu", "kertas", "pensil", "pulpen", "tas", "sepatu", "baju", "celana", "topi",
        "kacamata", "ponsel", "komputer", "laptop", "layar", "aplikasi", "internet", "email",
        "pesan", "berita", "surat", "cuti", "setelah", "sebelum", "sambil", "sementara",
        "makanya", "soalnya", "kayaknya", "trus", "dong", "kan", "nih", "tuh", "mah", "nah",
        "ngga", "engga", "bener", "seneng",
        // Plans, work and life
        "nomor", "alamat", "tanggal", "umur", "usia", "lahir", "menikah", "pekerjaan",
        "perusahaan", "bisnis", "dagang", "masalah", "solusi", "rencana", "tujuan", "acara",
        "pesta", "hadiah", "ulang"
    ]

    // MARK: - Features

    static func tokens(in text: String) -> [String] {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        return tokenRegex.matches(in: text, range: range).map { ns.substring(with: $0.range) }
    }

    /// Suffix forms that strongly indicate Indonesian even when the exact word isn't in the list
    /// (e.g. "rumahnya", "namanya", "lakukan", "gunakan").
    private static func isIndonesianMarkedToken(_ lowered: String) -> Bool {
        if lowered.count >= 6, lowered.hasSuffix("nya") { return true }
        if lowered.count >= 7, lowered.hasSuffix("kan") { return true }
        return false
    }

    /// Lowercases with the Turkish locale, because "I" lowercases to "ı" there, not "i".
    private static func loweredToken(_ token: String, language: CallLanguage) -> String {
        language == .turkish ? token.lowercased(with: turkishLocale) : token.lowercased()
    }

    private static func containsWord(_ token: String, in words: Set<String>, language: CallLanguage) -> Bool {
        let lowered = loweredToken(token, language: language)
        if words.contains(lowered) { return true }
        if let stem = lowered.split(whereSeparator: { $0 == "'" || $0 == "’" }).first,
           words.contains(String(stem)) {
            // "İstanbul'u", "Ankara'ya" — the suffix isn't in the list, the stem is.
            return true
        }
        if language == .indonesian {
            // Indonesian attaches possessives and particles directly: "kabarmu", "rumahnya",
            // "bukumu", "bacakan". Count a suffixed form when its stem is a known word.
            for suffix in ["nya", "kan", "lah", "kah", "pun", "mu", "ku"] {
                guard lowered.hasSuffix(suffix) else { continue }
                let stem = String(lowered.dropLast(suffix.count))
                if stem.count >= 3, words.contains(stem) { return true }
            }
        }
        return false
    }

    static func features(_ text: String) -> TextFeatures {
        let rawTokens = tokens(in: text)

        var trHits = 0
        var enHits = 0
        var idHits = 0
        var idMarkers = 0
        for token in rawTokens {
            if containsWord(token, in: turkishWords, language: .turkish) { trHits += 1 }
            if containsWord(token, in: englishWords, language: .english) { enHits += 1 }
            let lowered = token.lowercased()
            let idWordHit = containsWord(token, in: indonesianWords, language: .indonesian)
            let idMarked = isIndonesianMarkedToken(lowered)
            if idWordHit || idMarked {
                idHits += 1
            }
            if idMarked { idMarkers += 1 }
        }

        let trLetters = text.unicodeScalars.reduce(into: 0) { count, scalar in
            if turkishLetters.contains(scalar) { count += 1 }
        }

        return TextFeatures(
            tokens: rawTokens,
            hitsByLanguage: [.english: enHits, .turkish: trHits, .indonesian: idHits],
            markersByLanguage: [.turkish: trLetters, .indonesian: idMarkers]
        )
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
        hasMarker: Bool,
        wordCount: Int
    ) -> Double {
        if let confidence { return confidence }
        let base = wordCount >= 2 ? 0.42 : 0.28
        let evidence = 0.10 * Double(min(2, hits)) + (hasMarker ? 0.04 : 0)
        return min(0.9, base + evidence)
    }

    private static func hasLanguageMarker(_ features: TextFeatures, language: CallLanguage) -> Bool {
        switch language {
        case .turkish: return features.markers(.turkish) > 0
        case .indonesian: return features.markers(.indonesian) > 0
        case .english: return false
        }
    }

    // MARK: - Arbitrating the recognizers

    private static func finalScore(
        language: CallLanguage,
        features f: TextFeatures,
        confidence: Double
    ) -> Double {
        switch language {
        case .english:
            return confidence
                + 0.025 * Double(min(2, f.hits(.english)))
                - 0.06 * Double(min(2, f.markers(.turkish)))
                - 0.015 * Double(min(2, f.hits(.turkish)))
                - 0.015 * Double(min(2, f.hits(.indonesian)))
        case .turkish:
            let hasTurkishLetters = f.markers(.turkish) > 0
            let bonus = 0.025 * Double(min(2, f.hits(.turkish))) + (hasTurkishLetters ? 0.035 : 0)
            let penalty = hasTurkishLetters
                ? 0
                : 0.015 * Double(min(2, f.hits(.english)) + min(2, f.hits(.indonesian)))
            return confidence + bonus - penalty
        case .indonesian:
            let hasIndonesianMarkers = f.markers(.indonesian) > 0
            let bonus = 0.025 * Double(min(2, f.hits(.indonesian)))
                + (hasIndonesianMarkers ? 0.035 : 0)
            let penalty = hasIndonesianMarkers
                ? 0
                : 0.015 * Double(min(2, f.hits(.english)) + min(2, f.hits(.turkish)))
            // Turkish-specific letters never appear in Indonesian.
            let letterPenalty = 0.03 * Double(min(2, f.markers(.turkish)))
            return confidence + bonus - penalty - letterPenalty
        }
    }

    /// Decides which finalized transcript is genuine among all recognizers that reported for the
    /// utterance and returns the cleaned, winning text.
    static func resolveFinal(_ hypotheses: [Hypothesis]) -> FinalResolution? {
        struct Candidate {
            let language: CallLanguage
            let rawText: String
            let confidence: Double
            let score: Double
        }

        var candidates: [Candidate] = []
        for hypothesis in hypotheses {
            guard hasLetters(hypothesis.text) else { continue }
            let f = features(hypothesis.text)
            let language = hypothesis.language
            let confidence = effectiveConfidence(
                hypothesis.confidence,
                hits: f.hits(language),
                hasMarker: hasLanguageMarker(f, language: language),
                wordCount: f.wordCount
            )
            let score = finalScore(language: language, features: f, confidence: confidence)
            candidates.append(Candidate(
                language: language,
                rawText: hypothesis.text,
                confidence: confidence,
                score: score
            ))
        }
        guard !candidates.isEmpty else { return nil }

        var winner = candidates[0]
        for candidate in candidates.dropFirst() where candidate.score > winner.score {
            winner = candidate
        }

        // A lone recognizer needs strong confidence; with several present, compare them relatively.
        let minConfidence = candidates.count > 1 ? 0.42 : 0.58
        guard winner.confidence >= minConfidence || winner.score >= 0.58 else { return nil }

        let cleaned = cleanSegment(winner.rawText, language: winner.language)
        guard !cleaned.isEmpty, hasLetters(cleaned) else { return nil }
        return FinalResolution(language: winner.language, text: cleaned, confidence: winner.confidence)
    }

    /// Two-recognizer convenience overload (English vs. Turkish) kept for callers that only run
    /// those two languages.
    static func resolveFinal(
        enText: String,
        enConfidence: Double?,
        trText: String,
        trConfidence: Double?
    ) -> FinalResolution? {
        resolveFinal([
            Hypothesis(language: .english, text: enText, confidence: enConfidence),
            Hypothesis(language: .turkish, text: trText, confidence: trConfidence)
        ])
    }

    private static func liveScore(
        language: CallLanguage,
        features f: TextFeatures,
        lastLanguage: CallLanguage?,
        stickyLanguage: CallLanguage?
    ) -> Double {
        let hysteresis = (lastLanguage == language ? 0.55 : 0)
            + (stickyLanguage == language ? 0.7 : 0)
        let trLetters = min(2, f.markers(.turkish))
        let trHits = min(2, f.hits(.turkish))
        let enHits = min(2, f.hits(.english))
        let idHits = min(2, f.hits(.indonesian))
        let idMarkers = min(2, f.markers(.indonesian))

        switch language {
        case .english:
            return Double(f.hits(.english)) + 0.2
                - 1.2 * Double(trLetters)
                - 0.5 * Double(trHits)
                - 0.5 * Double(idHits)
                + hysteresis
        case .turkish:
            return Double(f.hits(.turkish))
                + 0.75 * Double(trLetters)
                - 0.55 * Double(enHits)
                - 0.55 * Double(idHits)
                + hysteresis
        case .indonesian:
            return Double(f.hits(.indonesian))
                + 0.75 * Double(idMarkers)
                - 0.55 * Double(enHits)
                - 0.55 * Double(trHits)
                - 1.0 * Double(trLetters)
                + hysteresis
        }
    }

    /// Picks the more plausible live hypothesis among the recognizers while speech is still in
    /// flight. `lastLanguage` is the last finalized speaker; `stickyLanguage` is the language
    /// currently on screen. Both add hysteresis so a stray volatile from the wrong recognizer
    /// can't flip the card.
    static func liveChoice(
        texts: [CallLanguage: String],
        lastLanguage: CallLanguage?,
        stickyLanguage: CallLanguage? = nil
    ) -> LiveChoice? {
        var scored: [(language: CallLanguage, raw: String, features: TextFeatures, score: Double)] = []
        for language in CallLanguage.allCases {
            guard let raw = texts[language], hasLetters(raw) else { continue }
            let f = features(raw)
            let score = liveScore(
                language: language,
                features: f,
                lastLanguage: lastLanguage,
                stickyLanguage: stickyLanguage
            )
            scored.append((language, raw, f, score))
        }
        guard !scored.isEmpty else { return nil }

        let bestScore = scored.map(\.score).max() ?? -.infinity
        let tied = scored.filter { $0.score == bestScore }
        let chosen = tied.first(where: { $0.language == stickyLanguage })
            ?? tied.first(where: { $0.language == lastLanguage })
            ?? tied.first(where: { $0.language == .english })
            ?? tied[0]

        let text = cleanPartial(chosen.raw, language: chosen.language)
        guard !text.isEmpty, hasLetters(text) else { return nil }

        // A two-word blip with no recognizable words at all is almost always the wrong recognizer
        // warming up on the first syllables of the other language (e.g. "Hari Ka" for "Harika").
        // Wait for a clearer signal before showing it.
        let evidence = features(text)
        let hits: Int
        switch chosen.language {
        case .english:
            hits = evidence.hits(.english)
        case .turkish:
            hits = evidence.hits(.turkish) + evidence.markers(.turkish)
        case .indonesian:
            hits = evidence.hits(.indonesian)
        }
        if hits == 0, evidence.wordCount < 3 { return nil }

        return LiveChoice(language: chosen.language, text: text)
    }

    /// Two-recognizer convenience overload (English vs. Turkish).
    static func liveChoice(
        enText: String,
        trText: String,
        lastLanguage: CallLanguage?,
        stickyLanguage: CallLanguage? = nil
    ) -> LiveChoice? {
        liveChoice(
            texts: [.english: enText, .turkish: trText],
            lastLanguage: lastLanguage,
            stickyLanguage: stickyLanguage
        )
    }
}
