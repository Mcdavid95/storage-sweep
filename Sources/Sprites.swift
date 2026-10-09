import SwiftUI

/// The five monsters, drawn in code on a 100×100 grid. Self-contained (no app types) so the
/// icon builder in tools/ can draw them too.
enum MonsterKind: Int, CaseIterable {
    case microbe, gremlin, ogre, dragon, titan
}

struct MonsterGlyph: View {
    let kind: MonsterKind
    var size: CGFloat = 32

    var body: some View {
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 100, y: sz.height / 100)
            MonsterArt.draw(kind, ctx)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

enum MonsterArt {
    private static let outline = hex(0x1d1a24)

    static func draw(_ kind: MonsterKind, _ ctx: GraphicsContext) {
        switch kind {
        case .microbe: microbe(ctx)
        case .gremlin: gremlin(ctx)
        case .ogre: ogre(ctx)
        case .dragon: dragon(ctx)
        case .titan: titan(ctx)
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

    private static func dragon(_ ctx: GraphicsContext) {
        let wing = hex(0xa83232)
        blob(ctx, poly([(36, 52), (3, 16), (14, 42), (5, 58), (30, 68)]), wing)
        blob(ctx, poly([(64, 52), (97, 16), (86, 42), (95, 58), (70, 68)]), wing)
        for (a, b, c) in [((36.0, 32.0), (41.0, 12.0), (48.0, 30.0)), ((46, 29), (52, 8), (58, 29)), ((56, 30), (63, 12), (66, 33))] {
            blob(ctx, poly([a, b, c]), hex(0xf3b05a))
        }
        blob(ctx, Path(ellipseIn: rect(23, 25, 54, 66)), hex(0xd94444))
        ctx.fill(Path(ellipseIn: rect(35, 58, 30, 30)), with: .color(hex(0xf3b05a)))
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
