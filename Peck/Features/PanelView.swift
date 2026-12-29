import SwiftUI

struct PanelView: View {
    static let width: CGFloat = 340
    /// The list grows with its tasks up to here, then scrolls.
    static let maxListHeight: CGFloat = 420
    /// Where the panel starts, before the list has been measured.
    static let size = NSSize(width: width, height: 100)

    let model: AppModel
    let state: PanelState
    var onHeightChange: (CGFloat) -> Void = { _ in }
    @State private var rowHeights: [AnyHashable: CGFloat] = [:]
    @State private var draft = ""
    /// The delete notice shows for a moment after each delete.
    @State private var showsUndo = false
    @FocusState private var focus: Field?

    enum Field: Hashable {
        case new
        case task(TodoTask.ID)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "plus").foregroundStyle(.secondary)
                TextField("What needs doing?", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focus, equals: .new)
                    .onSubmit(add)
                Button { model.showSettings() } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .pointerStyle(.link)
                    .help("Settings")
                    .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            Divider().padding(.horizontal, 18)
            list
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 12)
            if showsUndo, !model.tasks.deleted.isEmpty { undoNotice }
        }
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeightChange($0) }
        .background(ClearGlass(cornerRadius: 18, dim: 0.35, dark: scheme == .dark))
        .clipShape(.rect(cornerRadius: 18))
        // A moment after appearing: the field can't take focus before the panel is on screen.
        .task {
            try? await Task.sleep(for: .milliseconds(50))
            focus = .new
        }
        .onChange(of: state.editing) { _, editing in
            if editing == nil { focus = .new }
        }
        .onChange(of: model.tasks.deleted.count) { old, new in showsUndo = new > old }
        .task(id: model.tasks.deleted.count) {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { showsUndo = false }
        }
        .onChange(of: focus) { old, _ in
            if case .task(let id) = old, model.tasks.task(id)?.title.trimmingCharacters(in: .whitespaces).isEmpty == true {
                model.tasks.delete(id)
            }
        }
    }

    @Environment(\.colorScheme) private var scheme

    private var undoNotice: some View {
        HStack {
            Text("Task deleted").foregroundStyle(.secondary)
            Spacer()
            Button("Undo ⌘Z") { model.tasks.undoDelete() }
                .buttonStyle(.plain)
                .pointerStyle(.link)
        }
        .font(.callout)
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
    }

    private var list: some View {
        let (today, earlier) = state.finished
        let open = model.tasks.open
        return ScrollViewReader { scroll in
            rowList(open: open, today: today, earlier: earlier)
                .onChange(of: state.selected) { _, selected in
                    if let selected { scroll.scrollTo(selected) }
                }
        }
    }

    private func rowList(open: [TodoTask], today: [TodoTask], earlier: [TodoTask]) -> some View {
        List {
            if open.isEmpty {
                Text(today.isEmpty ? "Nothing to do. Type above to add a task." : "All done. Nice pecking.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .modifier(Measured(id: "empty", heights: $rowHeights))
            }
            ForEach(open) { task in
                TaskRow(model: model, state: state, task: task, focus: $focus)
                    .modifier(Measured(id: task.id, heights: $rowHeights))
            }
            .onMove { model.tasks.move(from: $0, to: $1) }

            ForEach(today) { task in
                TaskRow(model: model, state: state, task: task, focus: $focus)
                    .modifier(Measured(id: task.id, heights: $rowHeights))
            }

            if !earlier.isEmpty {
                Button {
                    state.showsEarlier.toggle()
                } label: {
                    Label("Earlier (\(earlier.count))", systemImage: state.showsEarlier ? "chevron.down" : "chevron.right")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .modifier(Measured(id: "earlier", heights: $rowHeights))
                if state.showsEarlier {
                    ForEach(earlier) { task in
                        TaskRow(model: model, state: state, task: task, focus: $focus)
                            .modifier(Measured(id: task.id, heights: $rowHeights))
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(height: listHeight(open: open, today: today, earlier: earlier))
    }

    /// A `List` has no natural height, so it's added up from its rows. Rows not yet drawn are guessed.
    private func listHeight(open: [TodoTask], today: [TodoTask], earlier: [TodoTask]) -> CGFloat {
        var ids: [AnyHashable] = (open + today).map { AnyHashable($0.id) }
        if open.isEmpty { ids.append("empty") }
        if !earlier.isEmpty {
            ids.append("earlier")
            if state.showsEarlier { ids += earlier.map { AnyHashable($0.id) } }
        }
        let rows = ids.reduce(0) { $0 + (rowHeights[$1] ?? 28) + Self.rowSpacing }
        return min(rows + Self.listPadding, Self.maxListHeight)
    }

    /// What a plain `List` adds around each row, and above and below them all.
    private static let rowSpacing: CGFloat = 8
    private static let listPadding: CGFloat = 12

    private func add() {
        model.tasks.add(draft)
        draft = ""
        focus = .new
    }
}

/// Reports a row's height, and drops the line `List` draws under it.
private struct Measured: ViewModifier {
    let id: AnyHashable
    @Binding var heights: [AnyHashable: CGFloat]

    init(id: some Hashable, heights: Binding<[AnyHashable: CGFloat]>) {
        self.id = AnyHashable(id)
        _heights = heights
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[id] = $0 }
            .listRowSeparator(.hidden)
    }
}
