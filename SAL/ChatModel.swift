import Foundation
import Observation

@MainActor
@Observable
final class ChatModel {
    typealias Message = ChatMessage

    let state: USState
    let speech = SpeechOutput()
    let mic = SpeechInput()

    private(set) var messages: [Message] = []
    private(set) var isThinking = false
    var draft = ""
    var errorMessage: String?
    var speaksReplies = true

    /// The language Sal listens in. Replies follow whatever language the person uses.
    var language = SpeechLanguage.current {
        didSet {
            SpeechLanguage.current = language
            speech.preferredLanguage = language
            // Restart listening so the new language takes effect right away.
            if mic.isListening {
                mic.stop()
                if handsFree { listenHandsFree() }
            }
        }
    }

    /// When on, Sal listens continuously for “Hey Sal” followed by a question,
    /// and starts listening again after each answer.
    var handsFree = false {
        didSet {
            guard handsFree != oldValue else { return }
            if !handsFree {
                stopHandsFree()
            } else if !isEnablingHandsFree {
                listenHandsFree()
            }
        }
    }

    /// True once “Hey Sal” has been heard and Sal is capturing the question.
    private(set) var heardWakeWord = false

    /// True while Sal waits a few seconds after answering for a follow-up, with no wake word needed.
    private(set) var isListeningForFollowUp = false

    /// True while the person is holding the circle down to talk (push-to-talk).
    private(set) var isPushToTalk = false

    /// How long Sal keeps listening for a follow-up after answering before going back to “Hey Sal”.
    static let followUpWindow: Duration = .seconds(5)

    /// Set when the on-device model can't be used on this device.
    let unavailableMessage: String?

    @ObservationIgnored private let history: ChatHistoryStore
    @ObservationIgnored private var responder: (any ChatResponder)?
    @ObservationIgnored private var replyTask: Task<Void, Never>?
    @ObservationIgnored private var conversationID = UUID()
    /// Where the question starts in the hands-free transcript; nil until the wake word is heard.
    @ObservationIgnored private var questionStart: Int?
    @ObservationIgnored private var silenceTask: Task<Void, Never>?
    @ObservationIgnored private var isEnablingHandsFree = false
    /// True after a spoken question, so Sal listens for a follow-up once it finishes answering.
    @ObservationIgnored private var isInConversation = false
    /// Finishes a push-to-talk question a moment after the circle is let go.
    @ObservationIgnored private var pushToTalkTask: Task<Void, Never>?
    /// Ready-made rights answers already given in this chat, so a repeat gets a short recap.
    @ObservationIgnored private var briefingsGiven: Set<StopBriefing.Kind> = []

    init(state: USState, history: ChatHistoryStore) {
        self.state = state
        self.history = history
        switch LocalAssistant.makeResponder(for: state) {
        case .success(let responder):
            self.responder = responder
            unavailableMessage = nil
        case .failure(let reason):
            responder = nil
            unavailableMessage = reason.message
        }
        speech.preferredLanguage = language
        SalMemory.shared.beginSession()
        mic.onTranscript = { [weak self] text in self?.handleHandsFreeTranscript(text) }
        speech.onFinishedSpeaking = { [weak self] in self?.resumeHandsFreeIfNeeded() }
    }

    var orbMode: PulsingOrb.Mode {
        if speech.isSpeaking { return .speaking }
        if isThinking { return .thinking }
        // While waiting for “Hey Sal”, the orb rests instead of looking like it's taking a question.
        if mic.isListening && (!handsFree || heardWakeWord || isPushToTalk) { return .listening }
        return .idle
    }

    var isWaitingForWakeWord: Bool { handsFree && mic.isListening && !heardWakeWord }

    var hasConversation: Bool { messages.contains { $0.role == .user } }

    /// Introduces Sal the very first time the chat opens, and never again after that.
    /// If the on-device model can't run, explains why every time instead.
    func greetIfNeeded() {
        guard messages.isEmpty else { return }
        if let unavailableMessage {
            messages.append(Message(role: .assistant, text: unavailableMessage))
            return
        }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.hasIntroducedKey) else { return }
        defaults.set(true, forKey: Self.hasIntroducedKey)
        let greeting = "Hi, I’m Sal. Ask me anything about traffic stops, traffic laws, or your rights on the road in \(state.name)."
        messages.append(Message(role: .assistant, text: greeting))
        if speaksReplies { speech.speak(greeting) }
    }

    private static let hasIntroducedKey = "sal.hasIntroduced"

    /// Starts a fresh conversation. The previous one stays in History.
    func startNewChat() {
        tearDown()
        messages = []
        conversationID = UUID()
        briefingsGiven = []
        SalMemory.shared.beginSession()
        // A new session so the model doesn't carry context over from the last conversation.
        if case .success(let responder) = LocalAssistant.makeResponder(for: state) {
            self.responder = responder
        }
        greetIfNeeded()
        // When the greeting is spoken, listening resumes after it; when muted, resume now.
        resumeHandsFreeIfNeeded()
    }

    func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        // A typed question ends any spoken back-and-forth.
        endConversation()
        send(text)
    }

    func toggleListening() {
        if handsFree {
            // In hands-free mode the mic button skips the wake word, or sends what's been said so far.
            if heardWakeWord { finishHandsFreeQuestion() } else { listenHandsFree(skipWakeWord: true) }
            return
        }
        if mic.isListening {
            // Send whatever was heard when the person taps the mic again.
            send(mic.stop())
            return
        }
        speech.stop()
        Task {
            do {
                try await mic.start(language: language)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - The circle (tap or hold to talk)

    /// A tap on the circle: stops Sal if it's talking, otherwise starts or sends a question,
    /// just like the mic button.
    func tapOrb() {
        guard !isPushToTalk else { return }
        if speech.isSpeaking {
            stopSpeaking()
        } else if !isThinking, unavailableMessage == nil {
            toggleListening()
        }
    }

    /// The circle is being held down: cut Sal off if it's talking and start listening.
    /// Works with or without hands-free, and skips the “Hey Sal” wake word.
    func beginPushToTalk() {
        guard unavailableMessage == nil, !isThinking else { return }
        pushToTalkTask?.cancel()
        pushToTalkTask = nil
        silenceTask?.cancel()
        speech.stop()
        endConversation()
        heardWakeWord = false
        questionStart = nil
        isPushToTalk = true
        Task {
            do {
                try await mic.start(language: language)
            } catch {
                isPushToTalk = false
                errorMessage = error.localizedDescription
                resumeHandsFreeIfNeeded()
            }
        }
    }

    /// The circle was let go: send what was said. Waits a beat first so the last word,
    /// often still being recognized at the moment of release, isn't cut off.
    func endPushToTalk() {
        guard isPushToTalk, pushToTalkTask == nil else { return }
        pushToTalkTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            let question = Self.cleanQuestion(mic.stop())
            isPushToTalk = false
            pushToTalkTask = nil
            if question.isEmpty {
                resumeHandsFreeIfNeeded()
            } else {
                send(question)
            }
        }
    }

    private func cancelPushToTalk() {
        pushToTalkTask?.cancel()
        pushToTalkTask = nil
        isPushToTalk = false
    }

    /// Interrupts Sal mid-sentence.
    func stopSpeaking() {
        speech.stop()
        resumeHandsFreeIfNeeded()
    }

    func send(_ text: String) {
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isThinking else { return }
        // Someone being pulled over, or asking about filming, gets their rights right away.
        // This works even on phones that can't run the on-device model.
        if let kind = StopBriefing.kind(of: prompt, state: state),
           let answer = StopBriefing.answer(to: prompt, state: state, alreadyGiven: briefingsGiven) {
            briefingsGiven.insert(kind)
            SalMemory.shared.learn(from: prompt, topics: [kind == .recording ? "Recording the police" : "Rights at a traffic stop"])
            giveReadyAnswer(answer, after: prompt)
            return
        }
        guard let responder else {
            errorMessage = unavailableMessage
            return
        }

        speech.stop()
        mic.stop()
        heardWakeWord = false
        // The model answers in the question's language, so voice the reply in that language.
        speech.languageHint = SpeechLanguage.detectLanguage(of: prompt) ?? language.languageCode
        // Look up the official law text the answer should rest on.
        let previousQuestion = messages.last { $0.role == .user }?.text
        let grounding = LawLibrary.shared.search(prompt, state: state, previousQuestion: previousQuestion)
        // Remember who's asking and what about, so later answers (and later chats) fit them better.
        SalMemory.shared.learn(from: prompt, topics: grounding.prefix(2).map(\.document.displayTitle))
        messages.append(Message(role: .user, text: prompt))
        let sources = LawLibrary.citations(for: grounding)
        let reply = Message(role: .assistant, text: "", sources: sources.isEmpty ? nil : sources)
        messages.append(reply)
        isThinking = true

        replyTask = Task {
            var spokenCount = 0
            do {
                for try await partial in responder.streamReply(to: prompt, grounding: grounding) {
                    // Look the reply up by ID; the conversation may have been reset mid-stream.
                    guard let index = messages.firstIndex(where: { $0.id == reply.id }) else { break }
                    messages[index].text = partial
                    spokenCount = speakCompletedSentences(in: partial, from: spokenCount)
                }
                if let finished = messages.first(where: { $0.id == reply.id }) {
                    speakRemainder(of: finished.text, from: spokenCount)
                }
            } catch {
                if let index = messages.firstIndex(where: { $0.id == reply.id }), messages[index].text.isEmpty {
                    messages.remove(at: index)
                }
                if !(error is CancellationError) {
                    errorMessage = "Sal couldn’t answer that. \(error.localizedDescription)"
                }
            }
            // A cancelled reply belongs to a conversation that was already reset.
            guard !Task.isCancelled else { return }
            isThinking = false
            saveToHistory()
            resumeHandsFreeIfNeeded()
        }
    }

    /// Shows and speaks one of Sal's ready-made answers about rights at a stop.
    private func giveReadyAnswer(_ answer: StopBriefing.Answer, after prompt: String) {
        speech.stop()
        mic.stop()
        heardWakeWord = false
        speech.languageHint = "en"
        messages.append(Message(role: .user, text: prompt))
        let sources = answer.citations
        messages.append(Message(role: .assistant, text: answer.text, sources: sources.isEmpty ? nil : sources))
        saveToHistory()
        if speaksReplies { speech.speak(answer.text) }
        // When muted, go straight back to listening; otherwise that happens after Sal finishes.
        resumeHandsFreeIfNeeded()
    }

    private func saveToHistory() {
        guard hasConversation else { return }
        history.save(Conversation(id: conversationID, state: state, updatedAt: .now, messages: messages))
    }

    // MARK: - Hands-free (“Hey Sal”)

    /// Matches “Hey Sal” and the ways speech recognition tends to spell it, in several languages.
    private static let wakePhrase = /\b(?:hey|hi|hay|ey|ok|okay|oye|hé|hallo)[\s,.!]*(?:sal|saul|sol|sahl|sall)\b/.ignoresCase()

    /// Starts listening for “Hey Sal”, or for a question directly when `skipWakeWord` is set
    /// (for example after tapping the mic or “Talk to Sal” in CarPlay).
    /// With `followUp`, Sal listens for a question without the wake word for `followUpWindow`,
    /// then goes back to waiting for “Hey Sal” if nothing is said.
    func listenHandsFree(skipWakeWord: Bool = false, followUp: Bool = false) {
        guard unavailableMessage == nil else {
            errorMessage = unavailableMessage
            handsFree = false
            return
        }
        if !handsFree {
            isEnablingHandsFree = true
            handsFree = true
            isEnablingHandsFree = false
        }
        speech.stop()
        silenceTask?.cancel()
        isListeningForFollowUp = followUp
        heardWakeWord = skipWakeWord || followUp
        questionStart = heardWakeWord ? 0 : nil
        guard !isThinking else { return }
        Task {
            do {
                try await mic.start(language: language)
            } catch {
                errorMessage = error.localizedDescription
                handsFree = false
                return
            }
            // The follow-up window starts once the mic is actually on.
            guard followUp, isListeningForFollowUp, mic.isListening, mic.transcript.isEmpty else { return }
            silenceTask?.cancel()
            silenceTask = Task {
                try? await Task.sleep(for: Self.followUpWindow)
                guard !Task.isCancelled else { return }
                finishHandsFreeQuestion()
            }
        }
    }

    /// Turns hands-free back on without starting the mic yet, so the greeting can play first.
    /// Listening starts from `resumeAudio()` or when Sal finishes speaking.
    func restoreHandsFree() {
        guard !handsFree, unavailableMessage == nil else { return }
        isEnablingHandsFree = true
        handsFree = true
        isEnablingHandsFree = false
    }

    private func stopHandsFree() {
        silenceTask?.cancel()
        endConversation()
        heardWakeWord = false
        questionStart = nil
        mic.stop()
    }

    private func resumeHandsFreeIfNeeded() {
        guard handsFree, !isPushToTalk, !isThinking, !speech.isSpeaking, !mic.isListening else { return }
        // Mid-conversation, keep listening for a follow-up so the person doesn't need “Hey Sal” again.
        listenHandsFree(followUp: isInConversation)
    }

    /// Goes back to waiting for “Hey Sal” before the next question.
    private func endConversation() {
        isInConversation = false
        isListeningForFollowUp = false
    }

    private func handleHandsFreeTranscript(_ text: String) {
        guard handsFree, !isPushToTalk else { return }
        if questionStart == nil, let match = text.firstMatch(of: Self.wakePhrase) {
            questionStart = text.distance(from: text.startIndex, to: match.range.upperBound)
            heardWakeWord = true
        }
        guard let questionStart else { return }

        // Send once the person pauses. Allow longer if they've only said “Hey Sal” so far.
        let question = Self.cleanQuestion(String(text.dropFirst(questionStart)))
        // During a follow-up window, stray sounds that aren't words don't extend it.
        if isListeningForFollowUp && question.isEmpty { return }
        silenceTask?.cancel()
        silenceTask = Task {
            try? await Task.sleep(for: .seconds(question.isEmpty ? 6 : 1.6))
            guard !Task.isCancelled else { return }
            finishHandsFreeQuestion()
        }
    }

    private func finishHandsFreeQuestion() {
        silenceTask?.cancel()
        let question = Self.cleanQuestion(String(mic.stop().dropFirst(questionStart ?? 0)))
        let wasFollowUp = isListeningForFollowUp
        isListeningForFollowUp = false
        questionStart = nil
        heardWakeWord = false
        if question.isEmpty {
            // Nothing was said, so the conversation is over until the next “Hey Sal”.
            endConversation()
            resumeHandsFreeIfNeeded()
        } else if wasFollowUp, question.wholeMatch(of: Self.signOff) != nil {
            // “No thanks”, “that's all” and the like close the conversation without asking the model.
            endConversation()
            if speaksReplies { speech.speak(Self.signOffReplies.randomElement()!) }
            resumeHandsFreeIfNeeded()
        } else {
            isInConversation = true
            send(question)
        }
    }

    private static let signOffReplies = [
        "Okay. Just say “Hey Sal” if you need me.",
        "Sounds good. I’m here when you need me.",
        "Got it. Say “Hey Sal” anytime.",
        "Alright, talk soon."
    ]

    /// Short replies that mean the person is done, said in answer to Sal's follow-up listening.
    private static let signOff = /(?:no|nope|nah|no[\s,]+thanks?(?:[\s,]+you)?|that['’]?s[\s,]+(?:all|it)|thanks?(?:[\s,]+you)?(?:[\s,]+sal)?|i['’]?m[\s,]+(?:good|done|all[\s,]+set)|all[\s,]+set|nothing(?:[\s,]+else)?|bye|goodbye|stop)/.ignoresCase()

    /// Trims the question, and drops a leading “Hey Sal” said during a follow-up.
    private static func cleanQuestion(_ text: String) -> String {
        var question = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if let match = question.prefixMatch(of: wakePhrase) {
            question = String(question[match.range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        return question
    }

    // MARK: - Speaking while streaming

    /// Speaks the first sentence as soon as it streams in so Sal responds quickly. The rest is
    /// held back and spoken as one utterance at the end, which keeps intonation flowing
    /// instead of resetting at every sentence. Returns the new count of spoken characters.
    private func speakCompletedSentences(in text: String, from spokenCount: Int) -> Int {
        guard speaksReplies, spokenCount == 0 else { return spokenCount }
        // A sentence ends at . ! ? (or 。！？) followed by whitespace, so "257.625" isn't split.
        guard let match = text.firstMatch(of: /[.!?。！？]["”']?\s/) else { return spokenCount }
        let sentence = text[..<match.range.upperBound]
        speech.speak(String(sentence))
        return sentence.count
    }

    private func speakRemainder(of text: String, from spokenCount: Int) {
        guard speaksReplies, spokenCount < text.count else { return }
        speech.speak(String(text.dropFirst(spokenCount)))
    }

    /// Stops the mic and voice without abandoning a reply that's still generating,
    /// for example when the person switches tabs. Hands-free resumes on `resumeAudio()`.
    func pauseAudio() {
        silenceTask?.cancel()
        cancelPushToTalk()
        endConversation()
        mic.stop()
        speech.stop()
    }

    func resumeAudio() {
        resumeHandsFreeIfNeeded()
    }

    func tearDown() {
        replyTask?.cancel()
        replyTask = nil
        isThinking = false
        pauseAudio()
    }
}
