import SwiftUI

struct ChatView: View {
    /// A question handed over from another tab, such as Laws At A Glance. Cleared once sent.
    @Binding var pendingQuestion: String?
    let onSelectState: (USState) -> Void

    @State private var model: ChatModel
    @State private var showsStatePicker = false
    /// Remembers whether “Hey Sal” hands-free listening was on, so it starts again when the app opens.
    @AppStorage("sal.handsFreeEnabled") private var handsFreeEnabled = false
    @AppStorage("sal.voiceTipDismissed") private var voiceTipDismissed = false
    /// Checked when the chat appears or the app comes back, since people download voices in Settings.
    @State private var hasNaturalVoice = true
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isComposerFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var orbSize = 170.0

    init(state: USState, history: ChatHistoryStore, pendingQuestion: Binding<String?>, onSelectState: @escaping (USState) -> Void) {
        _pendingQuestion = pendingQuestion
        self.onSelectState = onSelectState
        _model = State(initialValue: ChatModel(state: state, history: history))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Button(action: model.stopSpeaking) {
                    PulsingOrb(mode: model.orbMode, wordBeat: model.speech.wordBeat)
                        .frame(width: orbSize, height: orbSize)
                }
                .buttonStyle(.plain)
                .accessibilityHint(model.speech.isSpeaking ? "Stops Sal from speaking." : "")
                .padding(.top, 8)

                Text(statusText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .animation(.default, value: statusText)
                    .padding(.bottom, 8)

                if showsVoiceTip { voiceTip }

                if !model.hasConversation && model.state == .michigan {
                    Button {
                        model.send("I’m being pulled over")
                    } label: {
                        Label("I’m being pulled over", systemImage: "light.beacon.max")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Color.red.opacity(0.12)))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Sal tells you your rights at a traffic stop right away.")
                    .padding(.bottom, 8)
                }

                messageList
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .navigationTitle("Sal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button(action: model.startNewChat) {
                        Image(systemName: "square.and.pencil")
                    }
                    .disabled(!model.hasConversation)
                    .accessibilityLabel("New chat")

                    Button {
                        model.speaksReplies.toggle()
                        if !model.speaksReplies { model.stopSpeaking() }
                    } label: {
                        Image(systemName: model.speaksReplies ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }
                    .accessibilityLabel(model.speaksReplies ? "Mute Sal’s voice" : "Unmute Sal’s voice")

                    Button {
                        model.handsFree.toggle()
                    } label: {
                        Image(systemName: model.handsFree ? "ear.fill" : "ear")
                    }
                    .disabled(model.unavailableMessage != nil)
                    .accessibilityLabel("Hey Sal hands-free")
                    .accessibilityValue(model.handsFree ? "On" : "Off")
                    .accessibilityHint("When on, say “Hey Sal” followed by your question.")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsStatePicker = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.and.ellipse")
                            Text(model.state.rawValue)
                                .fontWeight(.semibold)
                        }
                    }
                    .accessibilityLabel("State: \(model.state.name)")
                    .accessibilityHint("Changes which state’s laws Sal covers.")
                }
            }
            .sheet(isPresented: $showsStatePicker) {
                StateSelectionView(
                    suggestedState: model.state,
                    message: "Choose which state’s laws you want Sal to cover."
                ) { state in
                    showsStatePicker = false
                    guard state != model.state else { return }
                    model.tearDown()
                    onSelectState(state)
                }
            }
            .alert("Something went wrong", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
        .onAppear {
            checkVoice()
            if handsFreeEnabled { model.restoreHandsFree() }
            model.greetIfNeeded()
            sendPendingQuestion()
            model.resumeAudio()
        }
        .onChange(of: pendingQuestion) { sendPendingQuestion() }
        .onChange(of: model.language) { checkVoice() }
        // Also catches hands-free turning itself off, for example when mic access is denied.
        .onChange(of: model.handsFree) { handsFreeEnabled = model.handsFree }
        // Release the mic when the app leaves the screen (for example when CarPlay takes over).
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                checkVoice()
                model.resumeAudio()
            } else {
                model.pauseAudio()
            }
        }
        .onDisappear { model.pauseAudio() }
    }

    private func sendPendingQuestion() {
        guard let question = pendingQuestion else { return }
        pendingQuestion = nil
        model.send(question)
    }

    private var statusText: String {
        switch model.orbMode {
        case .speaking: "Speaking…"
        case .listening:
            if !model.mic.transcript.isEmpty { model.mic.transcript }
            else if model.isListeningForFollowUp { "Anything else? I’m listening…" }
            else { "Listening…" }
        case .thinking: "Thinking…"
        case .idle: model.isWaitingForWakeWord ? "Say “Hey Sal” and ask your question" : "Tap the mic to talk, or type below"
        }
    }

    private var showsVoiceTip: Bool {
        !voiceTipDismissed && model.speaksReplies && !hasNaturalVoice
    }

    private func checkVoice() {
        hasNaturalVoice = SpeechOutput.hasNaturalVoice(for: model.language.languageCode)
    }

    private var voiceSettingsPath: String {
        if #available(iOS 26.0, *) { return "Settings › General › Read & Speak › Voices" }
        return "Settings › Accessibility › Spoken Content › Voices"
    }

    /// Only the basic, robotic-sounding voice is installed. A free download fixes that.
    private var voiceTip: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "waveform")
                .foregroundStyle(.tint)
            Text("Sal sounds much more natural with a downloaded voice. Go to \(voiceSettingsPath), pick your language, and download an Enhanced or Premium voice.")
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                voiceTipDismissed = true
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Dismiss voice tip")
            .padding(.top, -12)
            .padding(.trailing, -12)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var isTakingQuestion: Bool { model.orbMode == .listening }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(model.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.last?.text) {
                guard let last = model.messages.last else { return }
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            Button(action: model.toggleListening) {
                Image(systemName: isTakingQuestion ? "stop.fill" : "mic.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(isTakingQuestion ? Color.red : Color(red: 0, green: 0.31, blue: 1)))
            }
            .buttonStyle(.plain)
            .disabled(model.isThinking || model.unavailableMessage != nil)
            .accessibilityLabel(isTakingQuestion ? "Stop listening and send" : "Talk to Sal")

            Menu {
                Picker("Listening language", selection: $model.language) {
                    ForEach(SpeechLanguage.available) { language in
                        Text(language.nativeName).tag(language)
                    }
                }
            } label: {
                Text(model.language.shortCode)
                    .font(.footnote.weight(.bold))
                    .frame(minWidth: 34, minHeight: 34)
                    .background(Circle().strokeBorder(.tint, lineWidth: 1.5))
            }
            .accessibilityLabel("Listening language")
            .accessibilityValue(model.language.nativeName)

            TextField("Ask about \(model.state.name) traffic laws", text: $model.draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($isComposerFocused)
                .submitLabel(.send)
                .onSubmit(model.sendDraft)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color(.secondarySystemBackground)))
                .disabled(model.unavailableMessage != nil)

            Button(action: model.sendDraft) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 34))
            }
            .disabled(model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isThinking)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

struct MessageBubble: View {
    let message: ChatModel.Message

    private var isUser: Bool { message.role == .user }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if isUser { Spacer(minLength: 40) }
                Group {
                    if message.text.isEmpty {
                        ProgressView()
                    } else {
                        Text(message.text)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isUser ? .white : .primary)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(isUser ? Color(red: 0, green: 0.31, blue: 1) : Color(.secondarySystemBackground))
                )
                if !isUser { Spacer(minLength: 40) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isUser ? "You: \(message.text)" : "Sal: \(message.text)")

            if let sources = message.sources, !sources.isEmpty, !message.text.isEmpty {
                SourceList(sources: sources)
                    .padding(.leading, 6)
                    .padding(.trailing, 40)
            }
        }
    }
}

/// Links to the official text Sal was given, so people can read the law for themselves.
private struct SourceList: View {
    let sources: [LawCitation]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Official sources")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            ForEach(sources) { source in
                Link(destination: source.url) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "building.columns")
                            .imageScale(.small)
                        Text("\(Text(source.citation).fontWeight(.semibold)) · \(source.title)")
                    }
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
                }
                .accessibilityLabel("\(source.citation), \(source.title)")
                .accessibilityHint("Opens the official text.")
            }
        }
    }
}

#Preview {
    ChatView(state: .michigan, history: ChatHistoryStore(fileName: "preview-history.json"), pendingQuestion: .constant(nil), onSelectState: { _ in })
}
