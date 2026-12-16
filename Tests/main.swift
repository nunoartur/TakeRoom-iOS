import Foundation

var catalog = Catalog()
precondition(catalog.projects.isEmpty && catalog.tracks.isEmpty)
let project = Project(name: "Check", cover: "art")
catalog.save(project)
var item = Track(name: "Test", version: "v1", bpm: "90", key: "C", project: project.id,
                 notes: "Note", lyrics: "Line 1\nLine 2", file: "audio")
catalog.save(item)
item.version = "v2"
catalog.save(item)
let result = try JSONDecoder().decode(Catalog.self, from: JSONEncoder().encode(catalog))
precondition(result.tracks == [item] && result.projects == [project])
precondition(result.cover(item) == "art")
catalog.removeProject(project.id)
precondition(catalog.tracks.count == 1 && catalog.tracks[0].project == nil)
precondition(catalog.files == ["audio"])
print("Library tests passed")
