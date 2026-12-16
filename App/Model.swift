import Foundation

struct Project: Identifiable, Codable, Hashable {
    var id = UUID()
    var name = ""
    var cover: String?
    var notes = ""
}

struct Track: Identifiable, Codable, Hashable {
    var id = UUID()
    var name = ""
    var version = ""
    var bpm = ""
    var key = ""
    var project: UUID?
    var notes = ""
    var lyrics = ""
    var cover: String?
    var file = ""
    var duration = 0.0
    var peaks: [Float] = []
    var favorite = false

    var subtitle: String {
        [version, bpm.isEmpty ? "" : bpm + " BPM", key].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct BoardCard: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case photo, note, link, track, palette, drawing }
    var id = UUID()
    var project: UUID?
    var kind: Kind
    var x: Double = 0
    var y: Double = 0
    var scale: Double = 1
    var angle: Double = 0
    var text = ""
    var color = 0xFFE0A6
    var photo: String?
    var drawing: String?
    var track: UUID?
    var link = ""
    var swatches: [Int] = []
    var connections: [UUID] = []
}

enum WorkKind: String, Codable, CaseIterable {
    case promotion = "Promotion"
    case recording = "Recording"
    case review = "Review"
    case drop = "Drop date"
    case other = "Other"

    var symbol: String {
        switch self {
        case .promotion: return "megaphone.fill"
        case .recording: return "mic.fill"
        case .review: return "headphones"
        case .drop: return "calendar.badge.clock"
        case .other: return "checklist"
        }
    }

    var suggestions: [String] {
        switch self {
        case .promotion: return ["Prepare teaser clip", "Choose audience and ad budget", "Schedule posts", "Check campaign results"]
        case .recording: return ["Check input levels", "Record lead take", "Capture doubles and harmonies", "Back up the session"]
        case .review: return ["Listen on headphones", "Check the car mix", "Review voice notes", "Approve final mix"]
        case .drop: return ["Approve master and artwork", "Verify credits and metadata", "Submit to distributor", "Check release links"]
        case .other: return []
        }
    }
}

struct StepItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var done = false
}

struct WorkItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var kind: WorkKind = .other
    var project: UUID?
    var track: UUID?
    var due: Date?
    var notes = ""
    var steps: [StepItem] = []
    var done = false
    var completed: Int { steps.filter(\.done).count }

    mutating func setComplete(_ value: Bool) {
        done = value
        for i in steps.indices { steps[i].done = value }
    }

    mutating func syncSteps() {
        if !steps.isEmpty { done = steps.allSatisfy(\.done) }
    }
}

struct VoiceNote: Identifiable, Codable, Equatable {
    var id = UUID()
    var track: UUID
    var file: String
    var name: String
    var position: Double?
    var duration: Double
    var created = Date()
}

struct ThemeChoice: Codable, Equatable {
    var automatic = true
    var accent = 0xFF7146
}

struct Studio: Codable {
    var cards: [BoardCard] = []
    var tasks: [WorkItem] = []
    var voices: [VoiceNote] = []
    var theme = ThemeChoice()
    var overrides: [UUID: ThemeChoice] = [:]
    var showIntro = true

    mutating func save(_ item: WorkItem) {
        if let i = tasks.firstIndex(where: { $0.id == item.id }) { tasks[i] = item }
        else { tasks.insert(item, at: 0) }
    }

    mutating func place(_ item: BoardCard) {
        cards.removeAll { $0.id == item.id }
        cards.append(item)
    }

    mutating func removeCard(_ id: UUID) {
        cards.removeAll { $0.id == id }
        for i in cards.indices { cards[i].connections.removeAll { $0 == id } }
    }

    mutating func connect(_ a: UUID, _ b: UUID) {
        guard a != b, let i = cards.firstIndex(where: { $0.id == a }),
              let j = cards.firstIndex(where: { $0.id == b }), cards[i].project == cards[j].project else { return }
        let exists = cards[i].connections.contains(b) || cards[j].connections.contains(a)
        cards[i].connections.removeAll { $0 == b }
        cards[j].connections.removeAll { $0 == a }
        if !exists { cards[i].connections.append(b) }
    }
}

struct Catalog: Codable {
    var projects: [Project] = []
    var tracks: [Track] = []
    var studio = Studio()

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projects = try c.decode([Project].self, forKey: .projects)
        tracks = try c.decode([Track].self, forKey: .tracks)
        studio = try c.decodeIfPresent(Studio.self, forKey: .studio) ?? Studio()
    }

    func theme(for id: UUID?) -> ThemeChoice {
        if let id, let choice = studio.overrides[id] { return choice }
        if let song = tracks.first(where: { $0.id == id }), let p = song.project,
           let choice = studio.overrides[p] { return choice }
        return studio.theme
    }

    func artwork(for id: UUID?) -> String? {
        if let song = tracks.first(where: { $0.id == id }) { return cover(song) }
        return projects.first { $0.id == id }?.cover
    }

    func cover(_ track: Track) -> String? {
        track.cover ?? projects.first { $0.id == track.project }?.cover
    }

    var files: Set<String> {
        var result = Set(projects.compactMap(\.cover) + tracks.compactMap(\.cover) + tracks.map(\.file))
        result.formUnion(studio.cards.compactMap(\.photo))
        result.formUnion(studio.cards.compactMap(\.drawing))
        result.formUnion(studio.voices.map(\.file))
        return result
    }

    mutating func save(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        projects.insert(project, at: 0)
    }

    mutating func save(_ track: Track) {
        if let existing = tracks.first(where: { $0.id == track.id }), existing.file != track.file {
            for i in studio.voices.indices where studio.voices[i].track == track.id {
                studio.voices[i].position = nil
            }
        }
        for i in studio.tasks.indices where studio.tasks[i].track == track.id {
            studio.tasks[i].project = track.project
        }
        tracks.removeAll { $0.id == track.id }
        tracks.insert(track, at: 0)
    }

    mutating func removeTrack(_ id: UUID) {
        tracks.removeAll { $0.id == id }
        studio.voices.removeAll { $0.track == id }
        studio.overrides[id] = nil
        for card in studio.cards.filter({ $0.track == id }) { studio.removeCard(card.id) }
        for i in studio.tasks.indices where studio.tasks[i].track == id { studio.tasks[i].track = nil }
    }

    mutating func removeProject(_ id: UUID) {
        studio.overrides[id] = nil
        for i in studio.cards.indices where studio.cards[i].project == id { studio.cards[i].project = nil }
        for i in studio.tasks.indices where studio.tasks[i].project == id { studio.tasks[i].project = nil }
        projects.removeAll { $0.id == id }
        for i in tracks.indices where tracks[i].project == id {
            tracks[i].project = nil
        }
    }
}

// Keep broad, distinct groups of pixels. Give saturated regions some extra weight
// so a small colored subject can stand out from a nearly black background.
enum ArtworkSamples {
    static func dominant(_ pixels: [UInt8]) -> [Int] {
        var groups: [Int: (r: Int, g: Int, b: Int, n: Int)] = [:]
        for i in stride(from: 0, to: pixels.count - pixels.count % 4, by: 4) {
            let r = Int(pixels[i]), g = Int(pixels[i+1]), b = Int(pixels[i+2])
            guard pixels[i+3] >= 180 else { continue }
            let key = (r >> 5) * 64 + (g >> 5) * 8 + (b >> 5)
            let v = groups[key] ?? (0,0,0,0)
            groups[key] = (v.0 + r, v.1 + g, v.2 + b, v.3 + 1)
        }
        let ranked = groups.values.map { v -> (rgb: [Int], score: Double) in
            let rgb = [v.r/v.n, v.g/v.n, v.b/v.n]
            let hi = rgb.max()!, lo = rgb.min()!
            let weight = Double(hi-lo) / 140 + (hi < 40 || lo > 228 ? 0.02 : 0.14)
            return (rgb, sqrt(Double(v.n)) * weight)
        }.sorted { a,b in a.score == b.score ? a.rgb.lexicographicallyPrecedes(b.rgb) : a.score > b.score }
        var chosen: [[Int]] = []
        for candidate in ranked {
            let rgb = candidate.rgb
            if chosen.contains(where: { old in
                let r = rgb[0]-old[0], g = rgb[1]-old[1], b = rgb[2]-old[2]
                return r*r + g*g + b*b < 3600
            }) { continue }
            chosen.append(rgb)
            if chosen.count == 5 { break }
        }
        return chosen.map { $0[0]*65536 + $0[1]*256 + $0[2] }
    }
}