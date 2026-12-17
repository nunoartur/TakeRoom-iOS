// Simulator-only recording. The same SwiftUI screens as the device app,
// driven by timed state changes. No audio files or microphone required.
import SwiftUI

struct TestScreen: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @State private var section = 0
    @State private var path: [UUID] = []
    @State private var listening = false
    @State private var notes = false
    @State private var board = false
    @State private var palette = false
    @State private var checklist = false

    var body: some View {
        TabView(selection: $section) {
            NavigationStack(path: $path) {
                CollectionView(section: 0).navigationDestination(for: UUID.self) { id in
                    CollectionView(section: 0, projectID: id)
                }
            }.safeAreaInset(edge: .bottom, spacing: 0) {
                if let song = player.current { MiniPlayer(song: song) { listening = true } }
            }.tabItem { Label("Library", systemImage: "square.stack.fill") }.tag(0)
            NavigationStack { CollectionView(section: 1) }.tabItem { Label("Tracks", systemImage: "waveform") }.tag(1)
            NavigationStack { BoardList() }.tabItem { Label("Boards", systemImage: "square.grid.2x2.fill") }.tag(2)
            NavigationStack { Planner() }.tabItem { Label("Tasks", systemImage: "checklist") }.tag(3)
            NavigationStack { CollectionView(section: 2) }.tabItem { Label("Favorites", systemImage: "heart.fill") }.tag(4)
        }
        .sheet(isPresented: $listening) {
            NowPlaying().presentationDragIndicator(.visible)
                .sheet(isPresented: $notes) {
                    if let song = player.current { VoiceSheet(trackID: song.id) }
                }
        }
        .fullScreenCover(isPresented: $board) { BoardRoom(project: library.data.projects.first?.id) }
        .sheet(isPresented: $palette) { ThemeSheet(scope: library.data.projects.first?.id) }
        .sheet(isPresented: $checklist) {
            if let item = library.data.studio.tasks.first { TaskEditor(item: item) }
        }
        .task {
            func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
            await wait(3400)
            guard let album = library.data.projects.first, let song = library.data.tracks.first else { return }
            withAnimation { path.append(album.id) }
            await wait(1800)
            withAnimation { player.previewTrack(song) }
            await wait(1250)
            listening = true
            await wait(1250)
            for i in 0...28 {
                player.demoSeek(19 + 19*(1 - cos(.pi*Double(i)/28))/2)
                await wait(32)
            }
            await wait(550)
            withAnimation(.spring) { library.favorite(song.id) }
            await wait(950)
            notes = true
            await wait(1450)
            withAnimation(.smooth) {
                library.change { data in
                    data.studio.voices.insert(VoiceNote(track: song.id, file: "demo-2", name: "Double the last line", position: 38, duration: 7), at: 0)
                }
            }
            await wait(2350)
            notes = false
            await wait(550)
            listening = false
            await wait(950)
            board = true
            await wait(1300)
            withAnimation(.smooth(duration: 0.9)) {
                library.change { data in
                    data.studio.cards[1].x = 86
                    data.studio.cards[1].y = -9
                    data.studio.cards[1].angle = 6
                }
            }
            await wait(1000)
            withAnimation {
                library.change { data in
                    let pins = data.studio.cards
                    data.studio.connect(pins[0].id, pins[1].id)
                    data.studio.connect(pins[1].id, pins[2].id)
                }
            }
            await wait(2300)
            board = false
            await wait(900)
            palette = true
            await wait(5400)
            palette = false
            await wait(700)
            withAnimation { section = 3 }
            await wait(1750)
            withAnimation(.smooth) {
                library.change { data in data.studio.tasks[0].setComplete(true) }
            }
            await wait(1250)
            checklist = true
            await wait(5100)
            checklist = false
            await wait(1100)
            withAnimation { section = 0 }
            await wait(1000)
            withAnimation { path.removeAll() }
        }
    }

    static func seed(_ data: inout Catalog) {
        data = Catalog()
        var album = Project(name: "Blue Hour")
        if let source = Bundle.main.url(forResource: "AppIcon60x60@3x", withExtension: "png"),
           let bytes = try? Data(contentsOf: source) { album.cover = try? Storage.saveImage(bytes) }
        data.save(album)
        for (i, version) in ["First take", "Vocal edit", "Mix 03"].enumerated() {
            var song = Track(name: "Low Light", version: version, bpm: "96", key: "F♯m")
            song.file = "preview-\(i)"
            song.duration = 146 + Double(i)*2
            song.project = album.id
            for j in 0..<96 {
                let x = Double(j)
                let level = 0.36 + 0.13*sin(x*0.4) + 0.16*sin(x*2.7) + 0.12*cos(x*4.5)
                song.peaks.append(Float(max(0.06,level + (j > 42 && j < 80 ? 0.21 : 0))))
            }
            data.save(song)
        }
        let song = data.tracks[0]
        data.studio.voices = [VoiceNote(track: song.id, file: "demo-1", name: "Try a softer intro", position: 8, duration: 11)]
        data.studio.place(BoardCard(project: album.id, kind: .note, x: -67, y: -175, angle: -6, text: "Open with a breath. Bring the drums in late."))
        data.studio.place(BoardCard(project: album.id, kind: .palette, x: -12, y: -76, angle: -4, text: "Dusk into dawn", swatches: [0x444497,0x966BBD,0xF78264,0xFFBD94]))
        data.studio.place(BoardCard(project: album.id, kind: .track, x: -60, y: 145, angle: -5, text: "Mix 03", track: song.id))
        for (i, kind) in [WorkKind.recording, .review, .promotion, .drop].enumerated() {
            var task = WorkItem(title: ["Double the chorus","Check the final mix","Post the teaser","Release Blue Hour"][i], kind: kind, project: album.id)
            task.due = Calendar.current.date(byAdding: .day, value: 3+i*2, to: Date())
            task.steps = kind.suggestions.map { StepItem(name: $0) }
            task.steps[0].done = true
            if i == 0 { task.steps[1].done = true; task.steps[2].done = true }
            data.studio.tasks.append(task)
        }
    }
}
