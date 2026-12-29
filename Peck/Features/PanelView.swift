import SwiftUI

struct PanelView: View {
    static let width: CGFloat = 340
    /// The list grows with its tasks up to here, then scrolls.
    static let maxListHeight: CGFloat = 420
    /// Where the panel starts, before the list has been measured.
    static let size = NSSize(width: width, height: 100)

    let model: AppModel
    var onHeightChange: (CGFloat) -> Void = { _ in }
    @State private var rowHeights: [AnyHashable: CGFloat] = [:]
    @State private var draft = ""
    @State private var showsFinished = false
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
        .onChange(of: focus) { old, _ in
            if case .task(let id) = old, model.tasks.task(id)?.title.trimmingCharacters(in: .whitespaces).isEmpty == true {
                model.tasks.delete(id)
            }
        }
    }

    @Environment(\.colorScheme) private var scheme

    private var finished: (today: [TodoTask], earlier: [TodoTask]) {
        let all = model.tasks.finished
        guard model.preferences.freshStart else { return (all, []) }
        let start = TaskList.dayStart(for: .now, hour: model.preferences.dayStartHour)
        return (all.filter { $0.doneAt ?? .distantPast >= start }, all.filter { $0.doneAt ?? .distantPast < start })
    }

    private var list: some View {
        let (today, earlier) = finished
        let open = model.tasks.open
        return List {
            if open.isEmpty {
                Text(today.isEmpty ? "Nothing to do. Type above to add a task." : "All done. Nice pecking.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .modifier(Measured(id: "empty", heights: $rowHeights))
            }
            ForEach(open) { task in
                TaskRow(model: model, task: task, focus: $focus)
                    .modifier(Measured(id: task.id, heights: $rowHeights))
            }
            .onMove { model.tasks.move(from: $0, to: $1) }

            ForEach(today) { task in
                TaskRow(model: model, task: task, focus: $focus)
                    .modifier(Measured(id: task.id, heights: $rowHeights))
            }

            if !earlier.isEmpty {
                Button {
                    showsFinished.toggle()
                } label: {
                    Label("Earlier (\(earlier.count))", systemImage: showsFinished ? "chevron.down" : "chevron.right")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .modifier(Measured(id: "earlier", heights: $rowHeights))
                if showsFinished {
                    ForEach(earlier) { task in
                        TaskRow(model: model, task: task, focus: $focus)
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
            if showsFinished { ids += earlier.map { AnyHashable($0.id) } }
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

private struct TaskRow: View {
    let model: AppModel
    let task: TodoTask
    var focus: FocusState<PanelView.Field?>.Binding
    @State private var hovering = false
    /// A click ticks the task off, so its text is only a field while you're editing it.
    @State private var editing = false

    private var isDone: Bool { task.doneAt != nil }
    private var position: Int? { model.tasks.open.firstIndex { $0.id == task.id } }

    private func move(by step: Int) {
        guard let position else { return }
        // `onMove` counts the destination before the row is taken out.
        model.tasks.move(from: [position], to: step < 0 ? position - 1 : position + 2)
    }

    var body: some View {
        HStack(spacing: 8) {
            Button { model.tasks.toggle(task.id) } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "Mark as not done" : "Mark as done")

            if editing, !isDone {
                TextField("", text: Binding { task.title } set: { model.tasks.rename(task.id, to: $0) }, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused(focus, equals: .task(task.id))
                    .onSubmit { focus.wrappedValue = .new }
                    .task { focus.wrappedValue = .task(task.id) }
            } else {
                Text(task.title)
                    .strikethrough(isDone)
                    .foregroundStyle(isDone ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !isDone, hovering, !editing {
                Button { editing = true } label: { Image(systemName: "pencil") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Edit")
                    .accessibilityLabel("Edit")
            }
            if hovering {
                Button { model.tasks.delete(task.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Delete")
                    .accessibilityLabel("Delete")
            }
        }
        .padding(.vertical, 5)
        .contentShape(.rect)
        .pointerStyle(editing ? nil : .link)
        .onTapGesture { if !editing { model.tasks.toggle(task.id) } }
        .onHover { hovering = $0 }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == .task(task.id), new != old { editing = false }
        }
        .contextMenu {
            if !isDone {
                Button("Edit") { editing = true }
                Button("Move Up") { move(by: -1) }.disabled(position == 0)
                Button("Move Down") { move(by: 1) }.disabled(position == model.tasks.open.count - 1)
                Divider()
            }
            Button("Delete", role: .destructive) { model.tasks.delete(task.id) }
        }
    }
}
