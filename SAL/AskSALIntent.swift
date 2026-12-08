import AppIntents
import Foundation

/// Lets people ask Sal through Siri (“Hey Siri, ask Sal”), including hands-free and in CarPlay.
/// Siri asks for the question, Sal answers on-device, and Siri reads the answer aloud.
struct AskSALIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Sal"
    static let description = IntentDescription("Ask Sal a question about traffic laws, traffic stops, or your rights on the road.")

    @Parameter(title: "Question", requestValueDialog: "What would you like to ask Sal?")
    var question: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let savedCode = UserDefaults.standard.string(forKey: "sal.selectedState") ?? USState.michigan.rawValue
        let state = USState(rawValue: savedCode) ?? .michigan

        let answer: String
        let sources: [LawCitation]
        if let ready = StopBriefing.answer(to: question, state: state) {
            // Being pulled over: answer right away with the ready-made rights briefing.
            answer = ready.text
            sources = ready.citations
        } else {
            let responder: any ChatResponder
            switch LocalAssistant.makeResponder(for: state) {
            case .success(let ready): responder = ready
            case .failure(let reason): throw AskSALError(message: reason.message)
            }
            let grounding = LawLibrary.shared.search(question, state: state)
            SalMemory.shared.learn(from: question, topics: grounding.prefix(2).map(\.document.displayTitle))
            answer = try await responder.reply(to: question, grounding: grounding)
            sources = LawLibrary.citations(for: grounding)
        }

        // Saving happens last, after anything that could make Siri re-run this intent.
        await MainActor.run {
            ChatHistoryStore.shared.save(Conversation(
                state: state,
                updatedAt: .now,
                messages: [
                    ChatMessage(role: .user, text: question),
                    ChatMessage(role: .assistant, text: answer, sources: sources.isEmpty ? nil : sources)
                ]
            ))
        }
        return .result(value: answer, dialog: "\(answer)")
    }
}

private struct AskSALError: Error, CustomLocalizedStringResourceConvertible {
    let message: String
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

struct SALShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskSALIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Ask \(.applicationName) a question",
                "Talk to \(.applicationName)"
            ],
            shortTitle: "Ask Sal",
            systemImageName: "bubble.left.and.bubble.right.fill"
        )
    }
}
