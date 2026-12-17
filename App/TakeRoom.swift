import SwiftUI

@main
struct TakeRoomApp: App {
    @StateObject private var library = Library()
    var body: some Scene {
        WindowGroup {
            Group {
                #if SCREEN_CHECK
                TestScreen().onAppear {
                    if ProcessInfo.processInfo.environment["TAKEROOM_SCREEN"] != "library" {
                        library.change { TestScreen.seed(&$0) }
                        if ["board", "photo", "project", "player", "mini"].contains(ProcessInfo.processInfo.environment["TAKEROOM_SCREEN"] ?? "") {
                            library.player.previewTrack(library.data.tracks.first)
                        }
                    }
                }
                #else
                Opening()
                #endif
            }
                .environmentObject(library)
                .environmentObject(library.player)
                .tint(library.data.palette().ink)
                .preferredColorScheme(.dark)
        }
    }
}

struct Cover: View {
    let file: String?
    let size: CGFloat
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.23), Color(white: 0.11)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let picture = Storage.image(file) {
                Image(uiImage: picture).resizable().scaledToFill()
            } else {
                Image(systemName: "waveform").font(.system(size: size * 0.32, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: min(18, size * 0.16), style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: min(18, size * 0.16)).stroke(.white.opacity(0.06)))
    }
}

struct Home: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @State private var section = 0
    @State private var expanded = false

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content().navigationDestination(for: UUID.self) { id in
                CollectionView(section: 0, projectID: id)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let song = player.current {
                MiniPlayer(song: song) { expanded = true }.tint(library.data.palette(song.id).ink)
            }
        }
    }

    var body: some View {
        TabView(selection: $section) {
            page { CollectionView(section: 0) }.tabItem { Label("Library", systemImage: "square.stack.fill") }.tag(0)
            page { CollectionView(section: 1) }.tabItem { Label("Tracks", systemImage: "waveform") }.tag(1)
            page { BoardList() }.tabItem { Label("Boards", systemImage: "square.grid.2x2.fill") }.tag(2)
            page { Planner() }.tabItem { Label("Tasks", systemImage: "checklist") }.tag(3)
            page { CollectionView(section: 2) }.tabItem { Label("Favorites", systemImage: "heart.fill") }.tag(4)
        }
        .sheet(isPresented: $expanded) { NowPlaying().presentationDragIndicator(.visible) }
        .alert("TakeRoom", isPresented: Binding(get: { library.error != nil || player.error != nil }, set: { if !$0 { library.error = nil; player.error = nil } })) {
            Button("OK") { library.error = nil; player.error = nil }
        } message: { Text(library.error ?? player.error ?? "") }
    }
}

struct CollectionView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss
    var section: Int
    var projectID: UUID?
    @State private var query = ""
    @State private var editor: EditItem?
    @State private var remove: EditItem?
    @State private var appearance = false
    @State private var artwork = false
    @State private var showingBoard = false
    @State private var showingTasks = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var palette: Palette { library.data.palette(projectID) }
    private var project: Project? { library.data.projects.first { $0.id == projectID } }
    private var projects: [Project] {
        library.data.projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }
    private var tracks: [Track] {
        library.data.tracks.filter { track in
            if let projectID, track.project != projectID { return false }
            if section == 2 && !track.favorite { return false }
            if query.isEmpty { return true }
            let fields = [track.name, track.subtitle, track.notes, track.lyrics]
            return fields.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    private var isLibrary: Bool { section == 0 && projectID == nil }
    private var title: String { project?.name ?? ["Library","Tracks","Favorites"][section] }

    var body: some View {
        List {
            if let project {
                Section {
                    VStack(spacing: 12) {
                        Button { artwork = true } label: {
                            Cover(file: project.cover, size: 174)
                                .shadow(color: palette.ink.opacity(0.18), radius: 25, y: 12)
                        }.buttonStyle(.plain).accessibilityLabel("View cover and palette")
                        HStack(spacing: 8) {
                            Button { showingBoard = true } label: {
                                HStack(spacing: 6) { Image(systemName: "square.grid.2x2"); Text("Board") }
                            }
                            Button { showingTasks = true } label: {
                                HStack(spacing: 6) { Image(systemName: "checklist"); Text("Tasks") }
                            }
                            Button { appearance = true } label: { Image(systemName: "paintpalette") }
                                .accessibilityLabel("Project palette")
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(palette.ink)
                        .glassButtons().buttonBorderShape(.capsule).controlSize(.large)
                        if !project.notes.isEmpty { Text(project.notes).foregroundStyle(.secondary).textSelection(.enabled) }
                        if let first = tracks.first {
                            Button { player.play(first, in: tracks, catalog: library.data) } label: {
                                Label("Play project", systemImage: "play.fill").fontWeight(.semibold)
                            }.glassButtons(prominent: true).buttonBorderShape(.capsule).foregroundStyle(.black)
                        }
                    }.frame(maxWidth: .infinity).padding(.bottom)
                }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if isLibrary && !projects.isEmpty {
                Section("Projects") {
                    ForEach(projects) { item in
                        NavigationLink(value: item.id) {
                            HStack(spacing: 14) {
                                Cover(file: item.cover, size: 66)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(item.name).font(.headline).lineLimit(1)
                                    let count = library.data.tracks.filter { $0.project == item.id }.count
                                    Text(count == 1 ? "1 track" : "\(count) tracks").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 4)
                        }
                        .contextMenu { projectOptions(item) }
                    }
                }
            }
            if !tracks.isEmpty {
                Section(isLibrary ? "Recent tracks" : "Tracks") {
                    ForEach(tracks) { song in
                        SongRow(track: song, list: tracks, edit: { editor = .track(song) }, remove: { remove = .track(song) })
                    }
                }
            } else if !isLibrary || projects.isEmpty {
                Section {
                    if !query.isEmpty {
                        ContentUnavailableView.search(text: query)
                    } else if section == 2 {
                        ContentUnavailableView("No favorites yet", systemImage: "heart", description: Text("Tap the heart on a track to keep it here."))
                    } else {
                        VStack(spacing: 16) {
                            if project == nil {
                                Image(systemName: "waveform").font(.system(size: 62, weight: .semibold)).foregroundStyle(palette.ink)
                                    .padding(.bottom, 8)
                            }
                            Text(isLibrary ? "Your library is empty" : "No tracks yet").font(.title2.bold())
                            Text("Import a recording from Files to listen offline.")
                                .foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Button { addTrack() } label: {
                                Label("Import track", systemImage: "plus").frame(maxWidth: .infinity)
                            }.glassButtons(prominent: true).foregroundStyle(.black).fontWeight(.semibold)
                            if isLibrary {
                                Button { editor = .project(Project()) } label: {
                                    Label("New project", systemImage: "folder.badge.plus").frame(maxWidth: .infinity)
                                }.glassButtons().tint(.white)
                            }
                        }.buttonBorderShape(.capsule).controlSize(.large).padding(.horizontal, 12)
                            .padding(.top, project == nil ? 52 : 8).frame(maxWidth: .infinity)
                    }
                }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            } else {
                Button("Import track", systemImage: "plus", action: addTrack)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .listRowBackground(Color.clear)
        .background(palette.backdrop.opacity(projectID == nil ? 0.21 : 0.78).ignoresSafeArea())
        .tint(palette.ink)
        .animation(reduce ? nil : .easeInOut(duration: 0.42), value: palette)
        .navigationTitle(title)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Tracks, versions, lyrics")
        .toolbar {
            if isLibrary {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Appearance", systemImage: "paintpalette") { appearance = true }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Import track", systemImage: "waveform.badge.plus", action: addTrack)
                    if let project { projectOptions(project) }
                    else { Button("New project", systemImage: "folder.badge.plus") { editor = .project(Project()) } }
                } label: {
                    Image(systemName: project == nil ? "plus.circle.fill" : "ellipsis.circle")
                        .font(.title2).accessibilityLabel("Library actions")
                }
            }
        }
        .sheet(isPresented: $appearance) { ThemeSheet(scope: projectID) }
        .navigationDestination(isPresented: $showingTasks) { Planner(project: projectID) }
        .fullScreenCover(isPresented: $showingBoard) { BoardRoom(project: projectID) }
        .sheet(isPresented: $artwork) {
            if let project { ArtView(id: project.id, title: project.name) }
        }
        .sheet(item: $editor) { item in
            Editor(item, existing: library.data.projects.contains { $0.id == item.id } || library.data.tracks.contains { $0.id == item.id })
        }
        .confirmationDialog("Delete this item?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                            titleVisibility: .visible, presenting: remove) { item in
            Button("Delete", role: .destructive) {
                switch item {
                case .project(let p):
                    library.change { $0.removeProject(p.id) }
                    if projectID == p.id && library.error == nil { dismiss() }
                case .track(let t):
                    library.change { $0.removeTrack(t.id) }
                }
            }
        } message: { item in
            switch item {
            case .project(let p): Text("Delete “\(p.name)” and keep its tracks, tasks and pins? Pins move to Loose ideas.")
            case .track(let t): Text("Delete “\(t.name)” and its audio, voice notes, pins, notes and lyrics?")
            }
        }
    }

    private func addTrack() {
        var song = Track()
        song.project = projectID
        editor = .track(song)
    }

    @ViewBuilder private func projectOptions(_ item: Project) -> some View {
        Button("Edit project", systemImage: "pencil") { editor = .project(item) }
        Button("Delete project", systemImage: "trash", role: .destructive) { remove = .project(item) }
    }
}

struct SongRow: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    let track: Track
    let list: [Track]
    let edit: () -> Void
    let remove: () -> Void
    @State private var voice = false
    @State private var appearance = false
    @State private var task: WorkItem?
    private var ink: Color { library.data.palette(track.id).ink }
    private var active: Bool { track.id == player.current?.id }
    var body: some View {
        HStack(spacing: 10) {
            Button {
                if active { player.toggle() }
                else { player.play(track, in: list, catalog: library.data) }
            } label: {
                HStack(spacing: 12) {
                    Cover(file: library.data.cover(track), size: 48)
                        .overlay {
                            if active && player.playing {
                                Image(systemName: "pause.fill").foregroundStyle(.white).padding(7).background(.black.opacity(0.55), in: Circle())
                            }
                        }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.name).font(.headline).foregroundStyle(active ? ink : Color.primary)
                        Text(track.subtitle.isEmpty ? timestamp(track.duration) : track.subtitle)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }.lineLimit(1)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }
            Button { library.favorite(track.id) } label: {
                Image(systemName: track.favorite ? "heart.fill" : "heart")
                    .foregroundStyle(track.favorite ? ink : Color.secondary).frame(width: 34, height: 44)
            }.accessibilityLabel(track.favorite ? "Remove favorite" : "Favorite")
            Menu {
                Button("Voice notes", systemImage: "mic.fill") { voice = true }
                Button("New task", systemImage: "checklist") { task = WorkItem(project: track.project, track: track.id) }
                Button("Track palette", systemImage: "paintpalette") { appearance = true }
                Button("Edit track", systemImage: "pencil", action: edit)
                ShareLink(item: Storage.url(track.file)) { Label("Share audio", systemImage: "square.and.arrow.up") }
                Button("Delete track", systemImage: "trash", role: .destructive, action: remove)
            } label: {
                Image(systemName: "ellipsis").frame(width: 30, height: 44).contentShape(Rectangle())
                    .accessibilityLabel("Track actions")
            }
        }.buttonStyle(.plain).padding(.vertical, 5)
        .sheet(isPresented: $voice) { VoiceSheet(trackID: track.id) }
        .sheet(isPresented: $appearance) { ThemeSheet(scope: track.id) }
        .sheet(item: $task) { item in TaskEditor(item: item).tint(ink) }
    }
}