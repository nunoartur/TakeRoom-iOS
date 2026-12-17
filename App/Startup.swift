import SwiftUI

struct Opening: View {
    @EnvironmentObject private var library: Library
    @Environment(\.scenePhase) private var phase
    @State private var pending = true

    private var showing: Bool { pending && library.data.studio.showIntro }

    var body: some View {
        // Keep Home mounted so the transition preserves the current tab and navigation.
        Home()
            .allowsHitTesting(!showing)
            .accessibilityHidden(showing)
            .overlay {
                if showing {
                    StartupIntro(color: library.data.palette().ink) { pending = false }
                        .transition(.opacity)
                }
            }
            .onChange(of: phase) { _, next in
                // Inactive alone includes Control Center and system permission prompts.
                if next == .background {
                    pending = !library.player.playing
                } else if next == .active && !library.data.studio.showIntro {
                    pending = false
                }
            }
    }
}

struct StartupIntro: View {
    let color: Color
    let finish: () -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var started: Date?
    @State private var closing = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduce || started == nil || closing)) { clock in
            let time = reduce ? 2.0 : max(0, clock.date.timeIntervalSince(started ?? clock.date))
            let reveal = smooth((time - 0.55) / 0.57)
            let bloom = smooth(time / 0.86)
            ZStack {
                Color(red: 0.044, green: 0.039, blue: 0.047)
                RadialGradient(
                    colors: [color.opacity(0.10 + 0.085 * bloom), color.opacity(0.045), .clear],
                    center: UnitPoint(x: 0.5, y: 0.443), startRadius: 0, endRadius: 250 + 70 * bloom
                )
                VStack(spacing: 10) {
                    waveform(time)
                        .frame(maxWidth: 430).frame(height: 145)
                        .shadow(color: color.opacity(0.32), radius: 16)
                    Text("TakeRoom")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .tracking(-1.6).foregroundStyle(.white)
                        .opacity(reveal).offset(y: 13 * (1 - reveal))
                }
                .offset(y: -14 + 29 * (1 - reveal))
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("TakeRoom")
        .accessibilityHint("Skip intro")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { close() }
        .task(id: phase) {
            // The system can prelaunch the process before the screen is visible.
            guard phase == .active else { started = nil; return }
            started = Date()
            do {
                try await Task.sleep(for: .milliseconds(2200))
                try Task.checkCancellation()
                close()
            } catch { return }
        }
    }

    private func close() {
        guard !closing else { return }
        closing = true
        withAnimation(.easeInOut(duration: reduce ? 0.18 : 0.42)) { finish() }
    }

    private func smooth(_ value: Double) -> Double {
        let u = min(1, max(0, value))
        return u * u * (3 - 2 * u)
    }

    private func waveform(_ time: Double) -> some View {
        // A wide, rippling waveform resolves into the app icon's five slanted strokes.
        Canvas { context, size in
            let heights = [22.0, 57, 98, 49, 25]
            let initialSpacing = min(10.0, Double(size.width) / 39)
            for i in -18...18 {
                let x = Double(i)
                let distance = abs(x)
                let core = distance <= 2
                let rise = smooth((time - 0.06 - distance * 0.013) / 0.28)
                let settle = smooth((time - 0.44 - distance * 0.042) / 0.55)
                if !core && settle >= 1 { continue }
                let beat = 0.5 + 0.5 * sin(time * 11 - distance * 0.93 + x * 0.4)
                let amplitude = (16 + 73 * beat) * exp(-distance * 0.084)
                let wave = 0.5 + rise * amplitude
                let target = core ? heights[i+2] : 0
                let height = wave * (1 - settle) + target * settle
                let thickness = 4.5 + (core ? 10.0 * settle : 0)
                let spread = smooth((time - 0.44) / 0.57)
                let shift = min(2, max(-2, x)) * (22 - initialSpacing) * spread
                let midX = Double(size.width) / 2 + x * initialSpacing + shift
                let tilt = height * 0.09 * settle
                let half = height / 2
                var stroke = Path()
                stroke.move(to: CGPoint(x: midX - tilt, y: size.height/2 + half))
                stroke.addLine(to: CGPoint(x: midX + tilt, y: size.height/2 - half))
                let opacity = core ? 1 : (1 - settle) * (1 - distance/21)
                context.stroke(stroke, with: .color(color.opacity(opacity)),
                               style: StrokeStyle(lineWidth: thickness, lineCap: .round))
            }
        }
    }
}
