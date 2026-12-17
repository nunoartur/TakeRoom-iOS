import SwiftUI
import PhotosUI
import PencilKit

private struct BoardDestination: Identifiable {
    let project: UUID?
    var id: String { project?.uuidString ?? "loose" }
}

struct BoardList: View {
    @EnvironmentObject private var library: Library
    @State private var create = false
    @State private var destination: BoardDestination?
    var body: some View {
        List {
            link(nil, "Loose ideas", nil)
            Section("Project boards") {
                ForEach(library.data.projects) { project in
                    link(project.id, project.name, project.cover)
                }
                Button("New project", systemImage: "folder.badge.plus") { create = true }
            }
        }
        .navigationTitle("Boards")
        .fullScreenCover(item: $destination) { BoardRoom(project: $0.project) }
        .sheet(isPresented: $create) { Editor(.project(Project()), existing: false) }
    }
    private func link(_ id: UUID?, _ name: String, _ cover: String?) -> some View {
        let cards = library.data.studio.cards.filter { $0.project == id }
        return Button { destination = BoardDestination(project: id) } label: {
            HStack(spacing: 14) {
                Cover(file: cards.reversed().compactMap(\.photo).first ?? cover, size: 60)
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).font(.headline)
                    Text(cards.count == 1 ? "1 pin" : "\(cards.count) pins").foregroundStyle(.secondary).font(.subheadline)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }.padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// Both entry points present above Home. The tab bar and mini player stay
// mounted behind the board, preserving the queue and navigation path.
struct BoardRoom: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    let project: UUID?

    var body: some View {
        NavigationStack {
            Board(project: project)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close board", systemImage: "xmark") { dismiss() }
                    }
                    if let song = player.current {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(action: player.toggle) {
                                Image(systemName: player.playing ? "pause.fill" : "play.fill")
                            }
                            .accessibilityLabel(player.playing ? "Pause \(song.name)" : "Play \(song.name)")
                        }
                    }
                }
        }
        .tint(library.data.palette(project).ink)
        .alert("TakeRoom", isPresented: Binding(
            get: { library.error != nil || player.error != nil },
            set: { if !$0 { library.error = nil; player.error = nil } }
        )) {
            Button("OK") { library.error = nil; player.error = nil }
        } message: { Text(library.error ?? player.error ?? "") }
    }
}

private struct BoardToolStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
            .opacity(enabled ? (configuration.isPressed ? 0.5 : 1) : 0.3)
    }
}

private struct Board: View {
    @EnvironmentObject private var library: Library
    let project: UUID?
    @State private var photos: [PhotosPickerItem] = []
    @State private var center = CGPoint.zero
    @State private var zoom: CGFloat = 1
    @GestureState private var pan = CGSize.zero
    @GestureState private var pinch: CGFloat = 1
    @State private var selected: UUID?
    @State private var editing: BoardCard?
    @State private var linking: UUID?
    @State private var remove: BoardCard?
    @State private var loading = false
    @State private var problem: String?
    @State private var picker = false
    @State private var screen: CGSize = .zero
    @State private var moved: BoardCard?
    private var palette: Palette { library.data.palette(project) }
    private var name: String { library.data.projects.first { $0.id == project }?.name ?? "Loose ideas" }
    private var cards: [BoardCard] { library.data.studio.cards.filter { $0.project == project } }
    private var scale: CGFloat { min(max(zoom*pinch, 0.1), 3) }
    private var focus: BoardCard? { cards.first { $0.id == selected } }

    private func point(_ item: BoardCard, _ size: CGSize) -> CGPoint {
        CGPoint(x: size.width/2 + (item.x-center.x)*scale + pan.width,
                y: size.height/2 + (item.y-center.y)*scale + pan.height)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                background.contentShape(Rectangle())
                    .onTapGesture { selected = nil; linking = nil }
                    .gesture(DragGesture(minimumDistance: 4).updating($pan) { value, state, _ in
                        state = value.translation
                    }.onEnded { v in
                        center.x -= v.translation.width / zoom
                        center.y -= v.translation.height / zoom
                    })
                if cards.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "square.on.square.dashed").font(.system(size: 44)).foregroundStyle(palette.ink)
                        Text("Start a moodboard").font(.title2.bold())
                        Text("Pin a photo, lyric or recording.\nDrag to arrange and pinch to zoom.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.padding().allowsHitTesting(false)
                }
                ForEach(cards) { item in
                    pin(item, size: geo.size)
                }
                if loading { ProgressView().padding().background(.ultraThinMaterial, in: Circle()) }
            }
            .clipped().contentShape(Rectangle())
            .simultaneousGesture(MagnifyGesture().updating($pinch) { v, state, _ in
                state = v.magnification
            }.onEnded { v in zoom = min(max(zoom*v.magnification, 0.1), 3) })
            .onChange(of: geo.size, initial: true) { _, size in
                guard size.width > 150, size.height > 150 else { return }
                screen = size
                fit(using: size)
            }
        }
        #if SCREEN_CHECK
        .onAppear {
            if ProcessInfo.processInfo.environment["TAKEROOM_SCREEN"] == "photo" {
                selected = cards.first(where: { $0.kind == .photo })?.id
            }
        }
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) { controls }
        .background(palette.backdrop.ignoresSafeArea())
        .tint(palette.ink)
        .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Fit board", systemImage: "viewfinder") { withAnimation(.smooth) { fit() } }
            }
        }
        .photosPicker(isPresented: $picker, selection: $photos, maxSelectionCount: 12, matching: .images)
        .onChange(of: photos) { _, selection in if !selection.isEmpty { importPhotos(selection) } }
        .sheet(item: $editing) { item in CardEditor(item: item, ink: palette.ink) }
        .confirmationDialog("Remove pin from this board?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                            titleVisibility: .visible, presenting: remove) { card in
            Button("Remove pin", role: .destructive) {
                library.change { $0.studio.removeCard(card.id) }
                selected = nil
            }
        }
        .alert("Import issue", isPresented: Binding(get: { problem != nil }, set: { _ in problem = nil })) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
    }

    private var background: some View {
        Canvas { context, size in
            let step = max(14, 25 * scale)
            let start = point(BoardCard(kind: .note), size)
            let x = start.x.truncatingRemainder(dividingBy: step)
            let y = start.y.truncatingRemainder(dividingBy: step)
            var dots = Path()
            for px in stride(from: x, to: size.width, by: step) {
                for py in stride(from: y, to: size.height, by: step) {
                    dots.addEllipse(in: CGRect(x: px, y: py, width: 1.6, height: 1.6))
                }
            }
            context.fill(dots, with: .color(.white.opacity(0.17)))
            let items = cards.map { item in moved.flatMap { $0.id == item.id ? $0 : nil } ?? item }
            for item in items {
                for other in item.connections {
                    guard let end = items.first(where: { $0.id == other }) else { continue }
                    var line = Path()
                    line.move(to: point(item, size))
                    line.addLine(to: point(end, size))
                    context.stroke(line, with: .color(palette.ink.opacity(0.8)), style: StrokeStyle(lineWidth: 2, dash: [6,4]))
                }
            }
        }
        .background(palette.backdrop.opacity(0.32))
        .background(Color(white: 0.052))
    }

    private func pin(_ item: BoardCard, size: CGSize) -> some View {
        let shown = moved.flatMap { $0.id == item.id ? $0 : nil } ?? item
        return PinFace(card: shown)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected == item.id ? palette.ink : .clear, lineWidth: 3))
            .shadow(color: .black.opacity(0.4), radius: 8, y: 5)
            .scaleEffect(item.scale * scale)
            .rotationEffect(.degrees(item.angle))
            .position(point(shown, size))
            .zIndex(moved?.id == item.id ? 2 : 0)
            .onTapGesture {
                if let from = linking, from != item.id {
                    library.change { $0.studio.connect(from, item.id) }
                    linking = nil
                    selected = nil
                } else { selected = item.id }
            }
            .gesture(DragGesture(minimumDistance: 5, coordinateSpace: .global).onChanged { v in
                var next = item
                next.x += v.translation.width / scale
                next.y += v.translation.height / scale
                moved = next
                selected = item.id
            }.onEnded { _ in
                if let moved { library.change { $0.studio.place(moved) } }
                moved = nil
            })
    }

    private var controls: some View {
        VStack(spacing: 8) {
            if linking != nil {
                HStack { Text("Tap another pin to link or unlink").font(.footnote); Spacer(); Button("Cancel") { linking = nil } }.padding(.horizontal, 12)
            } else if let card = focus {
                HStack(spacing: 0) {
                    Button("Edit", systemImage: "slider.horizontal.3") { editing = card }
                    if card.kind == .photo {
                        Button("Pin photo colors", systemImage: "paintpalette.fill") {
                            let colors = Palette.sample(card.photo)
                            if !colors.isEmpty {
                                editing = BoardCard(project: project, kind: .palette, x: card.x+60, y: card.y+110, swatches: colors)
                            }
                        }
                    }
                    if card.kind == .link, let url = URL(string: card.link), ["http","https"].contains(url.scheme?.lowercased() ?? "") {
                        Link(destination: url) { Image(systemName: "safari") }.accessibilityLabel("Open reference")
                    }
                    if let song = library.data.tracks.first(where: { $0.id == card.track }) {
                        Button("Play or pause", systemImage: "playpause.fill") {
                            if library.player.current?.id == song.id { library.player.toggle() }
                            else { library.player.play(song, in: [song], catalog: library.data) }
                        }
                    }
                    Button("Connect", systemImage: "link") { linking = card.id }.disabled(cards.count < 2)
                    Button("Bring to front", systemImage: "square.3.layers.3d.top.filled") { library.change { $0.studio.place(card) } }
                    Button("Remove", systemImage: "trash", role: .destructive) { remove = card }
                    Button("Deselect", systemImage: "xmark.circle.fill") { selected = nil }
                }.labelStyle(.iconOnly).buttonStyle(BoardToolStyle())
            } else {
                HStack(spacing: 0) {
                    Button("Photos", systemImage: "photo.on.rectangle") { picker = true }
                    Button("Sticky note", systemImage: "note.text.badge.plus") { create(.note) }
                    Button("Drawing", systemImage: "pencil.tip") { create(.drawing) }
                    Button("Track", systemImage: "waveform") { create(.track) }.disabled(library.data.tracks.isEmpty)
                    Button("Web link", systemImage: "link") { create(.link) }
                    Button("Colors", systemImage: "paintpalette") { create(.palette) }
                }.labelStyle(.iconOnly).buttonStyle(BoardToolStyle())
            }
        }.font(.title3).frame(minHeight: 44).padding(.horizontal, 10).padding(.vertical, 6)
        .glassBar().padding(.horizontal, 12).padding(.bottom, 8)
    }

    private func create(_ kind: BoardCard.Kind) {
        var card = BoardCard(project: project, kind: kind, x: center.x, y: center.y)
        for _ in 0..<4 {
            guard cards.contains(where: { abs($0.x-card.x) < 28 && abs($0.y-card.y) < 28 }) else { break }
            card.x += 32
            card.y += 32
        }
        if kind == .palette {
            card.swatches = Palette.sample(library.data.artwork(for: project))
            if card.swatches.isEmpty { card.swatches = [palette.source,0xF5D79C,0x68647D] }
        }
        if kind == .track {
            card.track = (library.data.tracks.first { $0.project == project } ?? library.data.tracks.first)?.id
        }
        editing = card
    }

    private func fit(using size: CGSize? = nil) {
        let viewport = size ?? screen
        guard viewport.width > 150, viewport.height > 150 else { return }
        guard !cards.isEmpty else { center = .zero; zoom = 1; return }
        var bounds = CGRect.null
        for item in cards {
            let theta = item.angle * .pi / 180
            let halfHeight: Double
            switch item.kind {
            case .palette, .link, .track: halfHeight = 95
            case .note: halfHeight = 125
            default: halfHeight = 170
            }
            let w = item.scale * (92*abs(cos(theta)) + halfHeight*abs(sin(theta)))
            let h = item.scale * (92*abs(sin(theta)) + halfHeight*abs(cos(theta)))
            bounds = bounds.union(CGRect(x: item.x-w, y: item.y-h, width: 2*w, height: 2*h))
        }
        center = CGPoint(x: bounds.midX, y: bounds.midY)
        zoom = min(1.2, max(0.1, min((viewport.width-32)/bounds.width, (viewport.height-32)/bounds.height)))
    }

    private func importPhotos(_ selection: [PhotosPickerItem]) {
        loading = true
        Task {
            defer { loading = false; photos = [] }
            var batch: [BoardCard] = []
            do {
                for photo in selection {
                    guard let bytes = try await photo.loadTransferable(type: Data.self) else { throw Storage.Issue.picture }
                    let file = try Storage.saveImage(bytes, square: false)
                    let column = batch.count % 3, row = batch.count / 3
                    let x = center.x + Double(column)*195, y = center.y + Double(row)*245
                    batch.append(BoardCard(project: project, kind: .photo, x: x, y: y, photo: file))
                }
                var next = library.data
                next.studio.cards.append(contentsOf: batch)
                try library.commit(next)
                withAnimation(.smooth) { fit() }
            } catch {
                for file in batch.compactMap(\.photo) { Storage.discard(file) }
                problem = error.localizedDescription
            }
        }
    }
}

private struct PinFace: View {
    @EnvironmentObject private var library: Library
    let card: BoardCard
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch card.kind {
            case .photo:
                if let photo = Storage.image(card.photo) {
                    Image(uiImage: photo).resizable().scaledToFit().frame(maxWidth: 168, maxHeight: 205)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            case .drawing:
                if let file = card.drawing, let data = try? Data(contentsOf: Storage.url(file)),
                   let ink = try? PKDrawing(data: data), !ink.bounds.isEmpty {
                    Image(uiImage: ink.image(from: ink.bounds.insetBy(dx: -6, dy: -6), scale: 1.5))
                        .resizable().scaledToFit().frame(maxWidth: 168, maxHeight: 185)
                }
            case .note: Image(systemName: "quote.opening").font(.title3)
            case .palette:
                HStack(spacing: 0) {
                    ForEach(card.swatches.indices, id: \.self) { i in Color(rgb: card.swatches[i]) }
                }.frame(height: 76).clipShape(RoundedRectangle(cornerRadius: 6))
            case .link:
                Label(URL(string: card.link)?.host ?? card.link, systemImage: "link").font(.caption).lineLimit(1)
            case .track:
                if let song = library.data.tracks.first(where: { $0.id == card.track }) {
                    Cover(file: library.data.cover(song), size: 48)
                    Label(song.name, systemImage: "waveform").font(.headline).lineLimit(2)
                }
            }
            if !card.text.isEmpty { Text(card.text).font(.callout.weight(.medium)).lineLimit(8) }
        }
        .frame(width: 164, alignment: .leading).padding(10)
        .foregroundStyle(card.kind == .note ? Color.black : Color.white)
        .background(card.kind == .note ? Color(rgb: card.color) : Color(white: 0.16), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }
}

private struct SketchPad: UIViewRepresentable {
    let canvas: PKCanvasView
    let erase: Bool
    let color: Color
    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.backgroundColor = UIColor(white: 0.13, alpha: 1)
        canvas.overrideUserInterfaceStyle = .dark
        canvas.isScrollEnabled = false
        return canvas
    }
    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if erase { uiView.tool = PKEraserTool(.vector) }
        else { uiView.tool = PKInkingTool(.pen, color: UIColor(color), width: 4) }
    }
}

private struct CardEditor: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State var item: BoardCard
    let ink: Color
    @State private var canvas = PKCanvasView()
    @State private var pen = Color.orange
    @State private var erase = false
    @State private var problem: String?
    var body: some View {
        NavigationStack {
            Form {
                if item.kind == .drawing {
                    Section {
                        SketchPad(canvas: canvas, erase: erase, color: pen).frame(height: 285)
                        HStack {
                            ColorPicker("Pen", selection: $pen, supportsOpacity: false)
                            Button(erase ? "Draw" : "Eraser") { erase.toggle() }.buttonStyle(.bordered)
                            Button("Undo") { canvas.undoManager?.undo() }.buttonStyle(.borderless)
                        }
                    }
                }
                Section {
                    if item.kind == .track {
                        Picker("Track", selection: $item.track) {
                            ForEach(library.data.tracks) { song in
                                Text([song.name,song.version].filter { !$0.isEmpty }.joined(separator: " · ")).tag(Optional(song.id))
                            }
                        }
                    }
                    if item.kind == .link {
                        TextField("https://", text: $item.link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    TextField(item.kind == .note ? "Write an idea or lyric" : "Caption", text: $item.text, axis: .vertical)
                        .lineLimit(2...10)
                    if item.kind == .note {
                        HStack {
                            ForEach([0xFFE0A6,0xF5B6C5,0xDBCBFF,0xA6DDFE,0xADE7BF,0xF9F6EB], id: \.self) { rgb in
                                Button { item.color = rgb } label: {
                                    Circle().fill(Color(rgb: rgb)).overlay {
                                        if item.color == rgb { Image(systemName: "checkmark").foregroundStyle(.black) }
                                    }
                                }.buttonStyle(.borderless).accessibilityLabel(String(format: "Paper color #%06X",rgb))
                            }
                        }
                    }
                    if item.kind == .palette {
                        ForEach(item.swatches.indices, id: \.self) { i in
                            ColorPicker(String(format: "#%06X", item.swatches[i]), selection: Binding(get: {
                                Color(rgb: item.swatches[i])
                            }, set: { item.swatches[i] = $0.packed }), supportsOpacity: false)
                        }
                        if item.swatches.count < 6 { Button("Add color") { item.swatches.append(ink.packed) } }
                        if item.swatches.count > 1 { Button("Remove last color") { item.swatches.removeLast() } }
                    }
                }
                Section("Layout") {
                    LabeledContent("Size", value: "\(Int(item.scale*100))%")
                    Slider(value: $item.scale, in: 0.4...2.6, step: 0.05)
                    LabeledContent("Rotation", value: "\(Int(item.angle))°")
                    Slider(value: $item.angle, in: -180...180, step: 1)
                    Button("Reset size and rotation") { item.scale = 1; item.angle = 0 }
                }
            }
            .navigationTitle("Board pin").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear {
                if let file = item.drawing, let bytes = try? Data(contentsOf: Storage.url(file)), let ink = try? PKDrawing(data: bytes) {
                    canvas.drawing = ink
                }
            }
            .alert("Check your pin", isPresented: Binding(get: { problem != nil }, set: { _ in problem = nil })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
        }.tint(ink)
    }

    private func save() {
        item.text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if item.kind == .note && item.text.isEmpty { problem = "Write a note first."; return }
        if item.kind == .link {
            let raw = item.link.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { problem = "Enter a web address."; return }
            let candidate = raw.contains("://") ? raw : "https://" + raw
            guard let url = URL(string: candidate), ["https","http"].contains(url.scheme?.lowercased() ?? ""),
                  let host = url.host, !host.isEmpty else { problem = "Enter a valid website address."; return }
            item.link = url.absoluteString
        }
        var pending: String?
        do {
            var next = library.data
            var card = item
            if item.kind == .drawing {
                guard !canvas.drawing.strokes.isEmpty else { problem = "Draw something first."; return }
                let file = UUID().uuidString + ".drawing"
                try canvas.drawing.dataRepresentation().write(to: Storage.url(file), options: .atomic)
                pending = file
                card.drawing = file
            }
            next.studio.place(card)
            try library.commit(next)
            dismiss()
        } catch {
            if let pending { Storage.discard(pending) }
            problem = error.localizedDescription
        }
    }
}