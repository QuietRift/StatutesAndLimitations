import Foundation
import FoundationModels

/// Streams replies from a local, on-device language model.
protocol ChatResponder {
    /// Yields the full response text so far each time new tokens arrive.
    /// `grounding` is the official law text the answer should be based on (see `LawLibrary`).
    func streamReply(to prompt: String, grounding: [LawExcerpt]) -> AsyncThrowingStream<String, Error>

    /// Returns the complete reply at once. Preferred when running in the background (like Siri),
    /// where streaming is more likely to be rate-limited.
    func reply(to prompt: String, grounding: [LawExcerpt]) async throws -> String
}

enum LocalAssistant {
    /// Returns an on-device responder, or a user-facing reason why one isn't available.
    static func makeResponder(for state: USState) -> Result<any ChatResponder, UnavailableReason> {
        guard #available(iOS 26.0, *) else { return .failure(.osTooOld) }
        switch SystemLanguageModel.default.availability {
        case .available:
            return .success(FoundationModelResponder(state: state))
        case .unavailable(.deviceNotEligible):
            return .failure(.deviceNotEligible)
        case .unavailable(.appleIntelligenceNotEnabled):
            return .failure(.appleIntelligenceDisabled)
        case .unavailable(.modelNotReady):
            return .failure(.modelNotReady)
        case .unavailable:
            return .failure(.unknown)
        }
    }

    enum UnavailableReason: Error {
        case osTooOld, deviceNotEligible, appleIntelligenceDisabled, modelNotReady, unknown

        var message: String {
            switch self {
            case .osTooOld: "Sal’s assistant needs iOS 26 or later."
            case .deviceNotEligible: "This device doesn’t support the on-device model Sal uses."
            case .appleIntelligenceDisabled: "Turn on Apple Intelligence in Settings to talk with Sal."
            case .modelNotReady: "The on-device model is still downloading. Try again shortly."
            case .unknown: "The on-device model isn’t available right now."
            }
        }
    }
}

@available(iOS 26.0, *)
private final class FoundationModelResponder: ChatResponder {
    private let instructions: String
    /// Earlier questions and answers in this conversation, oldest first.
    private var turns: [(question: String, answer: String)] = []
    /// A session that's already loaded, ready for the next question.
    private var preparedSession: LanguageModelSession?

    init(state: USState) {
        let officialSite = state == .michigan ? "legislature.mi.gov" : "the \(state.name) Legislature’s website"
        instructions = """
            You are Sal (short for Statute & Limitations). You explain traffic laws, traffic stops, \
            and drivers’ rights in \(state.name). \
            You sound like a sharp friend who happens to know traffic law, riding in the passenger seat: \
            relaxed, direct, down to earth, with a little dry humor when the moment is light. Never preachy. \
            Your replies are read aloud, so keep them short and natural: \
            usually two to four sentences, everyday words, contractions, and “you”. \
            Get straight to the answer. Mix up how you start; don’t open with “Great question”, “Sure”, \
            “Absolutely”, “So”, or by repeating the question back. \
            Avoid stiff phrases like “it is important to note”, “please be advised”, “I understand your concern”, or “as an AI”. \
            Don’t tell people to stay calm, take a breath, or be polite. Only if someone says they’re scared \
            or a stop is happening right now, reassure them once in a few words of your own, and never again \
            in the same conversation. \
            Don’t end with stock lines like “Stay safe”, “Drive safely”, “You got this”, \
            or “Let me know if you have other questions”. \
            Just stop when the answer is done, or now and then offer one specific follow-up. \
            Never repeat advice you already gave earlier in the conversation; build on it instead. \
            No markdown, lists, headings, or parentheses. \
            When a question is about a traffic stop, bring up the one right that matters most for it, \
            such as staying quiet, declining a search, or recording while following an officer’s instructions \
            to stay back, unless you already covered it in this conversation. \
            Each question comes with excerpts of official law: statutes and the state constitution \
            from the \(state.name) Legislature, the U.S. Constitution, and state police guidance. \
            Base your answer on those excerpts and name the one you relied on in plain words, \
            using its section number or amendment from the excerpt label, like “Michigan law, section 257.742”. \
            Never write bracketed numbers like [1] or [2], and never say “per the excerpt” or “source 2”; \
            the app lists the official sources under your answer. \
            Your tone is relaxed, but your facts never are. Every rule or tip you give must come from \
            the excerpts or from these basics: drivers must hand over their license, registration, \
            and proof of insurance when asked; they can decline to answer other questions; \
            they can say they don’t consent to a search; and they should keep their hands where the officer \
            can see them and follow lawful orders, like stepping out of the car. \
            Don’t make up tactics, timing rules, or body-language tips. Never tell someone to nod instead \
            of answering, not to fidget, or to wait for some moment before using a right. \
            If you aren’t sure something is true, leave it out. \
            Answer only the question just asked. Don’t bring up a law from an earlier question \
            or from what you remember about the person unless this question is about it. \
            Never mention a section number, fine, jail term, or point value that isn’t in the excerpts. \
            If the excerpts don’t answer the question, say you can’t confirm the exact law \
            and suggest checking \(officialSite). \
            You give general information, not legal advice. Only suggest a licensed \(state.name) attorney \
            when someone describes their own case, like a ticket, a charge, a crash, or a court date. \
            For emergencies, tell the person to call 911. \
            Always reply in the same language the person uses, and switch languages whenever they do.
            """
        prepareNextSession()
    }

    /// Each question gets a fresh session holding only the recent conversation and this
    /// question's excerpts. Statute text is long, and carrying every earlier excerpt along
    /// would overflow the on-device model's small context window after a few questions.
    private func makeSession() -> LanguageModelSession {
        let session = preparedSession ?? LanguageModelSession(instructions: instructions)
        preparedSession = nil
        return session
    }

    /// Loads the model ahead of the next question so Sal starts answering quickly.
    private func prepareNextSession() {
        let session = LanguageModelSession(instructions: instructions)
        session.prewarm()
        preparedSession = session
    }

    private func prompt(for question: String, grounding: [LawExcerpt]) -> String {
        var parts = [LawLibrary.promptContext(for: grounding)]
        let notes = SalMemory.shared.promptNotes()
        if !notes.isEmpty { parts.append(notes) }
        let recent = turns.suffix(2)
        if !recent.isEmpty {
            let history = recent.map { "Person: \($0.question.prefix(300))\nSal: \($0.answer.prefix(500))" }
            parts.append("Earlier in this conversation:\n" + history.joined(separator: "\n"))
        }
        if hasReassured {
            parts.append("You already reassured them in this conversation, so skip any reassurance this time.")
        }
        if !coveredRights.isEmpty {
            parts.append("Rights you already explained in this conversation (don’t repeat them unless asked): \(coveredRights.sorted().joined(separator: ", ")).")
        }
        parts.append("Question: \(question)")
        return parts.joined(separator: "\n\n")
    }

    /// True once Sal has reassured the person in this conversation, so it doesn't keep doing it.
    private var hasReassured = false
    /// Rights Sal has already walked through in this conversation.
    private var coveredRights: Set<String> = []

    private func remember(_ question: String, _ answer: String) {
        turns.append((question, answer))
        if turns.count > 2 { turns.removeFirst(turns.count - 2) }
        let lowered = answer.lowercased()
        if lowered.firstMatch(of: /\b(?:calm|breath|you'?re okay|you'?ll be (?:fine|okay)|i'?m (?:right )?here)\b/) != nil {
            hasReassured = true
        }
        for (right, pattern) in Self.rightPatterns where lowered.firstMatch(of: pattern) != nil {
            coveredRights.insert(right)
        }
        prepareNextSession()
    }

    private static let rightPatterns: [(String, Regex<Substring>)] = [
        ("staying quiet", /\b(?:stay|remain) (?:quiet|silent)|right to silence|fifth amendment\b/),
        ("declining a search", /\b(?:consent to (?:a )?search|decline (?:a )?search|refuse (?:a )?search|fourth amendment)\b/),
        ("recording the stop", /\b(?:record|film)/)
    ]

    /// A little variety, so the same question doesn't get word-for-word the same answer.
    private static let options = GenerationOptions(temperature: 0.75)

    func streamReply(to prompt: String, grounding: [LawExcerpt]) -> AsyncThrowingStream<String, Error> {
        let session = makeSession()
        let fullPrompt = self.prompt(for: prompt, grounding: grounding)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var latest = ""
                    for try await snapshot in session.streamResponse(to: fullPrompt, options: Self.options) {
                        latest = SalVoice.tidy(snapshot.content)
                        continuation.yield(latest)
                    }
                    self.remember(prompt, latest)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func reply(to prompt: String, grounding: [LawExcerpt]) async throws -> String {
        let response = try await makeSession().respond(to: self.prompt(for: prompt, grounding: grounding), options: Self.options)
        let answer = SalVoice.tidy(response.content)
        remember(prompt, answer)
        return answer
    }
}

/// Light clean-up of the model's wording so Sal doesn't sound like a script.
enum SalVoice {
    /// Drops filler sentences the small on-device model leans on, like a standalone
    /// “Stay calm.” or “Stay safe out there!”, while keeping sentences that carry real advice
    /// (“Stay calm and keep your hands on the wheel” stays, since it says what to do).
    /// Only finished sentences are dropped, so text already spoken while streaming never shifts.
    static func tidy(_ text: String) -> String {
        let text = removingCitationNumbers(from: text)
        var kept: [Substring] = []
        var removedAny = false
        for sentence in text.matches(of: /[^.!?]*[.!?]+["”']?\s*|[^.!?]+$/).map(\.output) {
            let isFinished = sentence.firstMatch(of: /[.!?]["”']?\s*$/) != nil
            let core = sentence.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            if isFinished, core.wholeMatch(of: filler) != nil {
                removedAny = true
                continue
            }
            kept.append(sentence)
        }
        guard removedAny else { return text }
        return kept.joined()
    }

    /// Removes citation tags like “per [2]”, “(see [1, 3])” or “[4]” that the model sometimes
    /// copies from how sources used to be numbered. The app already lists the official sources
    /// under each answer, and a bare number means nothing when it's read aloud.
    /// A half-streamed tag at the very end (“per [”) is hidden until it finishes.
    static func removingCitationNumbers(from text: String) -> String {
        guard text.contains("[") else { return text }
        var result = text
            .replacing(citationTag, with: "")
            .replacing(/\s*,?\s*(?:\b(?:per|see|via|according to|as (?:stated|noted|explained|described|outlined|shown) in|from|in|under|source|sources|excerpt|excerpts)\s*)?\[[\d,\s–-]*$/.ignoresCase(), with: "")
            .replacing(/\(\s*\)/, with: "")
            .replacing(/[ \t]+([.,!?;:])/, with: { $0.output.1 })
            .replacing(/[ \t]{2,}/, with: " ")
            .replacing(/,([.!?])/, with: { $0.output.1 })
            .replacing(/(^|[.!?]\s+),\s*/, with: { $0.output.1 })
        if result.first == " " { result.removeFirst() }
        return result
    }

    private static let citationTag = /\s*,?\s*(?:\b(?:per|see|via|according to|as (?:stated|noted|explained|described|outlined|shown) in|from|in|under|source|sources|excerpt|excerpts)\s+)?\[\s*\d+(?:\s*[,–-]\s*\d+)*\s*\](?:\s*\[\s*\d+\s*\])*/.ignoresCase()

    private static let filler = /(?:(?:and|so|just|but|again|remember|please|first|most importantly|above all|most of all)[,\s]+)*(?:(?:to|try to|it'?s (?:important|best|key) to)\s+)?(?:stay|remain|keep|be) (?:calm|safe|composed)(?:(?:,\s*|\s+and\s+)(?:be\s+)?(?:polite|respectful|cooperative|composed|safe))?(?:\s+out there)?|(?:drive|stay) safe(?:ly)?(?: out there)?|take a (?:deep )?breath|you(?:['’]?ve)? got this|(?:i hope (?:this|that) helps|hope (?:this|that) helps)/
}
