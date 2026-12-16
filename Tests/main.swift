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

// No studio key is present in libraries written by 1.0.
var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(result)) as! [String:Any]
legacy.removeValue(forKey: "studio")
var edited = try JSONDecoder().decode(Catalog.self, from: JSONSerialization.data(withJSONObject: legacy))
precondition(edited.tracks == [item] && edited.projects == [project] && edited.studio.cards.isEmpty)
let card = BoardCard(project: project.id, kind: .photo, x: -102.75, y: 300, scale: 1.4, angle: -32, photo: "board.jpg")
let pin = BoardCard(project: project.id, kind: .track, track: item.id)
edited.studio.place(card)
edited.studio.place(pin)
edited.studio.connect(card.id,pin.id)
edited.studio.connect(pin.id,card.id)
precondition(edited.studio.cards.allSatisfy { $0.connections.isEmpty })
edited.studio.connect(card.id,pin.id)
let memo = VoiceNote(track: item.id, file: "memo.m4a", name: "Chorus", position: 42, duration: 7)
edited.studio.voices.append(memo)
var todo = WorkItem(title: "Release", kind: .drop, project: project.id, track: item.id, due: Date(timeIntervalSince1970: 1800000000))
todo.steps = todo.kind.suggestions.map { StepItem(name: $0) }
todo.setComplete(true)
precondition(todo.steps.count == 4 && todo.completed == 4)
todo.steps[1].done = false
todo.syncSteps()
precondition(!todo.done && todo.completed == 3)
edited.studio.save(todo)
let manual = ThemeChoice(automatic: false, accent: 0x6180FF)
edited.studio.overrides[project.id] = manual
let frozen = try JSONEncoder().encode(edited)
edited = try JSONDecoder().decode(Catalog.self, from: frozen)
precondition(edited.theme(for: item.id) == manual)
precondition(edited.studio.cards[0].connections == [pin.id] && edited.studio.cards[0].angle == -32)
precondition(edited.studio.tasks == [todo] && edited.studio.voices.first?.position == 42)
precondition(edited.files == ["art","audio","memo.m4a","board.jpg"])
edited.removeProject(project.id)
precondition(edited.studio.tasks.first?.project == nil && edited.studio.cards.allSatisfy { $0.project == nil })
precondition(edited.theme(for: item.id).automatic)
var newTake = edited.tracks[0]
newTake.file = "audio2"
edited.save(newTake)
precondition(edited.studio.voices.count == 1 && edited.studio.voices[0].position == nil)
edited.removeTrack(item.id)
precondition(edited.studio.voices.isEmpty && edited.files == ["board.jpg"])
precondition(edited.studio.cards.count == 1 && edited.studio.cards[0].connections.isEmpty)
precondition(edited.studio.tasks.count == 1 && edited.studio.tasks[0].track == nil)
let testColors: [UInt8] = [232,64,18,255, 0,0,0,255, 255,255,255,255, 233,65,21,255, 0,0,0,0]
precondition(ArtworkSamples.dominant(testColors).first == 0xE84013)
precondition(ArtworkSamples.dominant([]).isEmpty)
print("Upgrade, palette, board, checklist, memo and cleanup tests passed")