import SwiftUI

struct MiniPlayer: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    let song: Track
    let expand: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            Button(action: expand) {
                HStack(spacing: 12) {
                    Cover(file: library.data.cover(song), size: 40).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.name).font(.subheadline.weight(.semibold))
                        if !song.version.isEmpty { Text(song.version).font(.caption).foregroundStyle(.secondary) }
                        ProgressView(value: min(song.duration, player.elapsed), total: max(0.01, song.duration))
                            .progressViewStyle(.linear)
                    }.lineLimit(1)
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.accessibilityHint("Open Now Playing")
            Button(action: player.toggle) {
                Image(systemName: player.playing ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
            }.accessibilityLabel(player.playing ? "Pause" : "Play")
            Button { player.step(1) } label: {
                Image(systemName: "forward.end.fill").frame(width: 44, height: 44)
            }.accessibilityLabel("Next track")
        }
        .font(.title3).buttonStyle(.plain)
        .padding(.leading, 9).padding(.trailing, 12).padding(.vertical, 7)
        .glassBar()
        .padding(.horizontal, 12).padding(.vertical, 5)
    }
}

struct NowPlaying: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss
    @State private var edit: EditItem?
    @State private var voice: Track?
    @State private var artwork: Track?
    @State private var task: WorkItem?
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var palette: Palette { library.data.palette(player.current?.id) }
    var body: some View {
        NavigationStack {
            if let song = player.current {
                ScrollView {
                    VStack(spacing: 22) {
                        Button { artwork = song } label: {
                            Cover(file: library.data.cover(song), size: 268).id(song.id)
                                .shadow(color: .black.opacity(0.4), radius: 16, y: 12)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }.buttonStyle(.plain).accessibilityLabel("View cover and palette")
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(song.name).font(.title2.bold())
                                Text(song.subtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button { library.favorite(song.id) } label: {
                                Image(systemName: song.favorite ? "heart.fill" : "heart").font(.title2)
                                    .foregroundStyle(song.favorite ? palette.ink : Color.secondary)
                            }.accessibilityLabel("Toggle favorite")
                        }
                        VStack {
                            Waveform(ink: palette.ink, peaks: song.peaks, position: player.elapsed / max(0.01, song.duration)) { fraction in
                                player.seek(fraction * song.duration)
                            }
                            HStack {
                                Text(timestamp(player.elapsed))
                                Spacer()
                                Text(timestamp(song.duration))
                            }.monospacedDigit().font(.caption).foregroundStyle(.secondary)
                        }
                        HStack {
                            Button { player.repeatOne.toggle() } label: {
                                Image(systemName: "repeat.1")
                                    .foregroundStyle(player.repeatOne ? palette.ink : Color.secondary)
                            }.accessibilityLabel("Repeat track")
                            Spacer()
                            Button { player.step(-1) } label: { Image(systemName: "backward.end.fill") }
                            Spacer()
                            Button(action: player.toggle) {
                                Image(systemName: player.playing ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 66))
                            }
                            Spacer()
                            Button { player.step(1) } label: { Image(systemName: "forward.end.fill") }
                            Spacer()
                            ShareLink(item: Storage.url(song.file)) { Image(systemName: "square.and.arrow.up").foregroundStyle(.secondary) }
                        }.font(.title2).buttonStyle(.plain)
                        HStack(spacing: 12) {
                            Button { voice = song } label: {
                                let count = library.data.studio.voices.filter { $0.track == song.id }.count
                                Label(count > 0 ? "Voice notes · \(count)" : "Voice note", systemImage: "mic.fill")
                            }
                            Button("Task", systemImage: "plus") { task = WorkItem(project: song.project, track: song.id) }
                        }.font(.subheadline.weight(.semibold)).glassButtons().buttonBorderShape(.capsule)
                        if !song.notes.isEmpty { textBlock("Notes", song.notes) }
                        if !song.lyrics.isEmpty { textBlock("Lyrics", song.lyrics) }
                    }.padding(24)
                }
                .background(palette.backdrop.ignoresSafeArea())
                .animation(reduce ? nil : .easeInOut(duration: 0.45), value: palette)
                .animation(reduce ? nil : .smooth(duration: 0.32), value: song.id)
                .navigationTitle("Now playing").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) { Button("Edit") { edit = .track(song) } }
                }
            }
        }
        .tint(palette.ink)
        .sheet(item: $voice) { song in VoiceSheet(trackID: song.id) }
        .sheet(item: $artwork) { song in ArtView(id: song.id, title: song.name) }
        .sheet(item: $task) { task in TaskEditor(item: task).tint(palette.ink) }
        .sheet(item: $edit) { item in Editor(item, existing: true) }
        .onChange(of: player.current?.id) { _, value in if value == nil { dismiss() } }
    }

    private func textBlock(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Divider()
            Text(label).font(.headline)
            Text(text).lineSpacing(6).textSelection(.enabled).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Waveform: View {
    let ink: Color
    let peaks: [Float]
    let position: Double
    var seek: (Double) -> Void
    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let samples = peaks.isEmpty ? [Float](repeating: 0.1, count: 96) : peaks
                let width = size.width / CGFloat(samples.count)
                for (i, sample) in samples.enumerated() {
                    let height = max(3, size.height * CGFloat(sample))
                    let rect = CGRect(x: CGFloat(i) * width, y: (size.height-height)/2, width: width * 0.65, height: height)
                    let played = Double(i) / Double(samples.count) < position
                    context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(played ? ink : Color.gray))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                seek(max(0, min(1, Double(value.location.x / max(1, proxy.size.width)))))
            })
            .accessibilityLabel("Playback position")
            .accessibilityValue("\(Int(position*100)) percent")
            .accessibilityAdjustableAction { direction in
                seek(min(1, max(0, position + (direction == .increment ? 0.05 : -0.05))))
            }
        }.frame(height: 56)
    }
}