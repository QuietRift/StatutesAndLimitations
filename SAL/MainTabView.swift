import SwiftUI

/// The app's home after onboarding: Chat and Laws. History opens from a button at the top of each.
struct MainTabView: View {
    @Binding var stateCode: String

    private enum AppTab: Hashable { case chat, laws }

    @State private var selectedTab = AppTab.chat
    @State private var history = ChatHistoryStore.shared
    @State private var pendingQuestion: String?

    private var state: USState { USState(rawValue: stateCode) ?? .michigan }

    var body: some View {
        TabView(selection: $selectedTab) {
            ChatView(state: state, history: history, pendingQuestion: $pendingQuestion)
            // Rebuild the chat when the state changes so Sal's instructions match it.
            .id(state)
            .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right.fill") }
            .tag(AppTab.chat)

            LawsAtAGlanceView(state: state, onAsk: { question in
                pendingQuestion = question
                selectedTab = .chat
            })
            .tabItem { Label("Laws", systemImage: "book.fill") }
            .tag(AppTab.laws)
        }
        .environment(history)
    }
}

#Preview {
    MainTabView(stateCode: .constant("MI"))
}
