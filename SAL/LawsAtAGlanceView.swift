import SwiftUI

/// The Laws tab: a grid of Michigan topics. Each opens plain-language summaries, and each summary
/// links to the official text it comes from, shown in a sheet.
struct LawsAtAGlanceView: View {
    let state: USState
    let onAsk: (String) -> Void
    let onSelectState: (USState) -> Void

    private enum Route: Hashable {
        case topic(String)
        case favorites
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var path: [Route] = []
    @State private var showsStatePicker = false
    private var favorites: FavoriteLaws { .shared }

    private var topics: [LawTopic] { state == .michigan ? LawTopic.michigan : [] }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    hero
                    favoritesCard
                    if topics.isEmpty {
                        comingSoonCard
                    } else {
                        topicGrid
                    }
                    Text(LawsFooter.text(for: state))
                        .font(.footnote)
                        .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(LawsBackground().ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .topic(let id):
                    if let topic = LawTopic.topic(id: id) {
                        LawTopicView(topic: topic, onAsk: onAsk)
                    }
                case .favorites:
                    FavoritesView(onOpenTopic: { path.append(.topic($0.id)) })
                }
            }
            .sheet(isPresented: $showsStatePicker) {
                StateSelectionView(
                    suggestedState: state,
                    message: "Choose which state’s laws you want Sal to cover."
                ) { newState in
                    showsStatePicker = false
                    if newState != state { onSelectState(newState) }
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            SalShieldLogo()
                .frame(width: 44, height: 50)
            VStack(alignment: .leading, spacing: 0) {
                Text("Sal")
                    .font(.system(.title, weight: .heavy))
                    .foregroundStyle(LawsStyle.primaryText(colorScheme))
                Text("Statute & Limitations")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(LawsStyle.secondaryText(colorScheme))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Sal, Statute & Limitations")
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            Button {
                showsStatePicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(LawsStyle.blue)
                    Text(state.name)
                        .fontWeight(.semibold)
                        .foregroundStyle(LawsStyle.primaryText(colorScheme))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(LawsStyle.cardFill(colorScheme)))
                .shadow(color: LawsStyle.cardShadow(colorScheme), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("State: \(state.name)")
            .accessibilityHint("Changes which state’s laws Sal covers.")
        }
        .padding(.top, 8)
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 10) {
            GlowingIcon(systemImage: "scalemass.fill", size: 104)
                .padding(.vertical, 6)
            Text("Traffic Laws")
                .font(.system(.largeTitle, weight: .heavy))
                .foregroundStyle(LawsStyle.primaryText(colorScheme))
                .accessibilityAddTraits(.isHeader)
            Text("Simple explanations and key legal info.")
                .font(.body)
                .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }

    // MARK: - Favorites

    private var favoritesCard: some View {
        Button {
            path.append(.favorites)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: favorites.isEmpty ? "star" : "star.fill")
                    .font(.title)
                    .foregroundStyle(LawsStyle.blue)
                    .frame(width: 40)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Favorites")
                        .font(.headline)
                        .foregroundStyle(LawsStyle.primaryText(colorScheme))
                    Text(favoritesSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lawsCard(colorScheme)
        }
        .buttonStyle(PressableStyle())
    }

    private var favoritesSubtitle: String {
        switch favorites.count {
        case 0: return "Your saved laws and topics."
        case 1: return "1 saved law or topic."
        default: return "\(favorites.count) saved laws and topics."
        }
    }

    // MARK: - Topics

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : (dynamicTypeSize >= .xxLarge ? 2 : 3)
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    private var topicGrid: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text("Common Laws")
            } icon: {
                Image(systemName: "book")
                    .foregroundStyle(LawsStyle.primaryText(colorScheme))
            }
            .font(.title2.weight(.bold))
            .foregroundStyle(LawsStyle.primaryText(colorScheme))
            .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(topics) { topic in
                    Button {
                        path.append(.topic(topic.id))
                    } label: {
                        TopicTile(topic: topic)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint(topic.blurb)
                }
            }
        }
    }

    private var comingSoonCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(state.name) summaries are coming")
                .font(.headline)
                .foregroundStyle(LawsStyle.primaryText(colorScheme))
            Text("Plain-language summaries are only written for Michigan so far. You can still ask Sal about \(state.name).")
                .font(.subheadline)
                .foregroundStyle(LawsStyle.secondaryText(colorScheme))
            Button("Ask Sal about \(state.name) traffic laws") {
                onAsk("What are the most important traffic laws to know in \(state.name)?")
            }
            .buttonStyle(.borderedProminent)
            .tint(LawsStyle.blue)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lawsCard(colorScheme)
    }
}

// MARK: - Topic page

/// The summaries for one topic. Each card's "Read the law" opens the official text in a sheet.
struct LawTopicView: View {
    let topic: LawTopic
    let onAsk: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var openLaw: OpenLaw?
    private var favorites: FavoriteLaws { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 10) {
                    GlowingIcon(systemImage: topic.systemImage, size: 76)
                    Text(topic.title)
                        .font(.system(.title, weight: .heavy))
                        .foregroundStyle(LawsStyle.primaryText(colorScheme))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(topic.blurb)
                        .font(.body)
                        .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 6)

                ForEach(topic.points) { point in
                    pointCard(point)
                }

                Button {
                    onAsk(topic.question)
                } label: {
                    Label("Ask Sal about this", systemImage: "bubble.left.and.text.bubble.right.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(LawsStyle.blue)
                .padding(.top, 6)
                .accessibilityHint("Opens Chat and asks Sal about this topic.")

                Text("Sal gives general information, not legal advice. Tap “Read the law” to see the official text each summary comes from.")
                    .font(.footnote)
                    .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(LawsBackground().ignoresSafeArea())
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let saved = favorites.contains(topic: topic.id)
                Button {
                    favorites.toggle(topic: topic.id)
                } label: {
                    Image(systemName: saved ? "star.fill" : "star")
                        .foregroundStyle(LawsStyle.blue)
                }
                .accessibilityLabel(saved ? "Remove \(topic.title) from Favorites" : "Add \(topic.title) to Favorites")
            }
        }
        .sheet(item: $openLaw) { law in
            LawTextSheet(document: law.document, focus: law.focus)
        }
    }

    private func pointCard(_ point: LawPoint) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(point.heading)
                .font(.headline)
                .foregroundStyle(LawsStyle.primaryText(colorScheme))
                .accessibilityAddTraits(.isHeader)
            Text(point.summary)
                .font(.body)
                .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                .fixedSize(horizontal: false, vertical: true)

            if let document = point.document {
                Divider()
                Button {
                    openLaw = OpenLaw(document: document, focus: point.focus)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Read the law")
                                .font(.subheadline.weight(.semibold))
                            Text(point.focus ?? document.citation)
                                .font(.caption)
                                .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(LawsStyle.blue)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Read the law, \(point.focus ?? document.citation)")
                .accessibilityHint("Shows the official text.")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lawsCard(colorScheme)
    }
}

// MARK: - Law text sheet

struct OpenLaw: Identifiable {
    let document: LawLibrary.Document
    let focus: String?
    var id: String { "\(document.id)|\(focus ?? "")" }
}

/// The official text of one law, shown over the page it was opened from.
struct LawTextSheet: View {
    let document: LawLibrary.Document
    let focus: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    private var favorites: FavoriteLaws { .shared }

    private var firstFocusIndex: Int? {
        guard let focus else { return nil }
        return document.passages.firstIndex { $0.label == focus }
    }

    private var sourceLine: String {
        var parts: [String] = []
        let act = document.kind == "guidance" || document.act.isEmpty ? document.source : document.act
        if !act.isEmpty { parts.append(act) }
        if let amended = document.lastAmended, !amended.isEmpty { parts.append(amended) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(document.citation)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(LawsStyle.blue)
                            Text(document.displayTitle)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(LawsStyle.primaryText(colorScheme))
                                .accessibilityAddTraits(.isHeader)
                            if !sourceLine.isEmpty {
                                Text(sourceLine)
                                    .font(.footnote)
                                    .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                            }
                        }

                        ForEach(Array(document.passages.enumerated()), id: \.offset) { index, passage in
                            let highlighted = passage.label == focus
                            VStack(alignment: .leading, spacing: 6) {
                                if document.passages.count > 1 || passage.label != document.citation {
                                    Text(passage.label)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(highlighted ? LawsStyle.blue : LawsStyle.secondaryText(colorScheme))
                                }
                                Text(passage.text)
                                    .font(.body)
                                    .foregroundStyle(LawsStyle.primaryText(colorScheme))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(highlighted ? LawsStyle.blue.opacity(colorScheme == .dark ? 0.22 : 0.09) : LawsStyle.cardFill(colorScheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(highlighted ? LawsStyle.blue.opacity(0.45) : .clear, lineWidth: 1)
                            )
                            .id(index)
                        }

                        Link(destination: document.url) {
                            Label("Open on \(document.url.host() ?? "the official site")", systemImage: "safari")
                                .font(.subheadline.weight(.semibold))
                        }
                        .tint(LawsStyle.blue)

                        Text("Official text bundled with Sal, last updated \(LawsFooter.libraryDate ?? LawLibrary.shared.generatedAt). This is general information, not legal advice.")
                            .font(.footnote)
                            .foregroundStyle(LawsStyle.secondaryText(colorScheme))
                    }
                    .textSelection(.enabled)
                    .padding(16)
                }
                .background(LawsBackground().ignoresSafeArea())
                .onAppear {
                    guard let index = firstFocusIndex, index > 0 else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        withAnimation { proxy.scrollTo(index, anchor: .top) }
                    }
                }
            }
            .navigationTitle(document.citation)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    let saved = favorites.contains(law: document.id)
                    Button {
                        favorites.toggle(law: document.id)
                    } label: {
                        Image(systemName: saved ? "star.fill" : "star")
                    }
                    .accessibilityLabel(saved ? "Remove from Favorites" : "Add to Favorites")
                }
            }
            .tint(LawsStyle.blue)
        }
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Favorites page

struct FavoritesView: View {
    let onOpenTopic: (LawTopic) -> Void

    @State private var openLaw: OpenLaw?
    private var favorites: FavoriteLaws { .shared }

    var body: some View {
        Group {
            if favorites.isEmpty {
                ContentUnavailableView(
                    "No favorites yet",
                    systemImage: "star",
                    description: Text("Tap the star on a topic or a law to save it here.")
                )
            } else {
                List {
                    if !favorites.topics.isEmpty {
                        Section("Topics") {
                            ForEach(favorites.topics) { topic in
                                Button {
                                    onOpenTopic(topic)
                                } label: {
                                    Label {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(topic.title).foregroundStyle(.primary)
                                            Text(topic.blurb).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                    } icon: {
                                        Image(systemName: topic.systemImage).foregroundStyle(LawsStyle.blue)
                                    }
                                }
                            }
                            .onDelete { offsets in
                                let topics = favorites.topics
                                offsets.forEach { favorites.toggle(topic: topics[$0].id) }
                            }
                        }
                    }
                    if !favorites.laws.isEmpty {
                        Section("Laws") {
                            ForEach(favorites.laws, id: \.id) { document in
                                Button {
                                    openLaw = OpenLaw(document: document, focus: nil)
                                } label: {
                                    Label {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(document.citation).foregroundStyle(.primary)
                                            Text(document.displayTitle).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                    } icon: {
                                        Image(systemName: "doc.text").foregroundStyle(LawsStyle.blue)
                                    }
                                }
                            }
                            .onDelete { offsets in
                                let laws = favorites.laws
                                offsets.forEach { favorites.toggle(law: laws[$0].id) }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Favorites")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $openLaw) { law in
            LawTextSheet(document: law.document, focus: law.focus)
        }
    }
}

// MARK: - Pieces

private struct TopicTile: View {
    let topic: LawTopic
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: topic.systemImage)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(LawsStyle.blue)
                .frame(height: 34)
                .accessibilityHidden(true)
            Text(topic.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LawsStyle.primaryText(colorScheme))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 112)
        .lawsCard(colorScheme)
    }
}

/// Sal's shield-and-scales mark, as on the welcome screen.
struct SalShieldLogo: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Image(systemName: "shield")
                    .resizable()
                    .scaledToFit()
                Image(systemName: "scalemass")
                    .resizable()
                    .scaledToFit()
                    .frame(width: geometry.size.width * 0.5)
                    .offset(y: -geometry.size.height * 0.04)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .foregroundStyle(LawsStyle.primaryText(colorScheme))
        .accessibilityHidden(true)
    }
}

/// A blue orb with a soft glow, like Sal's orb in Chat.
private struct GlowingIcon: View {
    let systemImage: String
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(LawsStyle.blue.opacity(0.18))
                .frame(width: size * 1.45, height: size * 1.45)
                .blur(radius: size * 0.18)
            Circle()
                .fill(LinearGradient(
                    colors: [Color(red: 0.25, green: 0.72, blue: 1), Color(red: 0, green: 0.37, blue: 1), Color(red: 0, green: 0.20, blue: 0.85)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: size * 0.035))
                .shadow(color: LawsStyle.blue.opacity(0.55), radius: size * 0.22)
            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size * 1.3, height: size * 1.3)
        .accessibilityHidden(true)
    }
}

private struct LawsBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ZStack(alignment: .top) {
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.01, green: 0.08, blue: 0.19), Color(red: 0, green: 0.04, blue: 0.11)]
                    : [Color(red: 0.93, green: 0.96, blue: 1), Color(red: 0.97, green: 0.98, blue: 1)],
                startPoint: .top, endPoint: .bottom)
            // Soft waves behind the hero, as in the design.
            GeometryReader { geometry in
                let width = geometry.size.width
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 250))
                    path.addCurve(to: CGPoint(x: width, y: 210),
                                  control1: CGPoint(x: width * 0.35, y: 150),
                                  control2: CGPoint(x: width * 0.65, y: 320))
                    path.addLine(to: CGPoint(x: width, y: 420))
                    path.addLine(to: CGPoint(x: 0, y: 420))
                    path.closeSubpath()
                }
                .fill(LinearGradient(
                    colors: [LawsStyle.blue.opacity(dark ? 0.16 : 0.08), .clear],
                    startPoint: .top, endPoint: .bottom))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

enum LawsStyle {
    static let blue = Color(red: 0, green: 0.31, blue: 1)

    static func primaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : Color(red: 0.015, green: 0.065, blue: 0.24)
    }

    static func secondaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.80, green: 0.86, blue: 0.96) : Color(red: 0.24, green: 0.31, blue: 0.45)
    }

    static func cardFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.07, green: 0.13, blue: 0.25) : .white
    }

    static func cardShadow(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .black.opacity(0.35) : Color(red: 0.2, green: 0.35, blue: 0.7).opacity(0.12)
    }
}

private extension View {
    func lawsCard(_ scheme: ColorScheme) -> some View {
        background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LawsStyle.cardFill(scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.08) : LawsStyle.blue.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: LawsStyle.cardShadow(scheme), radius: 12, y: 5)
    }
}

enum LawsFooter {
    static var libraryDate: String? {
        let parts = LawLibrary.shared.generatedAt.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return nil }
        return date.formatted(date: .long, time: .omitted)
    }

    static func text(for state: USState) -> String {
        var text = "Sal gives general information, not legal advice."
        if let date = libraryDate {
            let sources = state == .michigan
                ? "the Michigan Legislature, Michigan State Police, and the U.S. Constitution"
                : "the U.S. Constitution"
            text += " Summaries are based on official text from \(sources), last updated \(date)."
        }
        return text
    }
}

#Preview {
    LawsAtAGlanceView(state: .michigan, onAsk: { _ in }, onSelectState: { _ in })
}
