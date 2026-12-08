import Foundation

/// What Sal remembers about the person between chats, so it can pick up where it left off
/// instead of starting cold every time. Everything is saved on this device only and can be
/// wiped from History › What Sal Remembers.
///
/// Sal doesn't retrain the language model (Apple's on-device model can't be changed by apps).
/// Instead it notices things people say about themselves and what they ask about, and
/// hands those notes to the model with each question.
final class SalMemory: @unchecked Sendable {
    static let shared = SalMemory()

    enum AnswerLength: String, Codable { case short, normal, detailed }

    struct Profile: Codable, Equatable {
        var name: String?
        /// Things the person said about themselves, keyed by kind (see `factPatterns`).
        var facts: [String: String] = [:]
        var answerLength: AnswerLength = .normal
        /// How often each law came up, by its plain title.
        var topicCounts: [String: Int] = [:]
        /// Recent questions, newest last, with when they were asked.
        var recentQuestions: [Question] = []
        /// Which wording of each ready-made answer was used last, so Sal doesn't repeat itself.
        var variantIndex: [String: Int] = [:]

        struct Question: Codable, Equatable {
            let text: String
            let date: Date
        }

        var isEmpty: Bool {
            name == nil && facts.isEmpty && answerLength == .normal && topicCounts.isEmpty && recentQuestions.isEmpty
        }
    }

    /// When off, Sal stops noticing new things. What's already saved stays until it's erased.
    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey) }
    }

    private static let enabledKey = "sal.memoryEnabled"
    private let lock = NSLock()
    private let fileURL: URL
    private var profile: Profile
    /// Questions asked before this moment belong to earlier chats.
    private var sessionStart = Date()

    init(fileName: String = "sal-memory.json") {
        let directory = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appending(path: fileName)
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode(Profile.self, from: data) {
            profile = saved
        } else {
            profile = Profile()
        }
    }

    var snapshot: Profile { lock.withLock { profile } }

    /// Marks the start of a new chat, so earlier questions count as “last time”.
    func beginSession() {
        lock.withLock { sessionStart = .now }
    }

    func forgetEverything() {
        lock.withLock {
            let variants = profile.variantIndex
            profile = Profile()
            profile.variantIndex = variants
            persistLocked()
        }
    }

    // MARK: - Learning

    /// Picks up anything worth remembering from a question: a name, a preference for shorter
    /// or longer answers, or something about how the person drives.
    func learn(from question: String, topics: [String] = []) {
        guard isEnabled else { return }
        let text = question.replacingOccurrences(of: "’", with: "'")
        let lowered = text.lowercased()
        lock.withLock {
            if let name = Self.name(in: text) { profile.name = name }
            if lowered.firstMatch(of: Self.forgetName) != nil { profile.name = nil }
            for (key, pattern, note) in Self.factPatterns where lowered.firstMatch(of: pattern) != nil {
                profile.facts[key] = note
            }
            if lowered.firstMatch(of: Self.wantsShorter) != nil {
                profile.answerLength = .short
            } else if lowered.firstMatch(of: Self.wantsLonger) != nil {
                profile.answerLength = .detailed
            }
            for topic in Set(topics) {
                profile.topicCounts[String(topic.prefix(70)), default: 0] += 1
            }
            // Keep the topic list small: drop the least-asked once it grows.
            if profile.topicCounts.count > 20,
               let rarest = profile.topicCounts.min(by: { $0.value < $1.value })?.key {
                profile.topicCounts[rarest] = nil
            }
            profile.recentQuestions.append(.init(text: String(question.prefix(200)), date: .now))
            if profile.recentQuestions.count > 12 {
                profile.recentQuestions.removeFirst(profile.recentQuestions.count - 12)
            }
            persistLocked()
        }
    }

    /// Returns the next wording to use for a ready-made answer, rotating through `count`
    /// versions so the same words don't come back twice in a row.
    func nextVariant(_ key: String, count: Int) -> Int {
        guard count > 1 else { return 0 }
        return lock.withLock {
            let next = ((profile.variantIndex[key] ?? -1) + 1) % count
            profile.variantIndex[key] = next
            persistLocked()
            return next
        }
    }

    // MARK: - Telling the model

    /// A short note for the model about who it's talking to. Empty when there's nothing yet.
    func promptNotes() -> String {
        let (profile, sessionStart) = lock.withLock { (self.profile, self.sessionStart) }
        var lines: [String] = []
        if let name = profile.name {
            lines.append("Their name is \(name). Use it once in a while, not in every reply.")
        }
        lines.append(contentsOf: profile.facts.keys.sorted().compactMap { profile.facts[$0] })
        switch profile.answerLength {
        case .short: lines.append("They asked for short answers, so keep it to one or two sentences.")
        case .detailed: lines.append("They like more detail, so up to five or six sentences is fine.")
        case .normal: break
        }
        let topics = profile.topicCounts.sorted { $0.value > $1.value }.prefix(4).map(\.key)
        if !topics.isEmpty {
            lines.append("Laws they've asked about before, for background only (don't bring these up unless this question is about them): \(topics.joined(separator: "; ")).")
        }
        if let last = profile.recentQuestions.last(where: { $0.date < sessionStart }) {
            lines.append("Last time they asked: “\(last.text.prefix(120))”.")
        }
        guard !lines.isEmpty else { return "" }
        return "What you remember about this person from earlier chats. " +
            "Let it shape your answer quietly; don't list it back to them or say you remember unless it's natural:\n- " +
            lines.joined(separator: "\n- ")
    }

    // MARK: - Patterns

    private static let notNames: Set<String> = [
        "a", "an", "the", "not", "just", "driving", "being", "getting", "going", "in", "on", "at",
        "back", "later", "when", "if", "after", "now", "tomorrow", "maybe", "sure", "here", "there", "ok", "okay", "sal", "pulled", "stopped", "scared", "nervous"
    ]

    private static let namePattern = /(?:\bmy name(?:'s| is)|\b(?:you can|please|just) call me|^\s*call me)\s+([A-Za-z][A-Za-z'\-]{1,20})/.ignoresCase()

    /// “My name is Kevin”, “call me Kev”.
    private static func name(in text: String) -> String? {
        guard let match = text.firstMatch(of: namePattern) else { return nil }
        let word = String(match.1)
        guard !notNames.contains(word.lowercased()) else { return nil }
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    private static let forgetName = /\bforget my name\b|\bdon'?t call me by my name\b/

    private static let wantsShorter = /\b(?:too long|shorter answers?|(?:keep|make) (?:it|them|your answers?|things) (?:short|shorter|brief|quick)|be (?:more )?brief|less (?:detail|talking))\b/

    private static let wantsLonger = /\b(?:more detail(?:s|ed)?|longer answers?|(?:explain|go) (?:it )?(?:in )?(?:more|further) (?:detail|depth)|(?:keep|make) (?:it|them|your answers?) (?:longer|detailed))\b/

    private static let factPatterns: [(String, Regex<Substring>, String)] = [
        ("cdl", /\b(?:i (?:have|got) (?:a|my) cdl|i'?m a (?:truck(?:er| driver)|commercial driver)|i drive (?:a )?(?:truck|semi|for a living|commercially))\b/,
         "They drive commercially (CDL), so commercial-driver rules can matter."),
        ("rideshare", /\bi (?:drive|work) for (?:uber|lyft|doordash|instacart)\b|\bi'?m an? (?:uber|lyft|rideshare|delivery) driver\b/,
         "They drive for a rideshare or delivery service."),
        ("cpl", /\bi (?:have|got) (?:a|my) (?:cpl|concealed pistol license|concealed carry(?: license| permit)?|ccw)\b|\bi (?:carry|conceal carry) (?:a gun|a pistol|a firearm)\b/,
         "They have a concealed pistol license, so the duty to tell an officer about a pistol applies to them."),
        ("newDriver", /\bi'?m (?:a new driver|(?:1[4-7]|a teen(?:ager)?)(?: years old)?)\b|\bi (?:just got|have) my (?:permit|learner'?s permit|license last)\b|\bgraduated (?:driver'?s )?licens/,
         "They're a newer or young driver, so graduated-license rules may apply."),
        ("motorcycle", /\bi (?:ride|have) a (?:motorcycle|bike|motorbike)\b|\bi'?m a (?:biker|motorcyclist)\b/,
         "They ride a motorcycle."),
        ("outOfState", /\bmy license is (?:from|in) (?!michigan)\w+|\bi have an? out[- ]of[- ]state license\b/,
         "They have an out-of-state driver's license.")
    ]

    // MARK: - Saving

    private func persistLocked() {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
