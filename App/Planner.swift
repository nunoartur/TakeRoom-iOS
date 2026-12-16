import SwiftUI

struct Planner: View {
    @EnvironmentObject private var library: Library
    var project: UUID?
    @State private var draft: WorkItem?
    @State private var remove: WorkItem?
    @State private var filter: WorkKind?
    @State private var status = 0

    private var items: [WorkItem] {
        library.data.studio.tasks.filter { item in
            (project == nil || item.project == project) && (filter == nil || item.kind == filter)
        }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var done: Int { items.filter(\.done).count }
    private var visible: [WorkItem] { items.filter { status == 2 || $0.done == (status == 1) } }
    private var tint: Color { library.data.palette(project).ink }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(items.count - done) open").font(.title2.bold()).contentTransition(.numericText())
                            Text("\(done) of \(items.count) complete").foregroundStyle(.secondary).font(.subheadline)
                        }
                        Spacer()
                        Menu {
                            Button("All categories") { filter = nil }
                            ForEach(WorkKind.allCases, id: \.self) { kind in
                                Button(kind.rawValue, systemImage: kind.symbol) { filter = kind }
                            }
                        } label: {
                            Label(filter?.rawValue ?? "All types", systemImage: "line.3.horizontal.decrease.circle")
                                .font(.subheadline.bold()).lineLimit(1)
                        }
                    }
                    ProgressView(value: Double(done), total: Double(max(1,items.count)))
                    Picker("Status", selection: $status) {
                        Text("Open").tag(0)
                        Text("Done").tag(1)
                        Text("All").tag(2)
                    }.pickerStyle(.segmented)
                }.padding(.vertical, 8)
            }
            if visible.isEmpty {
                Section {
                    VStack(spacing: 16) {
                        Image(systemName: "checklist").font(.largeTitle).foregroundStyle(tint)
                        Text(status == 1 ? "No completed tasks" : items.isEmpty ? "Plan your next session" : "All caught up")
                            .font(.headline)
                        Button("New task", systemImage: "plus", action: add)
                            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).foregroundStyle(.black)
                    }.frame(maxWidth: .infinity).padding(.vertical, 34)
                }.listRowBackground(Color.clear)
            } else {
                Section("By due date") {
                    ForEach(visible) { item in
                        taskRow(item)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Delete", systemImage: "trash", role: .destructive) { remove = item }
                            }
                    }
                }
            }
        }
        .navigationTitle("Tasks")
        .tint(tint)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("New task", systemImage: "plus.circle.fill", action: add).font(.title2) }
        }
        .sheet(item: $draft) { item in TaskEditor(item: item).tint(tint) }
        .confirmationDialog("Delete task and checklist?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                            titleVisibility: .visible, presenting: remove) { item in
            Button("Delete", role: .destructive) { library.change { $0.studio.tasks.removeAll { $0.id == item.id } } }
        }
    }

    private func add() {
        status = 0
        draft = WorkItem(kind: filter ?? .other, project: project, due: filter == .drop ? Date() : nil)
    }

    private func taskRow(_ item: WorkItem) -> some View {
        let song = library.data.tracks.first { $0.id == item.track }?.name
        let album = library.data.projects.first { $0.id == item.project }?.name
        return HStack(alignment: .top, spacing: 12) {
            Button {
                var copy = item
                copy.setComplete(!item.done)
                withAnimation(.smooth) { library.change { $0.studio.save(copy) } }
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(item.done ? tint : Color.secondary).frame(width: 32, height: 40)
            }.accessibilityLabel(item.done ? "Reopen \(item.title)" : "Complete \(item.title)")
            Button { draft = item } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Label(item.kind.rawValue, systemImage: item.kind.symbol).font(.caption.bold()).foregroundStyle(tint)
                    Text(item.title).font(.headline).strikethrough(item.done)
                    if let origin = song ?? album { Text(origin).font(.subheadline).foregroundStyle(.secondary) }
                    if let due = item.due {
                        Text(due.formatted(date: .abbreviated, time: .shortened))
                            .font(.footnote).foregroundStyle(due < Date() && !item.done ? Color.red : Color.secondary)
                    }
                    if !item.steps.isEmpty {
                        HStack {
                            ProgressView(value: Double(item.completed), total: Double(item.steps.count))
                            Text("\(item.completed)/\(item.steps.count)").font(.caption.monospacedDigit())
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
        }.buttonStyle(.plain).padding(.vertical, 6)
    }
}

struct TaskEditor: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State var item: WorkItem
    @State private var pending = ""
    @State private var problem: String?
    private var existing: Bool { library.data.studio.tasks.contains { $0.id == item.id } }
    private var choices: [Track] { library.data.tracks.filter { item.project == nil || $0.project == item.project } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Task name", text: $item.title)
                    Picker("Category", selection: $item.kind) {
                        ForEach(WorkKind.allCases, id: \.self) { type in
                            Label(type.rawValue, systemImage: type.symbol).tag(type)
                        }
                    }.onChange(of: item.kind) { _, kind in
                        if kind == .drop && item.due == nil { item.due = Date() }
                    }
                    Picker("Project", selection: $item.project) {
                        Text("No project").tag(nil as UUID?)
                        ForEach(library.data.projects) { p in Text(p.name).tag(Optional(p.id)) }
                    }.onChange(of: item.project) { _, id in
                        if let song = library.data.tracks.first(where: { $0.id == item.track }), song.project != id {
                            item.track = nil
                        }
                    }
                    Picker("Track", selection: $item.track) {
                        Text("No track").tag(nil as UUID?)
                        ForEach(choices) { t in
                            Text([t.name,t.version].filter { !$0.isEmpty }.joined(separator: " · ")).tag(Optional(t.id))
                        }
                    }.onChange(of: item.track) { _, id in
                        if let song = library.data.tracks.first(where: { $0.id == id }) { item.project = song.project }
                    }
                    Toggle(item.kind == .drop ? "Drop date" : "Due date", isOn: Binding(get: { item.due != nil }, set: {
                        item.due = $0 ? Date() : nil
                    })).disabled(item.kind == .drop)
                    if let date = item.due {
                        DatePicker("When", selection: Binding(get: { item.due ?? date }, set: { item.due = $0 }))
                    }
                }
                Section("Checklist") {
                    if !item.kind.suggestions.isEmpty {
                        Button("Add \(item.kind.rawValue.lowercased()) checklist", systemImage: "list.bullet.clipboard") {
                            for label in item.kind.suggestions where !item.steps.contains(where: { $0.name == label }) {
                                item.steps.append(StepItem(name: label))
                            }
                            item.syncSteps()
                        }
                    }
                    ForEach($item.steps) { $step in
                        HStack {
                            Button {
                                step.done.toggle()
                                item.syncSteps()
                            } label: {
                                Image(systemName: step.done ? "checkmark.circle.fill" : "circle").font(.title3)
                            }.buttonStyle(.borderless).accessibilityLabel("Toggle step")
                            TextField("Checklist item", text: $step.name).strikethrough(step.done)
                            Button("Remove", systemImage: "minus.circle") {
                                let id = step.id
                                item.steps.removeAll { $0.id == id }
                                item.syncSteps()
                            }.labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        TextField("Add a step", text: $pending).onSubmit(appendStep)
                        Button("Add", systemImage: "plus.circle.fill", action: appendStep)
                            .buttonStyle(.borderless).labelStyle(.iconOnly).disabled(pending.isEmpty)
                    }
                    Toggle("Completed", isOn: Binding(get: { item.done }, set: { item.setComplete($0) }))
                }
                Section("Details") { TextField("Notes", text: $item.notes, axis: .vertical).lineLimit(3...10) }
            }
            .navigationTitle(existing ? "Edit task" : "New task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Couldn’t save", isPresented: Binding(get: { problem != nil }, set: { _ in problem = nil })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
        }
    }

    private func appendStep() {
        let step = pending.trimmingCharacters(in: .whitespacesAndNewlines)
        if !step.isEmpty { item.steps.append(StepItem(name: step)); item.syncSteps() }
        pending = ""
    }

    private func save() {
        appendStep()
        item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.steps.removeAll { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        item.syncSteps()
        var next = library.data
        next.studio.save(item)
        do { try library.commit(next); dismiss() } catch { problem = error.localizedDescription }
    }
}