import Foundation

/// A source Sal looked at for an answer, shown under the reply so people can read the law themselves.
struct LawCitation: Codable, Hashable, Identifiable {
    let citation: String
    let title: String
    let url: URL

    var id: String { "\(citation)|\(title)" }
}

/// One passage of official text handed to the model with a question.
struct LawExcerpt: Hashable {
    /// Pin cite for the passage, such as "MCL 257.602a(1)".
    let label: String
    let text: String
    let document: LawLibrary.Document

    var citation: LawCitation {
        LawCitation(citation: document.citation, title: document.displayTitle, url: document.url)
    }
}

/// Official law text bundled with the app (see Tools/update_laws.py), and a small keyword
/// search that picks the passages most relevant to a question.
///
/// The on-device model can misremember statutes, so Sal gives it the actual text to work from.
/// Everything runs locally: no network, and the question never leaves the device.
final class LawLibrary: @unchecked Sendable {
    // Immutable after init, so it's safe to share across threads.
    static let shared = LawLibrary(resource: "LawLibrary")

    struct Document: Codable, Hashable {
        let id: String
        /// "MI" for Michigan sources, "US" for federal sources that apply in every state.
        let jurisdiction: String
        let kind: String
        let citation: String
        let title: String
        let act: String
        let source: String
        let url: URL
        let keywords: [String]
        let passages: [Passage]
        let lastAmended: String?

        struct Passage: Codable, Hashable {
            let label: String
            let text: String
        }

        /// Catchlines end with a period and can run long; trim them for display.
        var displayTitle: String {
            var text = self.title.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
            if let semicolon = text.firstIndex(of: ";") { text = String(text[..<semicolon]) }
            return text
        }

        func applies(to state: USState) -> Bool {
            jurisdiction == "US" || jurisdiction == state.rawValue
        }
    }

    private struct Library: Codable {
        let generatedAt: String
        let documents: [Document]
    }

    private struct IndexedPassage {
        let document: Int
        let passage: Int
        let terms: [String: Int]
        let length: Int
    }

    /// The date the bundled law text was last pulled from official sources (YYYY-MM-DD).
    let generatedAt: String
    let documents: [Document]

    private let passages: [IndexedPassage]
    private let documentFrequency: [String: Int]
    private let averageLength: Double
    /// Each document's keyword phrases and title, normalized, for matching against questions.
    private let documentPhrases: [[String]]
    private let documentTitleTerms: [Set<String>]

    init(resource: String, bundle: Bundle = .main) {
        let library = bundle.url(forResource: resource, withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(Library.self, from: $0) }
        let documents = library?.documents ?? []
        generatedAt = library?.generatedAt ?? ""
        self.documents = documents

        var passages: [IndexedPassage] = []
        var frequency: [String: Int] = [:]
        for (d, document) in documents.enumerated() {
            for (p, passage) in document.passages.enumerated() {
                let terms = Self.terms(in: passage.text)
                var counts: [String: Int] = [:]
                for term in terms { counts[term, default: 0] += 1 }
                for term in counts.keys { frequency[term, default: 0] += 1 }
                passages.append(IndexedPassage(document: d, passage: p, terms: counts, length: terms.count))
            }
        }
        self.passages = passages
        documentFrequency = frequency
        averageLength = passages.isEmpty ? 1 : Double(passages.map(\.length).reduce(0, +)) / Double(passages.count)
        documentPhrases = documents.map { document in
            document.keywords.map { " \(Self.normalize($0)) " }
        }
        documentTitleTerms = documents.map { Set(Self.terms(in: $0.title)) }
    }

    // MARK: - Search

    /// Returns the passages most relevant to a question, within a size the on-device model can take.
    /// `previousQuestion` helps with follow-ups like “what if I refuse?”.
    func search(_ question: String, state: USState, previousQuestion: String? = nil,
                limit: Int = 4, characterBudget: Int = 2400) -> [LawExcerpt] {
        let query = Self.expand(question)
        var queryTerms = Set(Self.terms(in: query))
        let normalizedQuery = " \(Self.normalize(query)) "
        let citedSections = Self.citedSections(in: question)
        // Only lean on the last question for a real follow-up (“what if I refuse?”, “is that a
        // ticket?”). Otherwise one phone question dragged the hands-free law into the next few
        // answers, whatever they were about.
        let followUpContext = Self.isFollowUp(question) ? previousQuestion : nil
        let followUpTerms = followUpContext.map { Set(Self.terms(in: Self.expand($0))).subtracting(queryTerms) } ?? []
        let normalizedFollowUp = followUpContext.map { " \(Self.normalize(Self.expand($0))) " } ?? ""
        queryTerms.formUnion(citedSections)
        guard !queryTerms.isEmpty || !followUpTerms.isEmpty else { return [] }

        // Document-level boosts: curated keyword phrases, title words, and sections named outright.
        var documentBoost = [Double](repeating: 0, count: documents.count)
        for (d, document) in documents.enumerated() where document.applies(to: state) {
            var followUpMatches = 0
            for phrase in documentPhrases[d] {
                if normalizedQuery.contains(phrase) {
                    documentBoost[d] += 4 + Double(phrase.count) / 8
                } else if !normalizedFollowUp.isEmpty, normalizedFollowUp.contains(phrase) {
                    followUpMatches += 1
                }
            }
            // Capped, so a law with lots of overlapping keywords can't take over a follow-up.
            documentBoost[d] += Double(min(followUpMatches, 3))
            documentBoost[d] += Double(documentTitleTerms[d].intersection(queryTerms).count) * 0.8
            if citedSections.contains(where: { document.citation.lowercased().hasSuffix($0) }) {
                documentBoost[d] += 12
            }
        }

        let passageCount = Double(max(passages.count, 1))
        func idf(_ term: String) -> Double {
            let n = Double(documentFrequency[term] ?? 0)
            return log(1 + (passageCount - n + 0.5) / (n + 0.5))
        }
        let k1 = 1.2, b = 0.75

        var scored: [(score: Double, passage: IndexedPassage)] = []
        for passage in passages where documents[passage.document].applies(to: state) {
            var score = documentBoost[passage.document]
            let norm = k1 * (1 - b + b * Double(passage.length) / averageLength)
            for (terms, weight) in [(queryTerms, 1.0), (followUpTerms, 0.4)] {
                for term in terms {
                    guard let occurrences = passage.terms[term] else { continue }
                    let tf = Double(occurrences)
                    score += weight * idf(term) * tf * (k1 + 1) / (tf + norm)
                }
            }
            // Prefer a section's opening subsection, which usually states the rule itself.
            if passage.passage == 0 { score += 0.3 }
            if score > 0 { scored.append((score, passage)) }
        }
        scored.sort { $0.score > $1.score }
        guard let best = scored.first?.score, best >= 6 else { return [] }

        var excerpts: [LawExcerpt] = []
        var perDocument: [Int: Int] = [:]
        var used = 0
        for (score, passage) in scored {
            guard excerpts.count < limit, score >= best * 0.4 else { break }
            guard perDocument[passage.document, default: 0] < 2 else { continue }
            let document = documents[passage.document]
            let text = document.passages[passage.passage]
            guard used + text.text.count <= characterBudget || excerpts.isEmpty else { continue }
            used += text.text.count
            perDocument[passage.document, default: 0] += 1
            excerpts.append(LawExcerpt(label: text.label, text: text.text, document: document))
        }
        return excerpts
    }

    /// Formats excerpts for the model's prompt. Each excerpt is led by its own name
    /// (like “MCL 257.742”) rather than a number such as “[2]”, so the model names the
    /// law in words people understand instead of echoing a bracket number.
    static func promptContext(for excerpts: [LawExcerpt]) -> String {
        guard !excerpts.isEmpty else {
            return "Official sources: none of Sal's official excerpts matched this question."
        }
        let lines = excerpts.map { excerpt in
            let document = excerpt.document
            let act = document.kind == "guidance" || document.act.isEmpty ? document.source : document.act
            return "- \(excerpt.label) (\(act)): \(excerpt.text)"
        }
        return "Official sources:\n" + lines.joined(separator: "\n")
    }

    /// Unique sources in the order they were given to the model.
    static func citations(for excerpts: [LawExcerpt]) -> [LawCitation] {
        var seen = Set<String>()
        return excerpts.map(\.citation).filter { seen.insert($0.id).inserted }
    }

    // MARK: - Text processing

    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
        let cleaned = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "." ? Character($0) : " " }
        return String(cleaned)
            .replacingOccurrences(of: #"(?<![0-9])\.|\.(?![0-9])"#, with: " ", options: .regularExpression)
            .split(separator: " ").joined(separator: " ")
    }

    static func terms(in text: String) -> [String] {
        normalize(text).split(separator: " ").compactMap { piece in
            let word = String(piece)
            guard word.count > 1, !stopWords.contains(word) else { return nil }
            return stem(word)
        }
    }

    private static func stem(_ word: String) -> String {
        guard word.first?.isLetter == true, word.count > 4 else { return word }
        if ["ches", "shes", "sses", "xes"].contains(where: { word.hasSuffix($0) }) { return String(word.dropLast(2)) }
        if word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ing") { return String(word.dropLast(3)) }
        if word.hasSuffix("ed") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }

    /// True when a question leans on the one before it, like “what if I refuse?”,
    /// “what about at a red light?” or “is that a ticket?”.
    static func isFollowUp(_ question: String) -> Bool {
        let normalized = " \(normalize(question)) "
        if followUpOpeners.contains(where: { normalized.hasPrefix(" \($0) ") }) { return true }
        if followUpPronouns.contains(where: { normalized.contains(" \($0) ") }) { return true }
        return terms(in: question).count <= 1
    }

    private static let followUpOpeners = [
        "what if", "what about", "how about", "and", "but", "also", "then", "so what", "ok what", "okay what",
        "y si", "y que", "que tal", "pero", "tambien", "entonces"
    ]

    private static let followUpPronouns = ["that", "this", "those", "them", "eso", "esto", "ese", "esa"]

    /// Section numbers named in a question, like “602a” from “MCL 257.602a” or “section 602a”.
    static func citedSections(in text: String) -> [String] {
        let lowered = text.lowercased()
        var sections: [String] = []
        for match in lowered.matches(of: /\b\d{1,3}\.(\d+[a-z]?)\b/) {
            sections.append(String(match.1))
        }
        for match in lowered.matches(of: /\b(?:section|sec\.?|seccion|sección)\s*(\d+[a-z]?)\b/) {
            sections.append(String(match.1))
        }
        return sections.map { "." + $0 }
    }

    /// Adds legal terms for everyday words, including common Spanish ones, so a question
    /// like “can I get a DUI for weed?” finds the statute's wording.
    static func expand(_ question: String) -> String {
        let normalized = " \(normalize(question)) "
        var extra: [String] = []
        func mentions(_ words: [String]) -> Bool { words.contains { normalized.contains(" \($0) ") } }
        for (words, terms) in synonyms where mentions(words) {
            extra.append(terms)
        }
        for (words, context, terms) in contextualSynonyms where mentions(words) && mentions(context) {
            extra.append(terms)
        }
        return ([question] + extra).joined(separator: " ")
    }

    private static let synonyms: [([String], String)] = [
        (["drunk", "dui", "dwi", "buzzed", "drinking", "borracho", "ebrio", "tomado"], "operating while intoxicated alcohol"),
        (["weed", "pot", "cannabis", "thc", "edible", "edibles", "marijuana", "mariguana", "marihuana"], "marihuana"),
        (["pulled", "stopped", "pullover", "detenido", "paro", "pararon"], "traffic stop stopping detain"),
        (["cop", "cops", "officer", "policia", "oficial"], "police officer"),
        (["breathalyzer", "breath", "aliento", "soplar"], "preliminary chemical breath analysis"),
        (["blood", "sangre"], "chemical test blood"),
        (["refuse", "refusing", "negarme", "negarse", "rechazar"], "refuse refusal consent"),
        (["search", "searched", "registrar", "registro", "revisar", "esculcar"], "search seizure warrant"),
        (["silent", "silence", "callar", "silencio"], "compelled witness against himself self-incrimination"),
        (["lawyer", "attorney", "abogado"], "counsel"),
        (["gun", "guns", "pistol", "firearm", "arma", "pistola"], "pistol firearm concealed"),
        (["seatbelt", "cinturon"], "safety belt"),
        (["insurance", "seguro", "aseguranza"], "insurance security"),
        (["license", "licencia"], "operator license"),
        (["registration", "registracion", "tarjeta"], "registration certificate"),
        (["ticket", "tickets", "multa", "infraccion"], "citation civil infraction"),
        (["crash", "accident", "accidente", "choque", "chocar"], "accident"),
        (["speed", "speeding", "velocidad"], "speed limit miles per hour"),
        (["arrest", "arrested", "arrestar", "arresto"], "arrest warrant"),
        (["run", "flee", "huir", "escapar"], "flee elude")
    ]

    /// Synonyms that only apply when another word shows what the question is about.
    /// A phone only points to the hands-free law when the question is about using it while
    /// driving; “can I record the police with my phone” or “can they search my phone” is not.
    private static let contextualSynonyms: [([String], [String], String)] = [
        (["phone", "phones", "cellphone", "texting", "text", "texts", "celular", "telefono", "mensaje", "mensajes"],
         ["drive", "driving", "drives", "driver", "while", "wheel", "red light", "stop light", "stoplight", "gps",
          "navigation", "hold", "holding", "handheld", "hands free", "hand", "call", "calling", "talk", "talking",
          "mount", "lap", "manejando", "manejar", "maneje", "conduciendo", "conducir"],
         "mobile electronic device")
    ]

    private static let stopWords: Set<String> = [
        "the", "a", "an", "and", "or", "of", "to", "in", "on", "at", "for", "by", "with", "is", "are", "be", "was",
        "it", "if", "my", "me", "i", "you", "your", "can", "do", "does", "what", "when", "how", "who", "this", "that",
        "there", "they", "them", "as", "from", "not", "any", "but", "so", "have", "has", "will", "shall", "may",
        "which", "under", "than", "more", "other", "person", "individual", "section", "subsection", "act", "mcl",
        "michigan", "state", "law", "laws", "legal", "rule", "rules", "about", "get", "am", "im", "need",
        "el", "la", "los", "las", "un", "una", "de", "del", "que", "en", "y", "o", "por", "para", "mi", "es",
        "si", "lo", "se", "con", "como", "puedo", "pueden", "puede", "cuando", "al"
    ]
}
