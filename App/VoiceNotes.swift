import SwiftUI
import AVFoundation
import Combine

@MainActor
private final class VoiceSession: ObservableObject {
    @Published var requesting = false
    @Published var recording = false
    @Published var playing: UUID?
    @Published var seconds: Double = 0
    @Published var level: Double = 0
    @Published var problem: String?
    @Published var denied = false
    @Published var pending: VoiceNote?
    private var recorder: AVAudioRecorder?
    private var preview: AVAudioPlayer?
    private var timer: Timer?
    private var currentFile: String?
    private var marker: Double?
    private var generation = UUID()
    private var trackID = UUID()

    func start(_ id: UUID, library: Library) async {
        guard !recording, !requesting, pending == nil else { return }
        let ticket = UUID()
        generation = ticket
        requesting = true
        defer { requesting = false }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard generation == ticket else { return }
        guard granted else { denied = true; return }
        guard UIApplication.shared.applicationState == .active else { return }
        denied = false
        stopPreview(library)
        trackID = id
        marker = library.player.current?.id == id ? library.player.elapsed : nil
        library.player.beginVoice()
        let file = UUID().uuidString + ".m4a"
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            let config: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 96000
            ]
            let device = try AVAudioRecorder(url: Storage.url(file), settings: config)
            device.isMeteringEnabled = true
            guard device.record() else { throw Issue.record }
            recorder = device
            currentFile = file
            recording = true
            seconds = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self, weak library] _ in
                Task { @MainActor in
                    guard let self, let device = self.recorder, let library else { return }
                    if !device.isRecording { self.finish(library); return }
                    self.seconds = device.currentTime
                    device.updateMeters()
                    self.level = min(1, max(0, (Double(device.averagePower(forChannel: 0)) + 55)/55))
                }
            }
        } catch {
            Storage.discard(file)
            library.player.endVoice()
            problem = error.localizedDescription
        }
    }

    func finish(_ library: Library) {
        guard let device = recorder, let file = currentFile else { return }
        timer?.invalidate()
        device.stop()
        recorder = nil
        recording = false
        currentFile = nil
        library.player.endVoice()
        do {
            let duration = try AVAudioPlayer(contentsOf: Storage.url(file)).duration
            guard duration > 0 else { throw Issue.record }
            let count = library.data.studio.voices.filter { $0.track == trackID }.count
            pending = VoiceNote(track: trackID, file: file, name: "Voice note \(count+1)", position: marker, duration: duration)
            store(library)
        } catch {
            Storage.discard(file)
            problem = error.localizedDescription
        }
    }

    func store(_ library: Library) {
        guard let pending else { return }
        var next = library.data
        next.studio.voices.insert(pending, at: 0)
        do {
            try library.commit(next)
            self.pending = nil
        } catch { problem = error.localizedDescription }
    }

    func listen(_ note: VoiceNote, library: Library) {
        let same = playing == note.id
        stopPreview(library)
        if same { return }
        library.player.beginVoice()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback)
            try session.setActive(true)
            let sound = try AVAudioPlayer(contentsOf: Storage.url(note.file))
            guard sound.play() else { throw Issue.play }
            preview = sound
            playing = note.id
            seconds = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self, weak library] _ in
                Task { @MainActor in
                    guard let self, let library, let audio = self.preview else { return }
                    if audio.isPlaying { self.seconds = audio.currentTime }
                    else { self.stopPreview(library) }
                }
            }
        } catch {
            library.player.endVoice()
            problem = error.localizedDescription
        }
    }

    func stopPreview(_ library: Library) {
        guard preview != nil else { return }
        preview?.stop()
        preview = nil
        playing = nil
        timer?.invalidate()
        library.player.endVoice()
    }

    func leave(_ library: Library) {
        generation = UUID()
        finish(library)
        stopPreview(library)
    }

    enum Issue: LocalizedError {
        case record, play
        var errorDescription: String? {
            self == .record ? "Recording failed. Check the microphone and available space." : "This note couldn’t be played."
        }
    }
}

struct VoiceSheet: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var voice = VoiceSession()
    @State private var remove: VoiceNote?
    @State private var rename: VoiceNote?
    @State private var title = ""
    var trackID: UUID
    private var track: Track? { library.data.tracks.first { $0.id == trackID } }
    private var notes: [VoiceNote] { library.data.studio.voices.filter { $0.track == trackID } }
    private var ink: Color { library.data.palette(trackID).ink }

    var body: some View {
        NavigationStack {
            List {
                if let song = track {
                    Section {
                        HStack(spacing: 12) {
                            Cover(file: library.data.cover(song), size: 56)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(song.name).font(.headline)
                                if !song.subtitle.isEmpty { Text(song.subtitle).font(.footnote).foregroundStyle(.secondary) }
                            }
                        }
                        recordControls
                    } footer: {
                        Text("Recording pauses the song. If this track is open in the player, your note remembers its playback position.")
                    }
                }
                if voice.denied {
                    Section {
                        Text("Allow microphone access in Settings to record.")
                        Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                }
                if let pending = voice.pending {
                    Section("Unsaved recording") {
                        Button("Retry saving") { voice.store(library) }
                        ShareLink(item: Storage.url(pending.file)) { Label("Export a copy", systemImage: "square.and.arrow.up") }
                    }
                }
                Section("Voice notes · \(notes.count)") {
                    if notes.isEmpty { Text("Capture a melody or a mix change.").foregroundStyle(.secondary) }
                    ForEach(notes) { note in noteRow(note) }
                }.disabled(voice.recording || voice.requesting)
            }
            .navigationTitle("Voice notes").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("Done") { voice.leave(library); dismiss() }.disabled(voice.requesting || voice.recording || voice.pending != nil)
            } }
            .alert("Rename note", isPresented: Binding(get: { rename != nil }, set: { if !$0 { rename = nil } }),
                   presenting: rename) { note in
                TextField("Name", text: $title)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleaned.isEmpty {
                        library.change { data in
                            if let i = data.studio.voices.firstIndex(where: { $0.id == note.id }) { data.studio.voices[i].name = cleaned }
                        }
                    }
                }
            }
            .alert("Voice notes", isPresented: Binding(get: { voice.problem != nil }, set: { _ in voice.problem = nil })) {
                Button("OK") {}
            } message: { Text(voice.problem ?? "") }
            .confirmationDialog("Delete this recording?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                                titleVisibility: .visible, presenting: remove) { note in
                Button("Delete", role: .destructive) {
                    voice.stopPreview(library)
                    library.change { $0.studio.voices.removeAll { $0.id == note.id } }
                }
            }
        }.tint(ink)
        .interactiveDismissDisabled(voice.recording || voice.requesting || voice.pending != nil)
        .onDisappear { voice.leave(library) }
        .onChange(of: phase) { _, value in if value == .background { voice.leave(library) } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main)) { event in
            if (event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue {
                voice.leave(library)
            }
        }
    }

    private var recordControls: some View {
        VStack(spacing: 16) {
            if voice.recording {
                Text(timestamp(voice.seconds)).font(.largeTitle.monospacedDigit().weight(.medium))
                ProgressView(value: voice.level).tint(.red).accessibilityLabel("Microphone level")
            }
            Button {
                if voice.recording { voice.finish(library) }
                else { Task { await voice.start(trackID, library: library) } }
            } label: {
                Label(voice.recording ? "Stop and save" : "Record note",
                      systemImage: voice.recording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 7)
            }.glassButtons(prominent: true).tint(voice.recording ? Color.red : ink)
                .foregroundStyle(voice.recording ? Color.white : Color.black)
                .disabled(voice.requesting || voice.pending != nil)
        }.padding(.vertical, 8)
    }

    private func noteRow(_ note: VoiceNote) -> some View {
        let active = voice.playing == note.id
        return HStack(spacing: 12) {
            Button { voice.listen(note, library: library) } label: {
                Image(systemName: active ? "stop.circle.fill" : "play.circle.fill").font(.title)
            }.accessibilityLabel(active ? "Stop note" : "Play note")
            VStack(alignment: .leading, spacing: 6) {
                Text(note.name).font(.headline).lineLimit(2)
                Text("\(timestamp(active ? voice.seconds : note.duration)) · \(note.created.formatted(date: .abbreviated, time: .shortened))")
                    .foregroundStyle(.secondary).font(.caption.monospacedDigit())
                if let marker = note.position, let song = track {
                    Button("Play song at \(timestamp(marker))") {
                        voice.stopPreview(library)
                        library.player.play(song, in: [song], catalog: library.data, at: marker)
                        dismiss()
                    }.font(.subheadline)
                }
            }
            Spacer()
            Menu {
                Button("Rename", systemImage: "pencil") { title = note.name; rename = note }
                ShareLink(item: Storage.url(note.file)) { Label("Share recording", systemImage: "square.and.arrow.up") }
                Button("Delete", systemImage: "trash", role: .destructive) { remove = note }
            } label: { Image(systemName: "ellipsis").frame(width: 32, height: 44) }.accessibilityLabel("Recording options")
        }.buttonStyle(.borderless)
    }
}