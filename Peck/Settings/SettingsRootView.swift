import SwiftUI

enum SettingsTab: Int, CaseIterable, Identifiable {
    case general, tasks, reminders, about

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .tasks: "Tasks"
        case .reminders: "Reminders"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .tasks: "checklist"
        case .reminders: "bell.fill"
        case .about: "info"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .tasks: .orange
        case .reminders: .pink
        case .about: .teal
        }
    }

    var keywords: String { self == .about ? "version license" : "" }

    var sectionTitle: String { self == .about ? "Peck" : "Settings" }

    static var groups: [[SettingsTab]] { [[.general, .tasks, .reminders], [.about]] }
}

@Observable
final class SettingsNavigation {
    var selection: SettingsTab = .general
}

struct SettingsRootView: View {
    let model: AppModel
    let navigation: SettingsNavigation
    @State private var query = ""

    private var text: String { query.trimmingCharacters(in: .whitespaces) }

    private var matches: [[SettingsTab]] {
        guard !text.isEmpty else { return SettingsTab.groups }
        return SettingsTab.groups
            .map { $0.filter { $0.matches(text) } }
            .filter { !$0.isEmpty }
    }

    private func pageQuery(for tab: SettingsTab) -> String {
        tab.titleMatches(text) ? "" : text
    }

    var body: some View {
        @Bindable var navigation = navigation
        NavigationSplitView {
            List(selection: $navigation.selection) {
                ForEach(matches, id: \.first) { group in
                    Section(group.first?.sectionTitle ?? "") {
                        ForEach(group) { SidebarRow(tab: $0).tag($0) }
                    }
                }
            }
            .listStyle(.sidebar)
            .labelStyle(.titleAndIcon)
            .searchable(text: $query, placement: .sidebar, prompt: "Search")
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 200, ideal: 200, max: 200)
        } detail: {
            page(for: navigation.selection)
                .environment(\.settingsQuery, pageQuery(for: navigation.selection))
        }
        .navigationTitle(navigation.selection.title)
        .onChange(of: query) { _, _ in
            if let first = matches.first?.first, !matches.joined().contains(navigation.selection) {
                navigation.selection = first
            }
        }
    }

    @ViewBuilder
    private func page(for tab: SettingsTab) -> some View {
        switch tab {
        case .general: GeneralSettingsView(preferences: model.preferences)
        case .tasks: TasksSettingsView(preferences: model.preferences, tasks: model.tasks)
        case .reminders: RemindersSettingsView(preferences: model.preferences)
        case .about: AboutSettingsView()
        }
    }
}

private struct SidebarRow: View {
    let tab: SettingsTab

    var body: some View {
        Label {
            Text(tab.title)
        } icon: {
            Image(systemName: tab.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(tab.tint.gradient, in: .rect(cornerRadius: 5.5))
        }
    }
}
