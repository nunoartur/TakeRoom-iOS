// Only compiled by the simulator smoke test, outside the device target.
import SwiftUI
struct TestScreen: View {
    @EnvironmentObject private var library: Library
    let screen = ProcessInfo.processInfo.environment["TAKEROOM_SCREEN"] ?? "library"
    @ViewBuilder var body: some View {
        switch screen {
        case "board": NavigationStack { Board(project: nil) }
        case "tasks": NavigationStack { Planner() }
        case "theme": ThemeSheet()
        case "voice": if let song = library.data.tracks.first { VoiceSheet(trackID: song.id) }
        default: Opening()
        }
    }

    static func seed(_ data: inout Catalog) {
        data = Catalog()
        var song = Track(name: "Recorder check", version: "Draft", bpm: "90")
        song.file = "test-only"
        data.save(song)
        data.studio.place(BoardCard(kind: .note, x: -40, y: -130, angle: -5, text: "Revisit the second verse before the session."))
        data.studio.place(BoardCard(kind: .palette, x: 45, y: 65, angle: 6, text: "Cover colors", swatches: [0x6E4668,0xF79663,0xF9D8AF]))
        var checklist = WorkItem(title: "Record harmonies", kind: .recording)
        checklist.steps = WorkKind.recording.suggestions.map { StepItem(name: $0) }
        checklist.steps[0].done = true
        data.studio.save(checklist)
        data.studio.save(WorkItem(title: "Plan the release", kind: .promotion))
    }
}