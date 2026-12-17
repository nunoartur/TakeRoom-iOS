import SwiftUI
import AVFoundation
import MediaPlayer

@MainActor
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: Track?
    @Published private(set) var playing = false
    @Published private(set) var elapsed = 0.0
    @Published var repeatOne = false
    @Published var error: String?
    private var queue: [UUID] = []
    private var catalog = Catalog()
    private var audio: AVAudioPlayer?
    private var timer: Timer?
    private var voiceInUse = false
    private var resumeAfterInterruption = false

    #if SCREEN_CHECK
    func previewTrack(_ song: Track?) {
        current = song
        playing = song != nil
        elapsed = 38
    }
    #endif

    override init() {
        super.init()
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.step(1) }
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.step(-1) }
            return .success
        }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let seconds = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor in self?.seek(seconds) }
            return .success
        }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)),
            name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged(_:)),
            name: AVAudioSession.routeChangeNotification, object: nil)
    }

    @objc private func interrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        if raw == AVAudioSession.InterruptionType.began.rawValue {
            resumeAfterInterruption = playing
            pause()
        } else {
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) { resume() }
            resumeAfterInterruption = false
        }
    }

    @objc nonisolated private func routeChanged(_ note: Notification) {
        if let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
           raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
            Task { @MainActor [weak self] in self?.pause() }
        }
    }

    func reconcile(_ data: Catalog) {
        let oldCover = current.flatMap { catalog.cover($0) }
        catalog = data
        queue.removeAll { id in !data.tracks.contains { $0.id == id } }
        guard let old = current else { return }
        if let updated = data.tracks.first(where: { $0.id == old.id }), updated.file == old.file {
            guard updated != old || oldCover != data.cover(updated) else { return }
            current = updated
            metadata()
        } else {
            pause()
            current = nil
            audio = nil
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func beginVoice() {
        resumeAfterInterruption = false
        pause()
        voiceInUse = true
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func endVoice() {
        guard voiceInUse else { return }
        voiceInUse = false
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.playback)
        metadata()
    }

    func play(_ track: Track, in list: [Track], catalog: Catalog, at seconds: Double = 0) {
        guard !voiceInUse else { return }
        self.catalog = catalog
        queue = list.map(\.id)
        load(track, at: seconds)
    }

    private func load(_ track: Track, at seconds: Double = 0) {
        do {
            let next = try AVAudioPlayer(contentsOf: Storage.url(track.file))
            audio?.stop()
            audio = next
            next.delegate = self
            current = track
            next.currentTime = min(seconds, next.duration)
            elapsed = next.currentTime
            resume()
        } catch { self.error = "Unable to open the audio file for \(track.name)." }
    }

    func toggle() {
        if playing { pause() } else { resume() }
    }

    func resume() {
        guard !voiceInUse, let audio else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            guard audio.play() else { throw Storage.Issue.audio }
            playing = true
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.playing else { return }
                    self.elapsed = self.audio?.currentTime ?? 0
                }
            }
            metadata()
        } catch {
            playing = false
            self.error = error.localizedDescription
        }
    }

    func pause() {
        audio?.pause()
        playing = false
        timer?.invalidate()
        elapsed = audio?.currentTime ?? 0
        metadata()
    }

    func seek(_ seconds: Double) {
        guard let audio else { return }
        audio.currentTime = min(max(seconds, 0), audio.duration)
        elapsed = audio.currentTime
        metadata()
    }

    func step(_ delta: Int, automatic: Bool = false) {
        guard !voiceInUse, let song = current, let index = queue.firstIndex(of: song.id) else { return }
        if delta < 0 && elapsed > 3 { seek(0); return }
        if automatic && repeatOne { seek(0); resume(); return }
        if automatic && index + 1 == queue.count { pause(); seek(0); return }
        let id = queue[(index + delta + queue.count) % queue.count]
        if let track = catalog.tracks.first(where: { $0.id == id }) { load(track) }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.audio === player else { return }
            if flag { self.step(1, automatic: true) } else { self.pause() }
        }
    }

    private func metadata() {
        guard !voiceInUse, let track = current else { return }
        var values: [String: Any] = [
            MPMediaItemPropertyTitle: track.name,
            MPMediaItemPropertyArtist: track.version,
            MPMediaItemPropertyPlaybackDuration: track.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
        if let image = Storage.image(catalog.cover(track)) {
            values[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = values
    }
}