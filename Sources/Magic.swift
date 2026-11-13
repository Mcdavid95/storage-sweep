import SwiftUI

// MARK: - Spells & mana

enum Spell: Int, CaseIterable, Identifiable {
    case reveal, sense, teleport, fireball, recall

    var id: Int { rawValue }
    var key: String { "\(rawValue + 1)" }
    var emoji: String { Theme.current.spell(self).emoji }
    var name: String { Theme.current.spell(self).name }
    var cost: Int { [2, 1, 1, 3, 1][rawValue] }
    var detail: String { Theme.current.spell(self).detail }
    var sound: Sound.Sfx { [.reveal, .sense, .teleport, .fireball, .recall][rawValue] }
}

@MainActor
final class Magic: ObservableObject {
    static let maxMana = 5.0
    static let regenSeconds = 20.0     // one mana per 20 s

    @Published private(set) var mana: Double
    @Published private(set) var casts: Int
    private var timer: Timer?
    private let d = UserDefaults.standard

    init() {
        let saved = d.object(forKey: "mana") as? Double ?? Self.maxMana
        let since = Date().timeIntervalSince(d.object(forKey: "manaAt") as? Date ?? Date())
        mana = min(Self.maxMana, saved + since / Self.regenSeconds)
        casts = d.integer(forKey: "casts")
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.regen() }
        }
    }

    func canCast(_ s: Spell) -> Bool { mana >= Double(s.cost) }

    func spend(_ s: Spell) {
        mana -= Double(s.cost)
        casts += 1
        save()
    }

    func gain(_ amount: Double) {
        mana = min(Self.maxMana, mana + amount)
        save()
    }

    private func regen() {
        guard mana < Self.maxMana else { return }
        mana = min(Self.maxMana, mana + 1 / Self.regenSeconds)
        if Int(mana * 20) % 20 == 0 { save() }
    }

    private func save() {
        d.set(mana, forKey: "mana")
        d.set(Date(), forKey: "manaAt")
        d.set(casts, forKey: "casts")
    }
}

// MARK: - Spell effects (drawn in world coordinates)

struct SpellFX: Identifiable {
    enum Kind { case ring, swirl, trail, fire }
    let id = UUID()
    let kind: Kind
    let points: [CGPoint]
    let duration: Double
    let start = Date()
}

struct SpellFXLayer: View {
    @ObservedObject var player: Player

    var body: some View {
        if !player.effects.isEmpty {
            TimelineView(.animation) { tl in
                Canvas { ctx, _ in
                    for fx in player.effects {
                        let t = min(1, tl.date.timeIntervalSince(fx.start) / fx.duration)
                        draw(fx, t: t, now: tl.date, in: ctx)
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func draw(_ fx: SpellFX, t: Double, now: Date, in ctx: GraphicsContext) {
        let theme = Theme.current
        let gold = theme.trail, violet = theme.accent
        switch fx.kind {
        case .ring:
            guard let c = fx.points.first else { return }
            let r = t * 1100
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                       with: .color(violet.opacity(1 - t)), lineWidth: 10 * (1 - t) + 1)
            for i in 0..<36 {
                let a = Double(i) / 36 * 2 * .pi + t * 2
                let rr = r * (0.75 + 0.25 * sin(Double(i) * 1.7))
                ctx.draw(Text("✦").font(.system(size: 14)).foregroundStyle(gold.opacity(1 - t)),
                         at: CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr))
            }
        case .swirl:
            for c in fx.points {
                var spiral = Path()
                for k in 0..<60 {
                    let a = Double(k) / 60 * 4 * .pi + t * 10
                    let rr = (1 - t) * 40 * Double(k) / 60 + 4
                    let p = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                    if k == 0 { spiral.move(to: p) } else { spiral.addLine(to: p) }
                }
                ctx.stroke(spiral, with: .color(gold.opacity(1 - t)), lineWidth: 3)
                ctx.stroke(spiral.applying(CGAffineTransform(translationX: -c.x, y: -c.y)
                    .concatenating(CGAffineTransform(rotationAngle: .pi))
                    .concatenating(CGAffineTransform(translationX: c.x, y: c.y))),
                           with: .color(violet.opacity(1 - t)), lineWidth: 3)
            }
        case .trail:
            guard fx.points.count == 2, let target = fx.points.last else { return }
            let from = player.point
            var path = Path()
            path.move(to: from)
            let mid = CGPoint(x: (from.x + target.x) / 2, y: min(from.y, target.y) - 60)
            path.addQuadCurve(to: target, control: mid)
            let fade = t > 0.85 ? (1 - t) / 0.15 : 1
            ctx.drawLayer { l in
                l.addFilter(.shadow(color: gold, radius: 6))
                l.stroke(path, with: .color(gold.opacity(fade)),
                         style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 12],
                                            dashPhase: -now.timeIntervalSinceReferenceDate * 40))
            }
            let pulse = 24 + 10 * sin(now.timeIntervalSinceReferenceDate * 6)
            ctx.stroke(Path(ellipseIn: CGRect(x: target.x - pulse, y: target.y - pulse, width: pulse * 2, height: pulse * 2)),
                       with: .color(gold.opacity(0.8 * fade)), lineWidth: 3)
        case .fire:
            for (i, c) in fx.points.enumerated() {
                let local = max(0, min(1, (t - Double(i % 6) * 0.04) * 1.2))
                let glow = 60 * local
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - glow, y: c.y - glow, width: glow * 2, height: glow * 2)),
                         with: .color(theme.fireGlow.opacity(0.45 * (1 - local))))
                for k in 0..<5 {
                    let a = Double(k) / 5 * 2 * .pi
                    let p = CGPoint(x: c.x + cos(a) * 26 * local, y: c.y + sin(a) * 14 * local - 40 * local)
                    ctx.drawLayer { l in
                        l.opacity = 1 - local
                        l.draw(Text(theme.fireGlyph).font(.system(size: 18 + 18 * local)), at: p)
                    }
                }
            }
        }
    }
}

// MARK: - Ambient (per theme): fireflies or pollen, snowfall, cherry petals, rising data

struct AmbientLayer: View {
    let theme: Theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private let motes: [(x: Double, y: Double, phase: Double, speed: Double)] = (0..<26).map { i in
        let h = Double((i * 7919) % 1000) / 1000
        return (Double((i * 104_729) % 1000) / 1000, h, Double(i) * 1.37, 0.5 + Double(i % 5) * 0.15)
    }

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    if theme != .futuristic { clouds(ctx, size, t) }
                    switch theme.ambient {
                    case .fireflies: fireflies(ctx, size, t)
                    case .snow: snow(ctx, size, t)
                    case .petals: petals(ctx, size, t)
                    case .data: data(ctx, size, t)
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func clouds(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for k in 0..<2 {
            let w = size.width * 0.5, h = size.height * 0.35
            let x = (t * (6 + Double(k) * 3) + Double(k) * 600).truncatingRemainder(dividingBy: size.width + w) - w
            let y = size.height * (0.2 + 0.45 * Double(k))
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 40))
                l.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)),
                       with: .color(.black.opacity(scheme == .dark ? 0.12 : 0.07)))
            }
        }
    }

    private func fireflies(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        let color = scheme == .dark ? Color(red: 1, green: 0.9, blue: 0.45) : Color.white
        for m in motes {
            let x = m.x * size.width + sin(t * 0.3 * m.speed + m.phase) * 40
            let y = m.y * size.height + cos(t * 0.23 * m.speed + m.phase) * 30
            let glow = (sin(t * 2 * m.speed + m.phase) + 1) / 2
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 2))
                l.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)),
                       with: .color(color.opacity(0.25 + 0.6 * glow)))
            }
        }
    }

    /// Snow drifting down and sideways.
    private func snow(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for m in motes {
            let fall = (m.y * size.height + t * 22 * m.speed).truncatingRemainder(dividingBy: size.height + 20) - 10
            let x = m.x * size.width + sin(t * 0.6 * m.speed + m.phase) * 18
            let r = 1.5 + m.speed * 1.6
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: fall - r, width: r * 2, height: r * 2)),
                     with: .color(.white.opacity(0.75)))
        }
    }

    /// Cherry petals tumbling diagonally.
    private func petals(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for m in motes {
            let drift = t * 26 * m.speed
            let x = (m.x * size.width + drift).truncatingRemainder(dividingBy: size.width + 30) - 15
            let y = (m.y * size.height + drift * 0.6).truncatingRemainder(dividingBy: size.height + 30) - 15
            var c = ctx
            c.translateBy(x: x, y: y)
            c.rotate(by: .radians(t * m.speed + m.phase))
            c.fill(Path(ellipseIn: CGRect(x: -4, y: -2.2, width: 8, height: 4.4)),
                   with: .color(Color(red: 1, green: 0.72, blue: 0.84).opacity(0.85)))
        }
    }

    /// Data bits rising, plus a slow scan line.
    private func data(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        let neon = theme.accent
        for m in motes {
            let rise = (m.y * size.height - t * 30 * m.speed).truncatingRemainder(dividingBy: size.height + 20)
            let y = rise < 0 ? rise + size.height + 20 : rise
            let x = (m.x * size.width / 16).rounded() * 16
            let blink = (sin(t * 3 * m.speed + m.phase) + 1) / 2
            ctx.fill(Path(CGRect(x: x, y: y, width: 3, height: 6)), with: .color(neon.opacity(0.2 + 0.5 * blink)))
        }
        let scan = (t * 40).truncatingRemainder(dividingBy: size.height + 60) - 30
        ctx.fill(Path(CGRect(x: 0, y: scan, width: size.width, height: 2)), with: .color(neon.opacity(0.18)))
    }
}

// MARK: - Spell bar

struct SpellBar: View {
    @EnvironmentObject var magic: Magic
    @EnvironmentObject var game: Game          // redraws when the theme renames the spells
    let cast: (Spell) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ManaOrbs()
            ForEach(Spell.allCases) { spell in
                let ready = magic.canCast(spell)
                Button { cast(spell) } label: {
                    VStack(spacing: 1) {
                        Text(spell.emoji).font(.system(size: 20))
                        Text(String(repeating: "•", count: spell.cost))
                            .font(.system(size: 9, weight: .heavy)).foregroundStyle(Color.mana)
                    }
                    .frame(width: 40, height: 40)
                    .overlay(alignment: .topLeading) {
                        Text(spell.key).font(.system(size: 9, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color.inkSecondary).padding(3)
                    }
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.track.opacity(0.6)))
                    .opacity(ready ? 1 : 0.4)
                }
                .buttonStyle(.plain)
                .help("\(spell.name) (\(spell.key)) · \(spell.cost) mana\n\(spell.detail)")
                .accessibilityLabel("\(spell.name), costs \(spell.cost) mana")
            }
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct ManaOrbs: View {
    @EnvironmentObject var magic: Magic

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<Int(Magic.maxMana), id: \.self) { i in
                let fill = min(1, max(0, magic.mana - Double(i)))
                ZStack(alignment: .bottom) {
                    Circle().fill(Color.track)
                    Circle().fill(Color.mana).mask(alignment: .bottom) {
                        Rectangle().frame(height: 12 * fill)
                    }
                }
                .frame(width: 12, height: 12)
                .overlay(Circle().strokeBorder(Color.inkPrimary.opacity(0.15)))
            }
        }
        .help("Mana \(Int(magic.mana))/\(Int(Magic.maxMana)) · refills 1 every \(Int(Magic.regenSeconds)) s and on every slay")
        .accessibilityElement()
        .accessibilityLabel("Mana \(Int(magic.mana)) of \(Int(Magic.maxMana))")
    }
}

extension Color {
    static let mana = dyn(0x2a78d6, 0x5598e7)
}
