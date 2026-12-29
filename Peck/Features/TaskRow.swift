import SwiftUI

struct TaskRow: View {
    let model: AppModel
    let state: PanelState
    let task: TodoTask
    var focus: FocusState<PanelView.Field?>.Binding
    @State private var hovering = false

    /// Days a task waits before its age shows.
    private static let staleDays = 3

    private var isDone: Bool { task.doneAt != nil }
    private var isPutOff: Bool { task.putOffAt != nil }
    /// Its text is only a field while you're editing it, so links work and the row can be dragged.
    private var editing: Bool { state.editing == task.id }

    var body: some View {
        HStack(spacing: 8) {
            Button { model.tasks.toggle(task.id) } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    // Easier to hit, without taking more room.
                    .padding(5)
                    .contentShape(.rect)
                    .padding(-5)
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)
            .accessibilityLabel(isDone ? "Mark as not done" : "Mark as done")

            if editing, !isDone {
                TextField("", text: Binding { task.title } set: { model.tasks.rename(task.id, to: $0) }, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused(focus, equals: .task(task.id))
                    .onSubmit { focus.wrappedValue = .new }
                    .task {
                        focus.wrappedValue = .task(task.id)
                        // Focusing selects everything, and a stray key would then replace it all.
                        try? await Task.sleep(for: .milliseconds(50))
                        (NSApp.keyWindow?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil)
                    }
            } else {
                Text(linkedTitle)
                    .strikethrough(isDone)
                    .foregroundStyle(isDone || isPutOff ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            marks

            if !isDone, hovering, !editing {
                let title = isPutOff ? "Bring Back" : "Tomorrow"
                Button { state.setPutOff(task.id, !isPutOff) } label: { Image(systemName: isPutOff ? "arrow.up" : "sunrise") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .pointerStyle(.link)
                    .help(title)
                    .accessibilityLabel(title)
            }
            if hovering {
                Button { model.tasks.delete(task.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .pointerStyle(.link)
                    .help("Delete")
                    .accessibilityLabel("Delete")
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(state.selected == task.id ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .onTapGesture { if !isDone, !editing { state.editing = task.id } }
        .onHover { hovering = $0 }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == .task(task.id), new != old, editing { state.editing = nil }
        }
        .contextMenu { menu }
    }

    @ViewBuilder private var marks: some View {
        let age = task.age(at: .now, dayStartHour: model.preferences.dayStartHour)
        if !isDone, age >= Self.staleDays {
            Text("\(age)d")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.orange)
                .help("Waiting \(age) days")
                .accessibilityLabel("Waiting \(age) days")
        }
        if task.repeats != nil {
            Image(systemName: "repeat")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Repeats")
        }
    }

    private var linkedTitle: AttributedString {
        var text = AttributedString(task.title)
        for link in task.links {
            guard let range = Range(link.range, in: text) else { continue }
            text[range].link = link.url
            text[range].underlineStyle = .single
        }
        return text
    }

    @ViewBuilder private var menu: some View {
        if !isDone {
            let open = model.tasks.open
            Button(isPutOff ? "Bring Back" : "Tomorrow") { state.setPutOff(task.id, !isPutOff) }
            Button("Edit") { state.editing = task.id }
            if !isPutOff {
                Button("Move Up") { state.move(task.id, by: -1) }.disabled(open.first?.id == task.id)
                Button("Move Down") { state.move(task.id, by: 1) }.disabled(open.last?.id == task.id)
            }
        }
        Picker("Repeat", selection: Binding { task.repeats } set: { model.tasks.setRepeat(task.id, to: $0) }) {
            Text("Never").tag(Repeat?.none)
            Text("Every Day").tag(Repeat?.some(.daily))
            Text("Weekdays").tag(Repeat?.some(.weekdays))
            Divider()
            ForEach(Array(Calendar.current.weekdaySymbols.enumerated()), id: \.offset) { index, name in
                Text("Every \(name)").tag(Repeat?.some(.weekly(index + 1)))
            }
        }
        .pickerStyle(.menu)
        Divider()
        Button("Delete", role: .destructive) { model.tasks.delete(task.id) }
    }
}
