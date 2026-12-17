# Add timing cues to the temporary copy compiled ONLY for simulator video.
import sys, pathlib
root = pathlib.Path(sys.argv[1])
def patch(file, original, new):
    path = root / file
    src = path.read_text()
    assert src.count(original) == 1, original
    path.write_text(src.replace(original, new))
patch('Player.swift', '    func previewTrack', '''    func demoSeek(_ value: Double) { elapsed = value }
    func previewTrack''')
patch('Player.swift', 'elapsed = 38', 'elapsed = 19')
patch('Theme.swift', '.onAppear { draft = library.data.theme(for: scope); intro = library.data.studio.showIntro }', '''
        .onAppear { draft = library.data.theme(for: scope); intro = library.data.studio.showIntro }
        .task {
            for color in [0xB18BFF,0x63D5CE,0xFF7146] {
                try? await Task.sleep(for: .milliseconds(1100))
                withAnimation(.easeInOut(duration: 0.35)) {
                    draft = ThemeChoice(automatic: color == 0xFF7146, accent: color)
                }
            }
        }''')
patch('Planner.swift', '.navigationTitle(existing ? "Edit task" : "New task")', '''.navigationTitle(existing ? "Edit task" : "New task")
            .task {
                try? await Task.sleep(for: .milliseconds(800))
                for i in item.steps.indices.dropFirst() {
                    try? await Task.sleep(for: .milliseconds(630))
                    withAnimation(.smooth) { item.steps[i].done = true; item.syncSteps() }
                }
            }''')
