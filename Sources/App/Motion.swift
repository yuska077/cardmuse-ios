// SPDX-License-Identifier: GPL-3.0-only
//  Motion kit: entrance, float, shine, tilt, press and confetti effects.
import SwiftUI
import CoreMotion

/// Fades and lifts content in after `delay` the first time it appears.
struct AppearIn: ViewModifier {
    var delay: Double = 0
    var distance: CGFloat = 18
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : distance)
            .blur(radius: shown ? 0 : 6)
            .onAppear {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.85).delay(delay)) { shown = true }
            }
    }
}

/// Slow vertical drift and sway, like a card held in the hand.
struct Floating: ViewModifier {
    var amplitude: CGFloat = 6
    var period: Double = 4
    var phase: Double = 0
    func body(content: Content) -> some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate / period * 2 * .pi + phase
            content
                .offset(y: sin(t) * amplitude)
                .rotation3DEffect(.degrees(sin(t * 0.7) * 4), axis: (x: 1, y: 0.4, z: 0), perspective: 0.6)
        }
    }
}

/// Phone attitude for the card sheen. Runs only while at least one sheen is on screen,
/// at 30 Hz, smoothed; without a gyroscope (Simulator) it simply stays at rest.
final class DeviceTilt: ObservableObject {
    static let shared = DeviceTilt()
    @Published private(set) var x: Double = 0   // -1…1, left/right
    @Published private(set) var y: Double = 0   // -1…1, towards/away
    private let manager = CMMotionManager()
    private var users = 0
    private var rest: (roll: Double, pitch: Double)?

    func attach() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable, !UIAccessibility.isReduceMotionEnabled else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let a = motion?.attitude else { return }
            // Measured from how the phone was held when the sheen appeared, so it starts centred.
            let base = self.rest ?? (a.roll, a.pitch)
            if self.rest == nil { self.rest = base }
            let nx = max(-1, min(1, (a.roll - base.roll) / 0.45))
            let ny = max(-1, min(1, (a.pitch - base.pitch) / 0.45))
            // Light low-pass so the highlight glides instead of jittering.
            let newX = self.x + (nx - self.x) * 0.18, newY = self.y + (ny - self.y) * 0.18
            if abs(newX - self.x) > 0.002 || abs(newY - self.y) > 0.002 { self.x = newX; self.y = newY }
        }
    }

    func detach() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        rest = nil
    }
}

/// A soft glare that slides across the card as the phone tilts, like light on a real card.
/// At rest it is a quiet highlight in the upper corner; it never sweeps on its own.
struct Shine: ViewModifier {
    var period: Double = 0 // kept for call-site compatibility; the sheen follows the phone, not a timer
    func body(content: Content) -> some View {
        content.overlay { SheenLayer().mask(content).allowsHitTesting(false) }
    }
}

private struct SheenLayer: View {
    @ObservedObject private var tilt = DeviceTilt.shared
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                // Broad, faint diagonal glare.
                LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: .white.opacity(0.16), location: 0.45),
                    .init(color: .white.opacity(0.05), location: 0.6),
                    .init(color: .white.opacity(0), location: 1),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: w * 1.6, height: h * 1.6)
                .offset(x: CGFloat(tilt.x) * w * 0.35 - w * 0.12, y: CGFloat(tilt.y) * h * 0.35 - h * 0.12)
                // Small specular spot that follows the tilt a little further.
                RadialGradient(colors: [.white.opacity(0.22), .white.opacity(0)], center: .center, startRadius: 0, endRadius: w * 0.38)
                    .frame(width: w * 0.8, height: w * 0.8)
                    .offset(x: CGFloat(tilt.x) * w * 0.45 - w * 0.22, y: CGFloat(tilt.y) * h * 0.45 - h * 0.28)
            }
            .frame(width: w, height: h)
            .blendMode(.softLight)
        }
        .onAppear { DeviceTilt.shared.attach() }
        .onDisappear { DeviceTilt.shared.detach() }
    }
}

/// Tilts the content toward the finger while it is dragged, springs back after.
struct Tilt: ViewModifier {
    @State private var drag: CGSize = .zero
    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(Double(-drag.height / 12)), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(Double(drag.width / 12)), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .simultaneousGesture(DragGesture(minimumDistance: 4)
                .onChanged { value in
                    withAnimation(.interactiveSpring()) {
                        drag = CGSize(width: max(-90, min(90, value.translation.width)),
                                      height: max(-60, min(60, value.translation.height)))
                    }
                }
                .onEnded { _ in withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { drag = .zero } })
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    func appearIn(delay: Double = 0, distance: CGFloat = 18) -> some View { modifier(AppearIn(delay: delay, distance: distance)) }
    func floating(amplitude: CGFloat = 6, period: Double = 4, phase: Double = 0) -> some View {
        modifier(Floating(amplitude: amplitude, period: period, phase: phase))
    }
    func shine(period: Double = 3.6) -> some View { modifier(Shine(period: period)) }
    func tilt() -> some View { modifier(Tilt()) }
}

/// One-shot confetti burst in brand colours.
struct ConfettiBurst: View {
    var count = 70
    @State private var start = Date()
    private struct Piece { let angle: Double; let speed: Double; let spin: Double; let color: Color; let size: CGSize }
    @State private var pieces: [Piece] = []

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSince(start)
                guard t < 3.2 else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.35)
                for p in pieces {
                    let x = origin.x + cos(p.angle) * p.speed * t
                    let y = origin.y + sin(p.angle) * p.speed * t + 520 * t * t
                    var piece = ctx
                    piece.opacity = max(0, 1 - t / 3.2)
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(p.spin * t))
                    piece.fill(Path(CGRect(origin: CGPoint(x: -p.size.width / 2, y: -p.size.height / 2), size: p.size)),
                               with: .color(p.color))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            start = Date()
            let colors = [CardMuseBrand.accent, CardMuseBrand.accentHover, CardMuseBrand.ink, Color(hex: 0xFFC9B8), Color(hex: 0xF5DDB2)]
            pieces = (0..<count).map { _ in
                Piece(angle: .random(in: -.pi * 0.95 ... -.pi * 0.05), speed: .random(in: 260...620),
                      spin: .random(in: -9...9), color: colors.randomElement()!,
                      size: CGSize(width: .random(in: 6...11), height: .random(in: 3...6)))
            }
        }
    }
}
