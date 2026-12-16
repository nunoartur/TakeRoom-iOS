import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

enum EditItem: Identifiable {
    case project(Project)
    case track(Track)
    var id: UUID {
        switch self {
        case .project(let p): return p.id
        case .track(let t): return t.id
        }
    }
}

private final class PendingImport: ObservableObject {
    var file: String?
    func replace(with value: String?) {
        if let file { try? FileManager.default.removeItem(at: Storage.url(file)) }
        file = value
    }
    deinit {
        if let file { try? FileManager.default.removeItem(at: Storage.url(file)) }
    }
}

struct Editor: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var track = Track()
    @State private var project = Project()
    @State private var image: Data?
    @State private var photo: PhotosPickerItem?
    @State private var filePicker = false
    @State private var busy = false
    @State private var problem: String?
    @StateObject private var pending = PendingImport()
    private let isTrack: Bool
    private let existing: Bool

    init(_ item: EditItem, existing: Bool) {
        self.existing = existing
        switch item {
        case .project(let value):
            isTrack = false
            _project = State(initialValue: value)
        case .track(let value):
            isTrack = true
            _track = State(initialValue: value)
        }
    }

    var title: String {
        if isTrack { return existing ? "Edit track" : "Add track" }
        return existing ? "Edit project" : "New project"
    }

    private var cover: String? { isTrack ? track.cover : project.cover }

    var body: some View {
        NavigationStack {
            Form {
                if isTrack {
                    Section {
                        Button { filePicker = true } label: {
                            Label(track.file.isEmpty ? "Choose audio from Files" : "Replace audio",
                                  systemImage: "waveform.badge.plus")
                        }
                        if !track.file.isEmpty {
                            Text("\(track.file.components(separatedBy: ".").last?.uppercased() ?? "Audio") · \(timestamp(track.duration))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    HStack(spacing: 16) {
                        if let image, let preview = UIImage(data: image) {
                            Image(uiImage: preview).resizable().scaledToFill()
                                .frame(width: 68, height: 68).clipShape(RoundedRectangle(cornerRadius: 9))
                        } else {
                            Cover(file: isTrack ? library.data.cover(track) : cover, size: 68)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            PhotosPicker(selection: $photo, matching: .images) {
                                Label(image == nil && cover == nil ? "Add artwork" : "Change artwork", systemImage: "photo")
                            }.buttonStyle(.borderless)
                            if image != nil || cover != nil {
                                Button("Remove", role: .destructive) {
                                    photo = nil
                                    image = nil
                                    if isTrack { track.cover = nil } else { project.cover = nil }
                                }.font(.subheadline).buttonStyle(.borderless)
                            }
                        }
                    }
                    if isTrack {
                        TextField("Track title", text: $track.name)
                        Picker("Project", selection: $track.project) {
                            Text("No project").tag(nil as UUID?)
                            ForEach(library.data.projects) { item in
                                Text(item.name).tag(Optional(item.id))
                            }
                        }
                    } else {
                        TextField("Project name", text: $project.name)
                    }
                }
                if isTrack {
                    Section("Recording") {
                        TextField("Version name", text: $track.version)
                        HStack {
                            TextField("BPM", text: $track.bpm).keyboardType(.decimalPad)
                            Divider()
                            TextField("Key", text: $track.key).autocorrectionDisabled()
                        }
                    }
                }
                Section("Notes") {
                    TextField("Ideas or mix changes", text: isTrack ? $track.notes : $project.notes, axis: .vertical)
                        .lineLimit(3...12)
                }
                if isTrack {
                    Section("Lyrics") {
                        TextEditor(text: $track.lyrics).frame(minHeight: 160)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .disabled(busy)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() }
                    else {
                        Button("Save", action: save)
                            .disabled(isTrack ? track.file.isEmpty || track.name.isEmpty : project.name.isEmpty)
                    }
                }
            }
            .fileImporter(isPresented: $filePicker, allowedContentTypes: [.audio]) { result in
                do { importAudio(try result.get()) }
                catch { problem = error.localizedDescription }
            }
            .onChange(of: photo) { _, value in
                guard let value else { return }
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        guard let data = try await value.loadTransferable(type: Data.self) else { throw Storage.Issue.picture }
                        image = data
                    } catch { problem = error.localizedDescription }
                }
            }
            .alert("Please check your changes", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") { problem = nil }
            } message: { Text(problem ?? "") }
        }
        .interactiveDismissDisabled(busy)
    }

    private func importAudio(_ source: URL) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let (file, duration, levels) = try await Task.detached(priority: .userInitiated) {
                    try Storage.copyAudio(source)
                }.value
                pending.replace(with: file)
                track.file = file
                track.duration = duration
                track.peaks = levels
                if track.name.isEmpty { track.name = source.deletingPathExtension().lastPathComponent }
            } catch { problem = error.localizedDescription }
        }
    }

    private func save() {
        var next = library.data
        var newArt: String?
        do {
            let name = (isTrack ? track.name : project.name).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw Storage.Issue.invalid }
            if isTrack && !track.bpm.isEmpty {
                track.bpm = track.bpm.replacingOccurrences(of: ",", with: ".")
                guard let tempo = Double(track.bpm), tempo > 0, tempo.isFinite else { throw Storage.Issue.invalid }
            }
            if let image { newArt = try Storage.saveImage(image) }
            if isTrack {
                track.name = name
                if let newArt { track.cover = newArt }
                next.save(track)
            } else {
                project.name = name
                if let newArt { project.cover = newArt }
                next.save(project)
            }
            try library.commit(next)
            pending.file = nil
            dismiss()
        } catch {
            if let newArt { try? FileManager.default.removeItem(at: Storage.url(newArt)) }
            problem = error.localizedDescription
        }
    }
}