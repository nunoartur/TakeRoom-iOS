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

struct Catalog: Codable {
    var projects: [Project] = []
    var tracks: [Track] = []

    func cover(_ track: Track) -> String? {
        track.cover ?? projects.first { $0.id == track.project }?.cover
    }

    var files: Set<String> {
        Set(projects.compactMap(\.cover) + tracks.compactMap(\.cover) + tracks.map(\.file))
    }

    mutating func save(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        projects.insert(project, at: 0)
    }

    mutating func save(_ track: Track) {
        tracks.removeAll { $0.id == track.id }
        tracks.insert(track, at: 0)
    }

    mutating func removeProject(_ id: UUID) {
        projects.removeAll { $0.id == id }
        for i in tracks.indices where tracks[i].project == id {
            tracks[i].project = nil
        }
    }
}
