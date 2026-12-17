// Only compiled by the simulator smoke test, outside the device target.
import SwiftUI
struct TestScreen: View {
    @EnvironmentObject private var library: Library
    let screen = ProcessInfo.processInfo.environment["TAKEROOM_SCREEN"] ?? "library"
    @ViewBuilder var body: some View {
        switch screen {
        case "board", "photo": Home().fullScreenCover(isPresented: .constant(true)) { BoardRoom(project: nil) }
        case "mini": Home()
        case "player": NowPlaying()
        case "tasks": NavigationStack { Planner() }
        case "checklist": if let item = library.data.studio.tasks.last { TaskEditor(item: item).id(item.id) }
        case "project": if let album = library.data.projects.first { NavigationStack { CollectionView(section: 0, projectID: album.id) } }
        case "palette": if let album = library.data.projects.first { ThemeSheet(scope: album.id) }
        case "theme": ThemeSheet()
        case "voice": if let song = library.data.tracks.first { VoiceSheet(trackID: song.id) }
        default: Opening()
        }
    }

    static func seed(_ data: inout Catalog) {
        data = Catalog()
        var album = Project(name: "Project preview")
        if let source = Bundle.main.url(forResource: "AppIcon60x60@2x", withExtension: "png"),
           let bytes = try? Data(contentsOf: source) { album.cover = try? Storage.saveImage(bytes) }
        data.save(album)
        var song = Track(name: "Recorder check", version: "Draft", bpm: "90")
        song.duration = 145
        song.project = album.id
        song.file = "test-only"
        data.save(song)
        data.studio.place(BoardCard(kind: .note, x: -40, y: -130, angle: -5, text: "Revisit the second verse before the session."))
        data.studio.place(BoardCard(kind: .palette, x: 45, y: 65, angle: 6, text: "Cover colors", swatches: [0x6E4668,0xF79663,0xF9D8AF]))
        let pins = data.studio.cards
        data.studio.connect(pins[0].id, pins[1].id)
        if ProcessInfo.processInfo.environment["TAKEROOM_SCREEN"] == "photo" {
            data.studio.place(BoardCard(kind: .photo, x: -40, y: 185, angle: -4, text: "Cover reference", photo: album.cover))
        }
        var checklist = WorkItem(title: "Record harmonies", kind: .recording)
        checklist.steps = WorkKind.recording.suggestions.map { StepItem(name: $0) }
        checklist.steps[0].done = true
        data.studio.save(checklist)
        data.studio.save(WorkItem(title: "Plan the release", kind: .promotion))
    }
}