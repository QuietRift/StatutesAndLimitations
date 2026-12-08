import SwiftUI

struct HistoryView: View {
    /// True when History is shown as a sheet from Chat or Laws, so it needs a way to close.
    var showsDoneButton = false

    @Environment(ChatHistoryStore.self) private var history
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsClearAll = false
    @State private var showsMemory = false

    var body: some View {
        NavigationStack {
            Group {
                if history.conversations.isEmpty {
                    ContentUnavailableView(
                        "No conversations yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Your chats with Sal are saved here, on this device only.")
                    )
                } else {
                    List {
                        ForEach(history.conversations) { conversation in
                            NavigationLink(value: conversation) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(conversation.title)
                                        .font(.headline)
                                        .lineLimit(2)
                                    Text("\(conversation.state.name) · \(conversation.updatedAt.formatted(.relative(presentation: .named)))")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .onDelete(perform: history.delete)
                    }
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: Conversation.self) { conversation in
                ConversationDetailView(conversation: conversation)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showsMemory = true
                    } label: {
                        Label("What Sal Remembers", systemImage: "brain.head.profile")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !history.conversations.isEmpty {
                        Button("Clear All", role: .destructive) { confirmsClearAll = true }
                    }
                    if showsDoneButton {
                        Button("Done") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showsMemory) { SalMemoryView() }
            .confirmationDialog("Delete all conversations?", isPresented: $confirmsClearAll, titleVisibility: .visible) {
                Button("Delete All", role: .destructive, action: history.deleteAll)
            } message: {
                Text("This can’t be undone.")
            }
        }
    }
}

/// The History button at the top of Chat and Laws, where the state used to be shown.
struct HistoryButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("History", systemImage: "clock.arrow.circlepath")
                .labelStyle(.titleAndIcon)
        }
        .accessibilityHint("Shows your past chats with Sal and what Sal remembers.")
    }
}

private struct ConversationDetailView: View {
    let conversation: Conversation

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(conversation.messages) { message in
                    MessageBubble(message: message)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .navigationTitle(conversation.updatedAt.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shows what Sal has picked up about the person, and lets them turn it off or erase it.
private struct SalMemoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var profile = SalMemory.shared.snapshot
    @State private var isEnabled = SalMemory.shared.isEnabled
    @State private var confirmsForget = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Let Sal remember", isOn: $isEnabled)
                        .onChange(of: isEnabled) { SalMemory.shared.isEnabled = isEnabled }
                } footer: {
                    Text("Sal notices things you tell it, like your name, how you drive, or that you want shorter answers, and what you ask about most. It uses that to fit its answers to you. All of it stays on this iPhone.")
                }

                if profile.isEmpty {
                    Section {
                        Text("Nothing yet. Try telling Sal “my name is…” or “keep it short.”")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("About you") {
                        if let name = profile.name { LabeledContent("Name", value: name) }
                        ForEach(profile.facts.keys.sorted(), id: \.self) { key in
                            Text(Self.plainFact(key))
                        }
                        if profile.answerLength != .normal {
                            LabeledContent("Answers", value: profile.answerLength == .short ? "Short" : "More detail")
                        }
                    }
                    let topics = profile.topicCounts.sorted { $0.value > $1.value }.prefix(6).map { $0.key }
                    if !topics.isEmpty {
                        Section("You’ve asked about") {
                            ForEach(topics, id: \.self) { topic in
                                Text(topic).lineLimit(2)
                            }
                        }
                    }
                    Section {
                        Button("Forget Everything", role: .destructive) { confirmsForget = true }
                    }
                }
            }
            .navigationTitle("What Sal Remembers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Erase what Sal remembers?", isPresented: $confirmsForget, titleVisibility: .visible) {
                Button("Forget Everything", role: .destructive) {
                    SalMemory.shared.forgetEverything()
                    profile = SalMemory.shared.snapshot
                }
            } message: {
                Text("Your conversation history isn’t affected.")
            }
        }
    }

    private static func plainFact(_ key: String) -> String {
        switch key {
        case "cdl": "Drives commercially (CDL)"
        case "rideshare": "Drives for rideshare or delivery"
        case "cpl": "Has a concealed pistol license"
        case "newDriver": "Newer or young driver"
        case "motorcycle": "Rides a motorcycle"
        case "outOfState": "Has an out-of-state license"
        default: key
        }
    }
}

#Preview {
    HistoryView()
        .environment(ChatHistoryStore(fileName: "preview-history.json"))
}
