import SwiftUI

/// Five monsters per theme, drawn in code on a 100×100 grid (no image files).
enum MonsterKind: Int, CaseIterable {
    case microbe, gremlin, ogre, dragon, titan
}

struct MonsterGlyph: View {
    let kind: MonsterKind
    var size: CGFloat = 32
    var theme: Theme = .current

    var body: some View {
        let theme = theme
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 100, y: sz.height / 100)
            MonsterArt.draw(kind, theme, ctx)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

enum MonsterArt {
    private static let outline = hex(0x1d1a24)

    static func draw(_ kind: MonsterKind, _ theme: Theme, _ ctx: GraphicsContext) {
        switch (theme, kind) {
        case (.fantasy, .microbe): microbe(ctx)
        case (.fantasy, .gremlin): gremlin(ctx)
        case (.fantasy, .ogre): ogre(ctx)
        case (.fantasy, .dragon): dragon(ctx)
        case (.fantasy, .titan): titan(ctx)
        case (.kingdoms, .microbe): crow(ctx)
        case (.kingdoms, .gremlin): goldCloak(ctx)
        case (.kingdoms, .ogre): blackKnight(ctx)
        case (.kingdoms, .dragon): dragon(ctx, body: hex(0x2c2a31), wing: hex(0x8b1e1e), belly: hex(0xc0392b), spikes: hex(0x8a8f99))
        case (.kingdoms, .titan): nightKing(ctx)
        case (.anime, .microbe): denDenMushi(ctx)
        case (.anime, .gremlin): kitsune(ctx)
        case (.anime, .ogre): oni(ctx)
        case (.anime, .dragon): pacifista(ctx)
        case (.anime, .titan): kaiju(ctx)
        case (.futuristic, .microbe): glitch(ctx)
        case (.futuristic, .gremlin): drone(ctx)
        case (.futuristic, .ogre): sentinel(ctx)
        case (.futuristic, .dragon): mech(ctx)
        case (.futuristic, .titan): overmind(ctx)
        }
    }

    // MARK: Monsters

    private static func microbe(_ ctx: GraphicsContext) {
        var cilia = Path()
        for i in 0..<16 {
            let a = Double(i) / 16 * 2 * .pi
            let r2 = i % 2 == 0 ? 40.0 : 35.0
            cilia.move(to: pt(50 + cos(a) * 26, 58 + sin(a) * 26))
            cilia.addLine(to: pt(50 + cos(a) * r2, 58 + sin(a) * r2))
        }
        ctx.stroke(cilia, with: .color(hex(0x128a5e)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        blob(ctx, Path(ellipseIn: rect(23, 31, 54, 54)), hex(0x1baf7a))
        ctx.fill(Path(ellipseIn: rect(32, 38, 15, 8)), with: .color(.white.opacity(0.4)))
        blob(ctx, Path(ellipseIn: rect(38, 44, 24, 24)), .white)
        ctx.fill(Path(ellipseIn: rect(46, 50, 10, 11)), with: .color(outline))
        ctx.fill(Path(ellipseIn: rect(48, 51, 3, 3)), with: .color(.white))
        var smile = Path()
        smile.move(to: pt(42, 74))
        smile.addQuadCurve(to: pt(58, 74), control: pt(50, 80))
        ctx.stroke(smile, with: .color(outline), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private static func gremlin(_ ctx: GraphicsContext) {
        blob(ctx, poly([(32, 48), (6, 18), (46, 36)]), hex(0x6a52c4))
        blob(ctx, poly([(68, 48), (94, 18), (54, 36)]), hex(0x6a52c4))
        ctx.fill(poly([(30, 43), (15, 26), (40, 37)]), with: .color(hex(0xe87ba4)))
        ctx.fill(poly([(70, 43), (85, 26), (60, 37)]), with: .color(hex(0xe87ba4)))
        blob(ctx, Path(ellipseIn: rect(21, 30, 58, 56)), hex(0x7b61d6))
        ctx.fill(Path(ellipseIn: rect(35, 60, 30, 22)), with: .color(hex(0x9a85e6)))
        for x in [32.0, 55] {
            blob(ctx, Path(ellipseIn: rect(x, 43, 14, 14)), hex(0xffd34d))
            ctx.fill(Path(roundedRect: rect(x + 5.5, 45, 3, 10), cornerRadius: 1.5), with: .color(outline))
        }
        var grin = Path()
        grin.move(to: pt(35, 66))
        grin.addQuadCurve(to: pt(65, 66), control: pt(50, 82))
        grin.closeSubpath()
        blob(ctx, grin, .white)
        var teeth = Path()
        for x in [42.0, 50, 58] { teeth.move(to: pt(x, 66)); teeth.addLine(to: pt(x, 72)) }
        ctx.stroke(teeth, with: .color(outline), lineWidth: 1.5)
    }

    private static func ogre(_ ctx: GraphicsContext) {
        blob(ctx, poly([(27, 38), (18, 10), (40, 30)]), hex(0xefe3c8))
        blob(ctx, poly([(73, 38), (82, 10), (60, 30)]), hex(0xefe3c8))
        blob(ctx, Path(roundedRect: rect(14, 24, 72, 68), cornerRadius: 28), hex(0xd9783a))
        ctx.fill(Path(ellipseIn: rect(24, 66, 52, 22)), with: .color(hex(0xe89a5f)))
        for x in [33.0, 56] {
            blob(ctx, Path(ellipseIn: rect(x, 47, 11, 10)), .white)
            ctx.fill(Path(ellipseIn: rect(x + 3.5, 49.5, 5, 5)), with: .color(outline))
        }
        var brows = Path()
        brows.move(to: pt(29, 41)); brows.addLine(to: pt(46, 47))
        brows.move(to: pt(71, 41)); brows.addLine(to: pt(54, 47))
        ctx.stroke(brows, with: .color(outline), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        ctx.fill(Path(ellipseIn: rect(44, 57, 12, 8)), with: .color(hex(0xa8572a)))
        var mouth = Path()
        mouth.move(to: pt(33, 76)); mouth.addQuadCurve(to: pt(67, 76), control: pt(50, 72))
        ctx.stroke(mouth, with: .color(outline), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        blob(ctx, poly([(37, 76), (41, 62), (46, 75)]), .white)
        blob(ctx, poly([(54, 75), (59, 62), (63, 76)]), .white)
    }

    private static func dragon(_ ctx: GraphicsContext, body: Color = hex(0xd94444), wing: Color = hex(0xa83232),
                               belly: Color = hex(0xf3b05a), spikes: Color = hex(0xf3b05a)) {
        blob(ctx, poly([(36, 52), (3, 16), (14, 42), (5, 58), (30, 68)]), wing)
        blob(ctx, poly([(64, 52), (97, 16), (86, 42), (95, 58), (70, 68)]), wing)
        for (a, b, c) in [((36.0, 32.0), (41.0, 12.0), (48.0, 30.0)), ((46, 29), (52, 8), (58, 29)), ((56, 30), (63, 12), (66, 33))] {
            blob(ctx, poly([a, b, c]), spikes)
        }
        blob(ctx, Path(ellipseIn: rect(23, 25, 54, 66)), body)
        ctx.fill(Path(ellipseIn: rect(35, 58, 30, 30)), with: .color(belly))
        var stripes = Path()
        for y in [66.0, 73, 80] { stripes.move(to: pt(40, y)); stripes.addLine(to: pt(60, y)) }
        ctx.stroke(stripes, with: .color(hex(0xd98a3a)), lineWidth: 1.5)
        for x in [32.0, 55] {
            blob(ctx, Path(ellipseIn: rect(x, 38, 13, 11)), hex(0xffd34d))
            ctx.fill(Path(roundedRect: rect(x + 5, 39.5, 3, 8), cornerRadius: 1.5), with: .color(outline))
        }
        ctx.fill(Path(ellipseIn: rect(43, 52, 3.5, 3)), with: .color(outline))
        ctx.fill(Path(ellipseIn: rect(53.5, 52, 3.5, 3)), with: .color(outline))
        blob(ctx, poly([(42, 58), (45, 65), (48, 58)]), .white)
        blob(ctx, poly([(52, 58), (55, 65), (58, 58)]), .white)
    }

    private static func titan(_ ctx: GraphicsContext) {
        blob(ctx, Path(roundedRect: rect(16, 18, 68, 76), cornerRadius: 12), hex(0x8d8a85))
        var moss = Path()
        moss.move(to: pt(16, 34))
        moss.addLine(to: pt(16, 28))
        moss.addQuadCurve(to: pt(28, 18), control: pt(16, 18))
        moss.addLine(to: pt(72, 18))
        moss.addQuadCurve(to: pt(84, 28), control: pt(84, 18))
        moss.addLine(to: pt(84, 32))
        for (i, x) in stride(from: 80.0, through: 20, by: -8).enumerated() {
            moss.addQuadCurve(to: pt(x - 4, 31), control: pt(x - 2, i % 2 == 0 ? 40 : 34))
        }
        moss.closeSubpath()
        blob(ctx, moss, hex(0x5f8f3a))
        ctx.fill(Path(roundedRect: rect(22, 40, 56, 9), cornerRadius: 3), with: .color(hex(0x6b6863)))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0x5ef2ff), radius: 4))
            glow.fill(Path(roundedRect: rect(30, 50, 14, 7), cornerRadius: 2), with: .color(hex(0x5ef2ff)))
            glow.fill(Path(roundedRect: rect(56, 50, 14, 7), cornerRadius: 2), with: .color(hex(0x5ef2ff)))
        }
        var cracks = Path()
        cracks.move(to: pt(28, 64)); cracks.addLine(to: pt(34, 72)); cracks.addLine(to: pt(30, 84))
        cracks.move(to: pt(70, 60)); cracks.addLine(to: pt(64, 68)); cracks.addLine(to: pt(69, 78))
        ctx.stroke(cracks, with: .color(hex(0x5c5955)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        ctx.fill(Path(roundedRect: rect(40, 72, 20, 6), cornerRadius: 2), with: .color(hex(0x4a4743)))
    }


    // MARK: Kingdoms

    private static func crow(_ ctx: GraphicsContext) {
        blob(ctx, poly([(30, 62), (6, 74), (12, 60), (4, 50), (28, 52)]), hex(0x1f1f26))
        var legs = Path()
        legs.move(to: pt(44, 82)); legs.addLine(to: pt(41, 95))
        legs.move(to: pt(56, 82)); legs.addLine(to: pt(59, 95))
        ctx.stroke(legs, with: .color(hex(0xe0a030)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        blob(ctx, Path(ellipseIn: rect(22, 30, 56, 54)), hex(0x2b2b33))
        blob(ctx, poly([(28, 56), (56, 48), (64, 74), (36, 80)]), hex(0x1c1c22))
        blob(ctx, poly([(74, 46), (96, 55), (74, 62)]), hex(0xe0a030))
        blob(ctx, Path(ellipseIn: rect(56, 38, 14, 14)), .white)
        ctx.fill(Path(ellipseIn: rect(60.5, 42, 6.5, 6.5)), with: .color(hex(0xc0392b)))
    }

    private static func goldCloak(_ ctx: GraphicsContext) {
        var cloak = Path()
        cloak.move(to: pt(10, 98)); cloak.addQuadCurve(to: pt(50, 70), control: pt(16, 72))
        cloak.addQuadCurve(to: pt(90, 98), control: pt(84, 72)); cloak.closeSubpath()
        blob(ctx, cloak, hex(0xd9a520))
        blob(ctx, Path(ellipseIn: rect(25, 30, 50, 60)), hex(0xe2b48c))
        var helm = Path()
        helm.move(to: pt(20, 54)); helm.addLine(to: pt(20, 42))
        helm.addQuadCurve(to: pt(80, 42), control: pt(50, 2))
        helm.addLine(to: pt(80, 54)); helm.addLine(to: pt(70, 48)); helm.addLine(to: pt(30, 48)); helm.closeSubpath()
        blob(ctx, helm, hex(0x8a8f99))
        ctx.fill(Path(roundedRect: rect(30, 22, 8, 22), cornerRadius: 4), with: .color(.white.opacity(0.3)))
        blob(ctx, Path(roundedRect: rect(46, 42, 8, 24), cornerRadius: 2), hex(0x8a8f99))
        ctx.fill(Path(ellipseIn: rect(33, 56, 9, 6)), with: .color(outline))
        ctx.fill(Path(ellipseIn: rect(58, 56, 9, 6)), with: .color(outline))
        var scar = Path(); scar.move(to: pt(64, 64)); scar.addLine(to: pt(70, 78))
        ctx.stroke(scar, with: .color(hex(0xb5655a)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        var mouth = Path(); mouth.move(to: pt(40, 80)); mouth.addQuadCurve(to: pt(60, 80), control: pt(50, 75))
        ctx.stroke(mouth, with: .color(outline), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private static func blackKnight(_ ctx: GraphicsContext) {
        blob(ctx, poly([(44, 22), (34, 4), (50, 9), (62, 0), (58, 22)]), hex(0xa52a2a))
        blob(ctx, Path(roundedRect: rect(22, 18, 56, 72), cornerRadius: 18), hex(0x3b3e46))
        ctx.fill(Path(roundedRect: rect(28, 24, 9, 50), cornerRadius: 4.5), with: .color(.white.opacity(0.14)))
        var ridge = Path(); ridge.move(to: pt(50, 20)); ridge.addLine(to: pt(50, 42))
        ctx.stroke(ridge, with: .color(hex(0x26282e)), lineWidth: 2.5)
        ctx.fill(Path(roundedRect: rect(27, 44, 46, 9), cornerRadius: 3), with: .color(hex(0x0f0f12)))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0xff3b30), radius: 4))
            glow.fill(Path(roundedRect: rect(33, 46.5, 11, 4), cornerRadius: 2), with: .color(hex(0xff3b30)))
            glow.fill(Path(roundedRect: rect(56, 46.5, 11, 4), cornerRadius: 2), with: .color(hex(0xff3b30)))
        }
        for y in [64.0, 72] { for x in [36.0, 44, 52, 60] {
            ctx.fill(Path(ellipseIn: rect(x, y, 3.5, 3.5)), with: .color(hex(0x0f0f12)))
        } }
    }

    private static func nightKing(_ ctx: GraphicsContext) {
        for (x, top) in [(26.0, 12.0), (38, 4), (50, 0), (62, 4), (74, 12)] {     // crown of ice horns
            blob(ctx, poly([(x - 5, 30), (x, top), (x + 5, 30)]), hex(0xc9dde8))
        }
        blob(ctx, Path(roundedRect: rect(22, 22, 56, 70), cornerRadius: 22), hex(0xa9c4d4))
        var ridges = Path()
        for x in [36.0, 50, 64] { ridges.move(to: pt(x, 26)); ridges.addLine(to: pt(x, 38)) }
        ctx.stroke(ridges, with: .color(hex(0x86a3b5)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        ctx.fill(Path(roundedRect: rect(28, 42, 44, 7), cornerRadius: 3), with: .color(hex(0x7f9cae)))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0x2fa8ff), radius: 6))
            glow.fill(Path(ellipseIn: rect(32, 50, 12, 8)), with: .color(hex(0x6fd3ff)))
            glow.fill(Path(ellipseIn: rect(56, 50, 12, 8)), with: .color(hex(0x6fd3ff)))
        }
        var mouth = Path(); mouth.move(to: pt(40, 74)); mouth.addLine(to: pt(60, 74))
        ctx.stroke(mouth, with: .color(hex(0x4c6a7d)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    // MARK: Anime

    private static func denDenMushi(_ ctx: GraphicsContext) {
        var stalks = Path()
        stalks.move(to: pt(58, 52)); stalks.addLine(to: pt(62, 30))
        stalks.move(to: pt(70, 52)); stalks.addLine(to: pt(78, 32))
        ctx.stroke(stalks, with: .color(outline), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        ctx.stroke(stalks, with: .color(hex(0xf6d7a8)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        blob(ctx, Path(roundedRect: rect(8, 66, 86, 22), cornerRadius: 11), hex(0xf6d7a8))      // foot
        blob(ctx, Path(ellipseIn: rect(54, 44, 34, 34)), hex(0xf6d7a8))                       // head
        let shell = Path(ellipseIn: rect(12, 30, 48, 48))
        blob(ctx, shell, hex(0xe8a33c))
        var spiral = Path()
        for k in 0..<40 {
            let a = Double(k) / 40 * 3 * .pi, r = 18 - Double(k) * 0.42
            let p = pt(36 + cos(a) * r, 54 + sin(a) * r)
            if k == 0 { spiral.move(to: p) } else { spiral.addLine(to: p) }
        }
        ctx.stroke(spiral, with: .color(hex(0x9b5f12)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        blob(ctx, Path(roundedRect: rect(24, 20, 26, 10), cornerRadius: 5), hex(0x2b2b33))     // receiver on the shell
        for (x, y) in [(56.0, 22.0), (72, 24)] {
            blob(ctx, Path(ellipseIn: rect(x, y, 13, 13)), .white)
            ctx.fill(Path(ellipseIn: rect(x + 3.5, y + 4, 6, 6)), with: .color(outline))
            ctx.fill(Path(rect(x - 1, y - 1, 15, 6)), with: .color(hex(0xf6d7a8)))              // sleepy lids
        }
        var mouth = Path(); mouth.move(to: pt(64, 66)); mouth.addQuadCurve(to: pt(80, 64), control: pt(72, 72))
        ctx.stroke(mouth, with: .color(outline), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private static func kitsune(_ ctx: GraphicsContext) {
        blob(ctx, poly([(20, 46), (16, 6), (46, 30)]), hex(0xf39a3d))
        blob(ctx, poly([(80, 46), (84, 6), (54, 30)]), hex(0xf39a3d))
        ctx.fill(poly([(23, 39), (21, 15), (39, 30)]), with: .color(.white))
        ctx.fill(poly([(77, 39), (79, 15), (61, 30)]), with: .color(.white))
        blob(ctx, poly([(14, 40), (86, 40), (72, 70), (50, 92), (28, 70)]), hex(0xf39a3d))
        ctx.fill(poly([(28, 62), (72, 62), (50, 90)]), with: .color(.white))
        ctx.fill(poly([(46, 44), (50, 34), (54, 44)]), with: .color(hex(0xd83a3a)))
        var eyes = Path()
        eyes.move(to: pt(28, 56)); eyes.addQuadCurve(to: pt(42, 56), control: pt(35, 48))
        eyes.move(to: pt(58, 56)); eyes.addQuadCurve(to: pt(72, 56), control: pt(65, 48))
        ctx.stroke(eyes, with: .color(outline), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        ctx.fill(Path(ellipseIn: rect(46, 80, 8, 6)), with: .color(outline))
        ctx.stroke(poly([(14, 40), (86, 40), (72, 70), (50, 92), (28, 70)]), with: .color(outline), lineWidth: 3)
    }

    private static func oni(_ ctx: GraphicsContext) {
        blob(ctx, poly([(16, 42), (20, 12), (33, 30), (41, 6), (50, 26), (59, 6), (67, 30), (80, 12), (84, 42)]), hex(0x2d2440))
        blob(ctx, poly([(30, 34), (24, 6), (40, 28)]), hex(0xf5e3b5))
        blob(ctx, poly([(70, 34), (76, 6), (60, 28)]), hex(0xf5e3b5))
        blob(ctx, Path(ellipseIn: rect(17, 27, 66, 64)), hex(0xe2504a))
        for x in [30.0, 56] {
            blob(ctx, Path(ellipseIn: rect(x, 46, 14, 12)), hex(0xffd34d))
            ctx.fill(Path(ellipseIn: rect(x + 4.5, 48.5, 5, 7)), with: .color(outline))
        }
        var brows = Path()
        brows.move(to: pt(27, 41)); brows.addLine(to: pt(45, 46))
        brows.move(to: pt(73, 41)); brows.addLine(to: pt(55, 46))
        ctx.stroke(brows, with: .color(outline), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        var mouth = Path()
        mouth.move(to: pt(32, 70)); mouth.addQuadCurve(to: pt(68, 70), control: pt(50, 88)); mouth.closeSubpath()
        blob(ctx, mouth, hex(0x7a1f2b))
        blob(ctx, poly([(37, 70), (41, 80), (45, 70)]), .white)
        blob(ctx, poly([(55, 70), (59, 80), (63, 70)]), .white)
    }

    private static func pacifista(_ ctx: GraphicsContext) {
        blob(ctx, Path(ellipseIn: rect(16, 6, 24, 24)), hex(0x2f3640))                       // bear ears
        blob(ctx, Path(ellipseIn: rect(60, 6, 24, 24)), hex(0x2f3640))
        ctx.fill(Path(ellipseIn: rect(22, 12, 12, 12)), with: .color(hex(0x5a6472)))
        ctx.fill(Path(ellipseIn: rect(66, 12, 12, 12)), with: .color(hex(0x5a6472)))
        blob(ctx, Path(roundedRect: rect(16, 22, 68, 18), cornerRadius: 9), hex(0x2f3640))     // cap
        blob(ctx, Path(roundedRect: rect(20, 34, 60, 54), cornerRadius: 14), hex(0xd7dde6))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0xff5a3c), radius: 5))
            glow.fill(Path(roundedRect: rect(28, 48, 44, 10), cornerRadius: 5), with: .color(hex(0xff5a3c)))
        }
        ctx.stroke(Path(roundedRect: rect(28, 48, 44, 10), cornerRadius: 5), with: .color(outline), lineWidth: 2.5)
        blob(ctx, Path(ellipseIn: rect(38, 66, 24, 14)), hex(0x2f3640))                       // beam mouth
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0xffd23f), radius: 4))
            glow.fill(Path(ellipseIn: rect(44, 70, 12, 6)), with: .color(hex(0xffd23f)))
        }
    }

    private static func kaiju(_ ctx: GraphicsContext) {
        for (k, x) in stride(from: 18.0, through: 70, by: 13).enumerated() {
            blob(ctx, poly([(x, 42), (x + 6.5, k == 2 ? 6 : 16), (x + 13, 42)]), hex(0xcfe6c4))
        }
        blob(ctx, Path(ellipseIn: rect(14, 26, 72, 66)), hex(0x5aa05a))
        ctx.fill(Path(ellipseIn: rect(28, 62, 44, 26)), with: .color(hex(0x8cc48c)))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0xff8c1a), radius: 4))
            glow.fill(Path(ellipseIn: rect(27, 43, 15, 9)), with: .color(hex(0xff8c1a)))
            glow.fill(Path(ellipseIn: rect(58, 43, 15, 9)), with: .color(hex(0xff8c1a)))
        }
        ctx.fill(Path(roundedRect: rect(33, 44, 3, 8), cornerRadius: 1.5), with: .color(outline))
        ctx.fill(Path(roundedRect: rect(64, 44, 3, 8), cornerRadius: 1.5), with: .color(outline))
        var mouth = Path()
        mouth.move(to: pt(33, 68)); mouth.addQuadCurve(to: pt(67, 68), control: pt(50, 90)); mouth.closeSubpath()
        blob(ctx, mouth, hex(0x3a1414))
        for x in [38.0, 46, 54] { blob(ctx, poly([(x, 68), (x + 4, 75), (x + 8, 68)]), .white) }
    }

    // MARK: Futuristic

    private static func glitch(_ ctx: GraphicsContext) {
        let rows = ["..XXXX..", ".XXXXXX.", "XXoXXoXX", "XXXXXXXX", "XX.XX.XX", ".XXXXXX.", "X.X..X.X"]
        func pixels(_ dx: Double, _ color: Color, eyes: Bool) {
            for (r, row) in rows.enumerated() {
                let shift = (r == 2 || r == 4) ? 4.0 : 0       // glitched rows slide sideways
                for (c, ch) in row.enumerated() where ch != "." {
                    let cell = rect(10 + Double(c) * 10 + shift + dx, 16 + Double(r) * 10, 9, 9)
                    ctx.fill(Path(cell), with: .color(ch == "o" && eyes ? outline : color))
                }
            }
        }
        pixels(-3, hex(0x38f2ff).opacity(0.65), eyes: false)    // chromatic ghost
        pixels(0, hex(0xff3df2), eyes: true)
    }

    private static func drone(_ ctx: GraphicsContext) {
        var arms = Path()
        for (x, y) in [(18.0, 24.0), (82, 24), (18, 80), (82, 80)] { arms.move(to: pt(50, 52)); arms.addLine(to: pt(x, y)) }
        ctx.stroke(arms, with: .color(hex(0x5b6576)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        for (x, y) in [(18.0, 24.0), (82, 24), (18, 80), (82, 80)] {
            let rotor = Path(ellipseIn: rect(x - 15, y - 5, 30, 10))
            ctx.fill(rotor, with: .color(hex(0x9aa6b8).opacity(0.75)))
            ctx.stroke(rotor, with: .color(outline), lineWidth: 2)
        }
        blob(ctx, Path(ellipseIn: rect(29, 33, 42, 38)), hex(0x2b3240))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0x38f2ff), radius: 4))
            glow.stroke(Path(ellipseIn: rect(34, 38, 32, 28)), with: .color(hex(0x38f2ff)), lineWidth: 3)
            glow.addFilter(.shadow(color: hex(0xff3b30), radius: 4))
            glow.fill(Path(ellipseIn: rect(44, 46, 12, 12)), with: .color(hex(0xff3b30)))
        }
    }

    private static func sentinel(_ ctx: GraphicsContext) {
        blob(ctx, Path(ellipseIn: rect(22, 14, 56, 76)), hex(0xc9d2de))
        var seam = Path(); seam.move(to: pt(50, 14)); seam.addLine(to: pt(50, 36))
        ctx.stroke(seam, with: .color(hex(0x9aa4b2)), lineWidth: 2)
        blob(ctx, Path(roundedRect: rect(25, 42, 50, 17), cornerRadius: 8.5), hex(0x0f141c))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0x38f2ff), radius: 5))
            glow.fill(Path(roundedRect: rect(31, 48.5, 38, 4), cornerRadius: 2), with: .color(hex(0x38f2ff)))
            glow.fill(Path(ellipseIn: rect(15, 46, 8, 11)), with: .color(hex(0x38f2ff)))
            glow.fill(Path(ellipseIn: rect(77, 46, 8, 11)), with: .color(hex(0x38f2ff)))
        }
        var grille = Path()
        for x in [43.0, 50, 57] { grille.move(to: pt(x, 70)); grille.addLine(to: pt(x, 79)) }
        ctx.stroke(grille, with: .color(hex(0x7f8a99)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    private static func mech(_ ctx: GraphicsContext) {
        var antenna = Path(); antenna.move(to: pt(66, 24)); antenna.addLine(to: pt(74, 6))
        ctx.stroke(antenna, with: .color(outline), lineWidth: 3)
        blob(ctx, Path(ellipseIn: rect(70, 1, 8, 8)), hex(0xff3b30))
        blob(ctx, Path(roundedRect: rect(4, 48, 22, 32), cornerRadius: 6), hex(0x3b4554))
        blob(ctx, Path(roundedRect: rect(74, 48, 22, 32), cornerRadius: 6), hex(0x3b4554))
        blob(ctx, Path(roundedRect: rect(18, 22, 64, 68), cornerRadius: 10), hex(0x4a5568))
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0xff9f1c), radius: 5))
            glow.fill(Path(roundedRect: rect(26, 38, 48, 12), cornerRadius: 4), with: .color(hex(0xff9f1c)))
        }
        var vents = Path()
        for y in [62.0, 69, 76] { vents.move(to: pt(34, y)); vents.addLine(to: pt(66, y)) }
        ctx.stroke(vents, with: .color(hex(0x2b3240)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for (x, y) in [(23.0, 27.0), (73, 27), (23, 81), (73, 81)] {
            ctx.fill(Path(ellipseIn: rect(x, y, 4, 4)), with: .color(hex(0x8a94a6)))
        }
    }

    private static func overmind(_ ctx: GraphicsContext) {
        blob(ctx, Path(ellipseIn: rect(8, 8, 84, 84)), hex(0x1b2333))
        var ticks = Path()
        for k in 0..<16 {
            let a = Double(k) / 16 * 2 * .pi
            ticks.move(to: pt(50 + cos(a) * 33, 50 + sin(a) * 33))
            ticks.addLine(to: pt(50 + cos(a) * 39, 50 + sin(a) * 39))
        }
        ctx.stroke(ticks, with: .color(hex(0x38f2ff).opacity(0.7)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        let iris = Path(ellipseIn: rect(22, 22, 56, 56))
        ctx.fill(iris, with: .radialGradient(Gradient(colors: [hex(0xff4d3d), hex(0x7a0b0b)]),
                                             center: pt(50, 50), startRadius: 2, endRadius: 30))
        ctx.stroke(iris, with: .color(outline), lineWidth: 2.5)
        ctx.drawLayer { glow in
            glow.addFilter(.shadow(color: hex(0xff3b30), radius: 6))
            glow.fill(Path(ellipseIn: rect(42, 42, 16, 16)), with: .color(hex(0xffe0d0)))
        }
        ctx.fill(Path(ellipseIn: rect(30, 29, 14, 8)), with: .color(.white.opacity(0.35)))
    }

    // MARK: Helpers

    private static func blob(_ ctx: GraphicsContext, _ p: Path, _ c: Color) {
        ctx.fill(p, with: .color(c))
        ctx.stroke(p, with: .color(outline), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
    }

    private static func poly(_ pts: [(Double, Double)]) -> Path {
        var p = Path()
        p.addLines(pts.map { pt($0.0, $0.1) })
        p.closeSubpath()
        return p
    }

    private static func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
    private static func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }
    static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}
