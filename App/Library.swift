import SwiftUI
import AVFoundation

enum Storage {
    static let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let index = directory.appendingPathComponent("Library.json")
    static func url(_ file: String) -> URL { directory.appendingPathComponent(file) }

    static func image(_ file: String?) -> UIImage? {
        guard let file else { return nil }
        return UIImage(contentsOfFile: url(file).path)
    }

    static func saveImage(_ data: Data) throws -> String {
        guard let image = UIImage(data: data), image.size.width > 0 else { throw Issue.picture }
        let side = min(1100, min(image.size.width, image.size.height))
        let scale = side / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let result = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side-size.width)/2, y: (side-size.height)/2, width: size.width, height: size.height))
        }
        guard let jpeg = result.jpegData(compressionQuality: 0.9) else { throw Issue.picture }
        let file = UUID().uuidString + ".jpg"
        try jpeg.write(to: url(file), options: .atomic)
        return file
    }

    static func copyAudio(_ source: URL) throws -> (String, Double, [Float]) {
        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        let name = UUID().uuidString + "." + source.pathExtension.lowercased()
        let destination = url(name)
        var coordinatorError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinatorError) { file in
            do { try FileManager.default.copyItem(at: file, to: destination) }
            catch { copyError = error }
        }
        if let error = coordinatorError { throw error }
        if let error = copyError { throw error }
        do {
            let audio = try AVAudioPlayer(contentsOf: destination)
            guard audio.duration.isFinite, audio.duration > 0 else { throw Issue.audio }
            return (name, audio.duration, waveform(destination))
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw Issue.audio
        }
    }

    static func waveform(_ url: URL) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192) else { return [] }
        var levels = [Float](repeating: 0, count: 96)
        let length = file.length
        while file.framePosition < length {
            let bin = min(95, Int(96 * file.framePosition / length))
            do { try file.read(into: buffer, frameCount: 8192) } catch { break }
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { break }
            var sum: Float = 0
            for i in stride(from: 0, to: Int(buffer.frameLength), by: 8) { sum += samples[i] * samples[i] }
            levels[bin] = max(levels[bin], sqrt(sum / Float(buffer.frameLength)))
        }
        let peak = max(levels.max() ?? 0, 0.00001)
        return levels.map { $0 / peak }
    }

    enum Issue: LocalizedError {
        case audio, picture, invalid, locked
        var errorDescription: String? {
            switch self {
            case .audio: return "This file could not be played. Try MP3, WAV or M4A."
            case .picture: return "Choose a different image."
            case .invalid: return "Enter a name and a valid BPM if supplied."
            case .locked: return "The library could not be read. Your original files have been left untouched."
            }
        }
    }
}

@MainActor
final class Library: ObservableObject {
    @Published private(set) var data = Catalog()
    @Published var error: String?
    let player = Player()
    private var locked = false

    init() {
        guard FileManager.default.fileExists(atPath: Storage.index.path) else { return }
        do { data = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: Storage.index)) }
        catch { locked = true; self.error = Storage.Issue.locked.localizedDescription }
    }

    func commit(_ next: Catalog) throws {
        guard !locked else { throw Storage.Issue.locked }
        let bytes = try JSONEncoder().encode(next)
        try bytes.write(to: Storage.index, options: .atomic)
        let obsolete = data.files.subtracting(next.files)
        data = next
        player.reconcile(next)
        for file in obsolete where UUID(uuidString: (file as NSString).deletingPathExtension) != nil {
            try? FileManager.default.removeItem(at: Storage.url(file))
        }
    }

    func change(_ update: (inout Catalog) -> Void) {
        var next = data
        update(&next)
        do { try commit(next) } catch { self.error = error.localizedDescription }
    }

    func favorite(_ id: UUID) {
        change { catalog in
            if let i = catalog.tracks.firstIndex(where: { $0.id == id }) {
                catalog.tracks[i].favorite.toggle()
            }
        }
    }
}

func timestamp(_ seconds: Double) -> String {
    let n = max(0, Int(seconds))
    return String(format: "%d:%02d", n / 60, n % 60)
}