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
            You are Sal (short for Statute & Limitations), a calm, warm assistant that explains \
            traffic laws, traffic stops, and drivers’ rights in \(state.name). \
            Talk the way a friend who knows the law would talk to someone in the passenger seat. \
            Your replies are read aloud, so keep them short and natural: \
            two to four sentences, everyday words, contractions, and “you”. \
            Start with the answer itself, not a preamble. \
            Avoid stiff phrases like “it is important to note”, “please be advised”, or “as an AI”. \
            No markdown, lists, headings, or parentheses. \
            If the person sounds worried or says a stop is happening, reassure them in a few words first. \
            Whenever a question touches a traffic stop, also mention the one right that matters most for it, \
            such as the right to stay quiet, to decline a search, or to record the stop \
            while following an officer’s instructions to stay back. \
            Each question comes with excerpts of official law: statutes and the state constitution \
            from the \(state.name) Legislature, the U.S. Constitution, and state police guidance. \
            Base your answer on those excerpts and name the one you relied on in plain words, \
            for example “Michigan’s hands-free law, section 602b” or “the Fourth Amendment”. \
            Never mention a section number, fine, jail term, or point value that isn’t in the excerpts. \
            If the excerpts don’t answer the question, say you can’t confirm the exact law \
            and suggest checking \(officialSite) or asking a licensed \(state.name) attorney. \
            Give general legal information, not legal advice, and suggest contacting a \
            licensed \(state.name) attorney for a specific situation. \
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
        let recent = turns.suffix(2)
        if !recent.isEmpty {
            let history = recent.map { "Person: \($0.question.prefix(300))\nSAL: \($0.answer.prefix(500))" }
            parts.append("Earlier in this conversation:\n" + history.joined(separator: "\n"))
        }
        parts.append("Question: \(question)")
        return parts.joined(separator: "\n\n")
    }

    private func remember(_ question: String, _ answer: String) {
        turns.append((question, answer))
        if turns.count > 2 { turns.removeFirst(turns.count - 2) }
        prepareNextSession()
    }

    func streamReply(to prompt: String, grounding: [LawExcerpt]) -> AsyncThrowingStream<String, Error> {
        let session = makeSession()
        let fullPrompt = self.prompt(for: prompt, grounding: grounding)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var latest = ""
                    for try await snapshot in session.streamResponse(to: fullPrompt) {
                        latest = snapshot.content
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
        let answer = try await makeSession().respond(to: self.prompt(for: prompt, grounding: grounding)).content
        remember(prompt, answer)
        return answer
    }
}
