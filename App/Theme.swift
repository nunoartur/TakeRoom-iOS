import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red: Double((rgb >> 16) & 255)/255, green: Double((rgb >> 8) & 255)/255, blue: Double(rgb & 255)/255)
    }
    var packed: Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0xFF7146 }
        func byte(_ value: CGFloat) -> Int { Int(min(255, max(0, (value*255).rounded()))) }
        return byte(r)*65536 + byte(g)*256 + byte(b)
    }
}

struct Palette: Equatable {
    let source: Int
    let companion: Int
    static let presets = [0xFF7146, 0xF9689E, 0xB18BFF, 0x69AAFF, 0x63D5CE, 0xBBEA65, 0xF8BF55, 0xDDDFE4]
    private static let cache = NSCache<NSString, NSArray>()

    static func sample(_ file: String?) -> [Int] {
        guard let file else { return [] }
        if let result = cache.object(forKey: file as NSString) as? [Int] { return result }
        guard let image = Storage.image(file)?.cgImage else { return [] }
        let side = 48
        var rgba = [UInt8](repeating: 0, count: side*side*4)
        rgba.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side*4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        let values = ArtworkSamples.dominant(rgba)
        cache.setObject(values as NSArray, forKey: file as NSString)
        return values
    }

    init(_ choice: ThemeChoice, art: String?) {
        let options = choice.automatic ? Self.sample(art) : []
        source = options.first ?? choice.accent
        companion = options.dropFirst().first ?? source
    }
    // Preserve the actual sampled color in the background. Lift dark colors for controls.
    var ink: Color {
        let parts = [(source >> 16) & 255, (source >> 8) & 255, source & 255].map { Double($0)/255 }
        let brightness = parts[0]*0.26 + parts[1]*0.61 + parts[2]*0.13
        let lift = max(0, (0.62 - brightness) / max(0.01, 1-brightness))
        let c = parts.map { $0 + (1-$0)*lift }
        return Color(red: c[0], green: c[1], blue: c[2])
    }
    var backdrop: LinearGradient {
        LinearGradient(colors: [Color(rgb: source).opacity(0.38), Color(rgb: companion).opacity(0.12), .clear],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension Catalog {
    func palette(_ id: UUID? = nil) -> Palette {
        Palette(theme(for: id), art: artwork(for: id))
    }
}

struct ThemeSheet: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    var scope: UUID?
    @State private var draft = ThemeChoice()
    @State private var intro = true
    @State private var problem: String?
    private var art: String? { library.data.artwork(for: scope) }
    private var palette: Palette { Palette(draft, art: art) }
    private var samples: [Int] { Palette.sample(art) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 16) {
                        Cover(file: art, size: 92)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(scope == nil ? "TakeRoom" : "Artwork palette").font(.title3.bold())
                            Text(draft.automatic ? "Match artwork" : "Custom color").font(.subheadline).foregroundStyle(palette.ink)
                            HStack(spacing: 3) {
                                ForEach(0..<24, id: \.self) { i in
                                    Capsule().fill(i < 12 ? palette.ink : Color.white.opacity(0.3))
                                        .frame(width: 3, height: CGFloat(5+(i*29)%20))
                                }
                            }.frame(height: 27)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(18).background(palette.backdrop, in: RoundedRectangle(cornerRadius: 22))
                    .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 22))
                    VStack(alignment: .leading, spacing: 7) {
                        Toggle("Match artwork automatically", isOn: $draft.automatic).font(.headline)
                        Text("Use colors from the cover when opening a project or track. The manual color is used when there’s no artwork.")
                            .foregroundStyle(.secondary).font(.subheadline)
                    }
                    if !samples.isEmpty { swatches("From the artwork", samples) }
                    swatches("Presets", Palette.presets)
                    ColorPicker("Custom color", selection: Binding(get: { Color(rgb: draft.accent) }, set: {
                        draft.accent = $0.packed
                        draft.automatic = false
                    }), supportsOpacity: false)
                    Divider()
                    if scope == nil {
                        Toggle("Animate on startup", isOn: $intro)
                        Text("Projects and tracks can override these settings.").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Button("Use inherited palette") { save(reset: true) }
                        Text("A track inherits its project’s settings. A project inherits your app settings.").font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(22)
            }
            .navigationTitle(scope == nil ? "Appearance" : "Palette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(reset: false) } }
            }
            .alert("Couldn’t save", isPresented: Binding(get: { problem != nil }, set: { _ in problem = nil })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
        }
        .tint(palette.ink)
        .onAppear { draft = library.data.theme(for: scope); intro = library.data.studio.showIntro }
    }

    private func swatches(_ heading: String, _ colors: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(heading).font(.subheadline.bold()).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], alignment: .leading) {
                ForEach(colors, id: \.self) { color in
                    Button { draft = ThemeChoice(automatic: false, accent: color) } label: {
                        Circle().fill(Color(rgb: color)).frame(width: 34, height: 34)
                            .overlay(Circle().stroke(.white.opacity(0.22)))
                            .padding(4).overlay(Circle().stroke(!draft.automatic && draft.accent == color ? Color.white : .clear, lineWidth: 2))
                    }.accessibilityLabel(String(format: "Color #%06X", color))
                }
            }
        }
    }

    private func save(reset: Bool) {
        var next = library.data
        if let scope { next.studio.overrides[scope] = reset ? nil : draft }
        else { next.studio.theme = draft; next.studio.showIntro = intro }
        do { try library.commit(next); dismiss() } catch { problem = error.localizedDescription }
    }
}

struct Opening: View {
    @EnvironmentObject private var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var revealed = false
    @State private var finished = false
    private var show: Bool { library.data.studio.showIntro && !reduce && !finished }
    var body: some View {
        ZStack {
            Home().opacity(show ? 0 : 1).scaleEffect(show ? 0.975 : 1).accessibilityHidden(show)
            if show {
                let tones = library.data.palette()
                ZStack {
                    Color(white: 0.035).ignoresSafeArea()
                    RadialGradient(colors: [tones.ink.opacity(0.15), .clear], center: .center, startRadius: 0, endRadius: 220)
                    VStack(spacing: 22) {
                        HStack(spacing: 6) {
                            ForEach(0..<5, id: \.self) { i in
                                Capsule().fill(tones.ink).frame(width: 8, height: revealed ? [14,34,58,32,17][i] : 8)
                                    .animation(.spring(duration: 0.45, bounce: 0.32).delay(Double(i)*0.045), value: revealed)
                            }
                        }.frame(height: 60).rotationEffect(.degrees(9))
                        Text("TakeRoom").font(.system(size: 32, weight: .bold, design: .rounded)).tracking(-1)
                            .opacity(revealed ? 1 : 0).offset(y: revealed ? 0 : 10)
                    }
                }.transition(.opacity).onTapGesture { withAnimation(.easeOut(duration: 0.2)) { finished = true } }
            }
        }
        .task {
            guard show else { finished = true; return }
            withAnimation(.easeOut(duration: 0.42)) { revealed = true }
            try? await Task.sleep(for: .milliseconds(850))
            withAnimation(.easeInOut(duration: 0.4)) { finished = true }
        }
    }
}

struct ArtView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    let title: String
    @State private var picking = false
    private var palette: Palette { library.data.palette(id) }
    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let side = min(geo.size.width-40, geo.size.height*0.63)
                VStack(spacing: 26) {
                    Spacer()
                    Cover(file: library.data.artwork(for: id), size: max(44, side))
                        .shadow(color: .black.opacity(0.4), radius: 24, y: 15)
                    HStack(spacing: 8) {
                        ForEach(Palette.sample(library.data.artwork(for: id)), id: \.self) { rgb in
                            Circle().fill(Color(rgb: rgb)).frame(width: 32, height: 32).overlay(Circle().stroke(.white.opacity(0.2)))
                        }
                    }
                    Button("Choose palette", systemImage: "paintpalette") { picking = true }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    Spacer()
                }.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.backdrop.ignoresSafeArea())
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(palette.ink)
        .sheet(isPresented: $picking) { ThemeSheet(scope: id) }
    }
}