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
    /// Where each row sits in the list.
    @State private var frames: [AnyHashable: CGRect] = [:]
    @State private var listHeight: CGFloat = 0
    /// The row being dragged. Resets by itself, also when a drag is cancelled.
    @GestureState private var held: Held?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                let title = state.showsHistory ? "Back to list" : "History"
                Button { state.toggleHistory() } label: { Image(systemName: "clock.arrow.circlepath") }
                    .buttonStyle(.plain)
                    .foregroundStyle(state.showsHistory ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .pointerStyle(.link)
                    .help(title)
                    .accessibilityLabel(title)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            // With no tasks at all, the field is the whole panel.
            if !state.rows.isEmpty || state.showsHistory {
                Divider().padding(.horizontal, 18)
                Group {
                    if state.rows.isEmpty {
                        // Otherwise the button would seem to do nothing.
                        Text("No history yet").font(.callout).foregroundStyle(.secondary).padding(.vertical, 4)
                    } else {
                        list
                    }
                }
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
            }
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
        let (today, history) = state.finished
        let showsHistory = state.showsHistory
        let open = showsHistory ? [] : model.tasks.open
        let putOff = showsHistory ? [] : model.tasks.putOff
        let done = showsHistory ? history : today
        return ScrollViewReader { scroll in
            ScrollView {
                rows(open: open, putOff: putOff, done: done)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(listHeight, Self.maxListHeight))
            .onChange(of: state.selected) { _, selected in
                if let selected { scroll.scrollTo(selected) }
            }
            // Keeps a dragged row in sight in a long list.
            .onChange(of: (open + putOff).map(\.id)) {
                if let held { scroll.scrollTo(held.id) }
            }
        }
    }

    private func rows(open: [TodoTask], putOff: [TodoTask], done: [TodoTask]) -> some View {
        return VStack(alignment: .leading, spacing: 6) {
            // One `ForEach`, so a row stays the same view as it's dragged out from under Tomorrow.
            ForEach(items(open: open, putOff: putOff, done: done)) { item in
                switch item {
                case .task(let task):
                    if task.doneAt == nil {
                        dragRow(task)
                    } else {
                        TaskRow(model: model, state: state, task: task, focus: $focus)
                    }
                case .tomorrow:
                    tomorrowLine.modifier(Measured(id: item.id, frames: $frames))
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .coordinateSpace(.named(Self.space))
    }

    /// A row that lifts and follows the pointer while the others move out of its way.
    private func dragRow(_ task: TodoTask) -> some View {
        let id = AnyHashable(task.id)
        let lifted = held?.id == id
        let offset = lifted ? (held?.top ?? 0) - (frames[id]?.minY ?? 0) : 0
        return TaskRow(model: model, state: state, task: task, focus: $focus)
            .background(lifted ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
            .shadow(color: .black.opacity(lifted ? 0.25 : 0), radius: 6, y: 2)
            .offset(y: offset)
            // It goes where the pointer is, never easing behind it.
            .transaction { if lifted { $0.animation = nil } }
            .modifier(Measured(id: id, frames: $frames))
            .zIndex(lifted ? 1 : 0)
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
                    .updating($held) { value, held, _ in held = self.held(id, value, keeping: held) }
                    .onChanged { value in reorder(held(id, value, keeping: held)) },
                isEnabled: state.editing != task.id)
    }

    private func held(_ id: AnyHashable, _ value: DragGesture.Value, keeping held: Held?) -> Held {
        let grab = held?.grab ?? value.startLocation.y - (frames[id]?.minY ?? value.startLocation.y)
        return Held(id: id, grab: grab, top: value.location.y - grab)
    }

    /// Moves the held task to where it now hovers.
    private func reorder(_ held: Held) {
        // Finished tasks sit between the open ones and Tomorrow, but aren't places to drop.
        let items = items(open: model.tasks.open, putOff: model.tasks.putOff)
        guard let from = items.firstIndex(where: { $0.id == held.id }), let frame = frames[held.id] else { return }
        let middle = held.top + frame.height / 2
        let to = items.filter { $0.id != held.id && (frames[$0.id]?.midY ?? .infinity) < middle }.count
        guard to != from else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
            state.drag(from: [from], to: to > from ? to + 1 : to)
        }
    }

    private static let space = "list"

    private struct Held {
        let id: AnyHashable
        /// How far below the row's top edge it was picked up.
        let grab: CGFloat
        /// Where the row's top edge is now.
        let top: CGFloat
    }

    private enum Item: Identifiable {
        case task(TodoTask)
        case tomorrow

        var id: AnyHashable {
            switch self {
            case .task(let task): task.id
            case .tomorrow: "tomorrow"
            }
        }
    }

    /// Everything in the list, top to bottom. Without the finished tasks, it's what a drag counts.
    private func items(open: [TodoTask], putOff: [TodoTask], done: [TodoTask] = []) -> [Item] {
        var items = (open + done).map(Item.task)
        if !putOff.isEmpty { items += [.tomorrow] + putOff.map(Item.task) }
        return items
    }

    /// Where today's list ends.
    private var tomorrowLine: some View {
        HStack(spacing: 8) {
            VStack { Divider() }
            Text("Tomorrow")
                .font(.caption)
                .foregroundStyle(.secondary)
            VStack { Divider() }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }

    private func add() {
        model.tasks.add(draft)
        state.showsHistory = false
        draft = ""
        focus = .new
    }
}

/// Reports where a row sits in the list.
private struct Measured: ViewModifier {
    let id: AnyHashable
    @Binding var frames: [AnyHashable: CGRect]

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("list")) } action: { frames[id] = $0 }
    }
}
