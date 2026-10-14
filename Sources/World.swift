import SwiftUI

// MARK: - Terrain

extension Tier {
    var scenery: String { Theme.current.scenery[rawValue] }
    var terrain: String { Theme.current.terrain[rawValue] }
}

extension Color {
    static var sea: Color { Theme.current.sea }
    static var shallows: Color { Theme.current.shallows }
    static var wave: Color { Theme.current.wave }
    static var river: Color { Theme.current.river }
    static var sand: Color { Theme.current.sand }
    static let border = Color(nsColor: NSColor(name: nil) { ap in
        ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.35) : NSColor(calibratedRed: 0.1, green: 0.15, blue: 0.08, alpha: 0.5)
    })
    static let fog = Color(nsColor: NSColor(name: nil) { ap in
        ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.08, green: 0.1, blue: 0.14, alpha: 0.62) : NSColor(white: 1, alpha: 0.55)
    })
    static let halo = dyn(0xffffff, 0x000000)
}

/// Stable string hash (Swift's `hashValue` changes every launch).
func stableHash(_ s: String) -> UInt64 {
    s.utf8.reduce(5381) { ($0 &* 33) &+ UInt64($1) }
}

/// Smooth noise field that bends straight treemap edges into borders and coastlines.
/// One continuous field, so neighbouring regions always share the same border. Low frequencies
/// carry the big bends and high ones stay small, so even thin regions never fold over.
private struct Warp {
    let seed: Double
    let amp: Double
    let land: CGRect

    func callAsFunction(_ p: CGPoint) -> CGPoint {
        let x = Double(p.x), y = Double(p.y), s = seed
        var dx = sin(x * 0.006 + y * 0.004 + s) + 0.45 * sin(x * 0.019 - y * 0.015 + s * 1.7)
            + 0.15 * sin(x * 0.06 + y * 0.05 + s * 2.3)
        var dy = sin(y * 0.0055 - x * 0.0045 + s * 0.6) + 0.45 * sin(y * 0.018 + x * 0.014 + s * 2.9)
            + 0.15 * sin(y * 0.058 - x * 0.047 + s * 1.1)
        let edge = min(x - Double(land.minX), Double(land.maxX) - x, y - Double(land.minY), Double(land.maxY) - y)
        let coast = max(0, 1 - edge / 60)                     // rougher near the coast
        dx += coast * (0.9 * sin(x * 0.045 + y * 0.05 + s * 3) + 0.35 * sin(x * 0.09 - y * 0.07 + s * 5))
        dy += coast * (0.9 * sin(y * 0.05 - x * 0.04 + s * 4) + 0.35 * sin(y * 0.085 + x * 0.075 + s * 6))
        return CGPoint(x: x + amp * dx / 1.6, y: y + amp * dy / 1.6)
    }

    func line(_ a: CGPoint, _ b: CGPoint, step: CGFloat = 5, into path: inout Path, first: Bool) {
        let n = max(2, Int(hypot(b.x - a.x, b.y - a.y) / step))
        for k in 0..<n {
            let t = CGFloat(k) / CGFloat(n)
            let p = self(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            if first && k == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
    }

    func outline(_ r: CGRect) -> Path {
        let c = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                 CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
        var path = Path()
        for i in 0..<4 { line(c[i], c[(i + 1) % 4], into: &path, first: i == 0) }
        path.closeSubpath()
        return path
    }
}

struct Region {
    let tile: Tile
    let rect: CGRect
    let shape: Path
    let capital: CGPoint
    let tier: Tier?
    let path: String?
    let title: String
    let subtitle: String
    let explored: Bool
    let bounties: Int
    let shade: Double            // tiny per-region lightness shift so same-tier neighbours stay distinct
    let scenery: [CGPoint]
    let clouds: [CGPoint]

    var node: Node? { tile.node }
    var showsMonster: Bool { tier != nil && min(rect.width, rect.height) > 34 }
    var monsterSize: CGFloat { max(18, min(56, min(rect.width, rect.height) * 0.3)) }
    var hasLabel: Bool { rect.width > 64 && rect.height > 44 }
    /// Where the monster and its labels sit — the hero's bubble avoids this.
    var labelZone: CGRect {
        CGRect(x: capital.x - 80, y: capital.y - monsterSize / 2 - 6, width: 160, height: monsterSize + 48)
    }
}

struct WorldLayout {
    let size: CGSize
    let land: CGRect
    let coast: Path
    let rivers: [Path]
    let regions: [Region]
    let waves: [CGPoint]
    let key: Int
    let theme = Theme.current

    init(tiles: [Tile], size: CGSize, seedKey: String,
         explored: (String) -> Bool = { _ in true },
         bounties: (String) -> Int = { _ in 0 },
         title: (Tile, Tier?) -> String = { t, _ in t.name }) {
        self.size = size
        let margin = max(28, min(size.width, size.height) * 0.05)
        land = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
        let seed = Double(stableHash(seedKey) % 10_000) / 97
        let warp = Warp(seed: seed, amp: max(16, min(size.width, size.height) * 0.045) * Theme.current.warp, land: land)
        coast = warp.outline(land)

        var rng = SplitMix(seed: stableHash(seedKey))
        let rects = squarify(tiles.map(\.value), in: land)
        regions = zip(tiles, rects).map { tile, r in
            let tier = tile.node.map { Tier(bytes: $0.size) }
            let path = tile.node?.path
            let inner = r.insetBy(dx: min(14, r.width / 4), dy: min(14, r.height / 4))
            let capital = warp(CGPoint(x: r.midX, y: r.midY))
            let count = min(18, Int(r.width * r.height / 2600))
            let scenery = (0..<count).compactMap { _ -> CGPoint? in
                let p = warp(CGPoint(x: rng.in(inner.minX...inner.maxX), y: rng.in(inner.minY...inner.maxY)))
                let clear = abs(p.x - capital.x) > 84 || p.y < capital.y - 40 || p.y > capital.y + 70
                return clear ? p : nil
            }
            let clouds = (0..<min(3, max(1, count / 4))).map { _ in
                warp(CGPoint(x: rng.in(inner.minX...inner.maxX), y: rng.in(inner.minY...inner.maxY)))
            }
            let name = title(tile, tier)
            let size = tile.node.map { Fmt.bytes($0.size) } ?? ""
            let subtitle = name == tile.name ? size : [tile.name, size].filter { !$0.isEmpty }.joined(separator: " · ")
            return Region(tile: tile, rect: r, shape: warp.outline(r), capital: capital, tier: tier, path: path,
                          title: name, subtitle: subtitle, explored: path.map(explored) ?? true,
                          bounties: path.map(bounties) ?? 0,
                          shade: Double(Int(stableHash(tile.name) % 7) - 3) * 0.018,
                          scenery: scenery, clouds: clouds)
        }

        // Rivers: the longest borders that reach the coast, so they always run out to sea.
        let shore = land
        let onCoast = { (p: CGPoint) in
            abs(p.x - shore.minX) < 1 || abs(p.x - shore.maxX) < 1 || abs(p.y - shore.minY) < 1 || abs(p.y - shore.maxY) < 1
        }
        var edges: [(CGPoint, CGPoint)] = []
        for i in rects.indices {
            for j in rects.indices where j != i {
                let a = rects[i], b = rects[j]
                if abs(a.maxX - b.minX) < 0.5 {
                    let y0 = max(a.minY, b.minY), y1 = min(a.maxY, b.maxY)
                    if y1 - y0 > 60 { edges.append((CGPoint(x: a.maxX, y: y0), CGPoint(x: a.maxX, y: y1))) }
                }
                if abs(a.maxY - b.minY) < 0.5 {
                    let x0 = max(a.minX, b.minX), x1 = min(a.maxX, b.maxX)
                    if x1 - x0 > 60 { edges.append((CGPoint(x: x0, y: a.maxY), CGPoint(x: x1, y: a.maxY))) }
                }
            }
        }
        rivers = edges
            .filter { onCoast($0.0) || onCoast($0.1) }
            .sorted { hypot($0.1.x - $0.0.x, $0.1.y - $0.0.y) > hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
            .prefix(3)
            .map { e in
                // flow from the inland end towards the sea
                let (from, to) = onCoast(e.0) ? (e.1, e.0) : (e.0, e.1)
                var p = Path()
                warp.line(from, to, step: 4, into: &p, first: true)
                p.addLine(to: warp(to))
                return p
            }

        var waves: [CGPoint] = []
        var y: CGFloat = 14
        while y < size.height {
            var x: CGFloat = (Int(y) / 50) % 2 == 0 ? 18 : 48
            while x < size.width {
                let p = CGPoint(x: x + rng.in(-10...10), y: y + rng.in(-6...6))
                if !land.insetBy(dx: -22, dy: -22).contains(p) { waves.append(p) }
                x += 64
            }
            y += 46
        }
        self.waves = waves

        var h = Hasher()
        h.combine(size.width); h.combine(size.height); h.combine(seedKey); h.combine(Theme.current.rawValue)
        for r in regions {
            h.combine(r.tile.id); h.combine(r.tile.value); h.combine(r.explored); h.combine(r.bounties); h.combine(r.title)
        }
        key = h.finalize()
    }

    func region(at p: CGPoint, hint: Int? = nil) -> Int? {
        if let hint, regions.indices.contains(hint), regions[hint].shape.contains(p) { return hint }
        return regions.firstIndex { $0.shape.contains(p) }
    }

    func regionIndex(containing path: String) -> Int? {
        regions.firstIndex { r in r.path.map { path == $0 || path.hasPrefix($0 + "/") } ?? false }
    }
}

private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func `in`(_ r: ClosedRange<CGFloat>) -> CGFloat {
        guard r.upperBound > r.lowerBound else { return r.lowerBound }
        return r.lowerBound + CGFloat(Double(next() % 10_000) / 10_000) * (r.upperBound - r.lowerBound)
    }
}

// MARK: - Player

@MainActor
final class Player: ObservableObject {
    @Published var pos = CGPoint(x: 0.5, y: 0.5)     // normalized inside the land
    @Published var facingLeft = false
    @Published var moving = false
    @Published private(set) var regionIndex: Int?
    @Published private(set) var nearMonster = false
    @Published var floater: (text: String, id: UUID)?
    @Published private(set) var effects: [SpellFX] = []

    private(set) var layout: WorldLayout?
    private(set) var viewSize: CGSize = .zero
    var lastNode: Node?
    var onRegionChange: ((Region?) -> Void)?

    private var keys: Set<String> = []
    private var pressedAt: [String: Date] = [:]
    private var sprint = false
    private var target: CGPoint?
    private var timer: Timer?
    private var lastTick = Date()
    private var lastStep = Date.distantPast

    var region: Region? { regionIndex.flatMap { i in layout?.regions.indices.contains(i) == true ? layout?.regions[i] : nil } }
    var point: CGPoint {
        guard let land = layout?.land else { return .zero }
        return CGPoint(x: land.minX + pos.x * land.width, y: land.minY + pos.y * land.height)
    }

    /// Camera follows the hero, clamped so it never shows past the edge of the world.
    var cameraOffset: CGSize {
        guard let world = layout?.size else { return .zero }
        let p = point
        func axis(_ view: CGFloat, _ world: CGFloat, _ hero: CGFloat) -> CGFloat {
            world <= view + 0.5 ? 0 : min(0, max(view - world, view / 2 - hero))
        }
        return CGSize(width: axis(viewSize.width, world.width, p.x), height: axis(viewSize.height, world.height, p.y))
    }

    func toWorld(_ viewPoint: CGPoint) -> CGPoint {
        let o = cameraOffset
        return CGPoint(x: viewPoint.x - o.width, y: viewPoint.y - o.height)
    }

    func update(_ layout: WorldLayout, view: CGSize) {
        self.layout = layout
        viewSize = view
        DispatchQueue.main.async { self.refreshRegion() }   // never publish mid view-update
    }

    func place(at p: CGPoint) {
        guard let land = layout?.land, land.width > 0 else { return }
        target = nil
        pos = CGPoint(x: (p.x - land.minX) / land.width, y: (p.y - land.minY) / land.height)
        refreshRegion(force: true)
    }

    func walk(to p: CGPoint) {
        target = p
        run()
    }

    func key(_ name: String, down: Bool, shift: Bool) {
        sprint = shift
        if down {
            if !keys.contains(name) { pressedAt[name] = Date() }
            keys.insert(name)
            target = nil
        } else {
            // a quick tap still takes a short step
            let held = Date().timeIntervalSince(pressedAt[name] ?? .distantPast)
            if held < 0.12 {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(0.12 - held))
                    if Date().timeIntervalSince(self.pressedAt[name] ?? .distantPast) >= 0.12 { self.keys.remove(name) }
                }
            } else {
                keys.remove(name)
            }
        }
        run()
    }

    func releaseAll() { keys.removeAll(); target = nil }

    func say(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { floater = (text, UUID()) }
        let id = floater?.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            if floater?.id == id { withAnimation { floater = nil } }
        }
    }

    func show(_ fx: SpellFX) {
        effects.append(fx)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(fx.duration))
            effects.removeAll { $0.id == fx.id }
        }
    }

    private func run() {
        guard timer == nil else { return }
        lastTick = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func tick() {
        let now = Date()
        let dt = min(0.05, now.timeIntervalSince(lastTick))
        lastTick = now
        guard let land = layout?.land, land.width > 0 else { return }

        var v = CGVector(dx: 0, dy: 0)
        if keys.contains("left") { v.dx -= 1 }
        if keys.contains("right") { v.dx += 1 }
        if keys.contains("up") { v.dy -= 1 }
        if keys.contains("down") { v.dy += 1 }
        let here = point
        if v == .zero, let t = target {
            let d = hypot(t.x - here.x, t.y - here.y)
            if d < 3 { target = nil } else { v = CGVector(dx: (t.x - here.x) / d, dy: (t.y - here.y) / d) }
        }
        let len = hypot(v.dx, v.dy)
        guard len > 0 else {
            moving = false
            timer?.invalidate()
            timer = nil
            return
        }
        let speed = 260 * (sprint ? 1.8 : 1) * dt
        var next = CGPoint(x: here.x + v.dx / len * speed, y: here.y + v.dy / len * speed)
        if let t = target, hypot(t.x - here.x, t.y - here.y) < speed { next = t; target = nil }
        next.x = min(max(next.x, land.minX + 6), land.maxX - 6)
        next.y = min(max(next.y, land.minY + 6), land.maxY - 6)
        pos = CGPoint(x: (next.x - land.minX) / land.width, y: (next.y - land.minY) / land.height)
        if v.dx != 0 { facingLeft = v.dx < 0 }
        moving = true
        if now.timeIntervalSince(lastStep) > (sprint ? 0.2 : 0.3) {
            lastStep = now
            Sound.shared.play(.step)
        }
        refreshRegion()
    }

    private func refreshRegion(force: Bool = false) {
        guard let layout else { return }
        let p = point
        let idx = layout.region(at: p, hint: regionIndex)
        if idx != regionIndex || force {
            regionIndex = idx
            onRegionChange?(region)
        }
        if let r = region, r.showsMonster {
            let near = hypot(p.x - r.capital.x, p.y - r.capital.y) < max(34, r.monsterSize * 1.5)
            if near != nearMonster { nearMonster = near }
        } else if nearMonster {
            nearMonster = false
        }
    }
}

// MARK: - World view

struct WorldView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    @EnvironmentObject var magic: Magic
    @State private var player = Player()      // not observed here: only the hero layers redraw per frame
    @FocusState private var focused: Bool
    @State private var renaming: Region?
    @State private var newName = ""
    @State private var pendingFire: [Advice]?

    var body: some View {
        GeometryReader { geo in
            let view = geo.size
            let zoom = model.zoomScale
            let world = CGSize(width: view.width * zoom, height: view.height * zoom)
            let current = model.current
            let layout = WorldLayout(
                tiles: model.tiles(limit: Int(40 * zoom)), size: world, seedKey: current?.path ?? "/",
                explored: game.isExplored,
                bounties: { model.bounties(under: $0).count },
                title: { tile, tier in
                    tile.node == nil ? tile.name : game.displayName(path: tile.node?.path, name: tile.name, tier: tier)
                })
            let _ = player.update(layout, view: view)

            CameraRig(player: player, view: view) {
                ZStack(alignment: .topLeading) {
                    WorldCanvas(layout: layout, title: current.map { c in
                        game.customName(for: c.path) ?? (game.fantasyNames
                            ? Lore.placeName(for: c.name, tier: Tier(bytes: c.size)) : "\(game.theme.realmPrefix) \(c.name)")
                    } ?? "").equatable()
                    RegionHighlight(player: player)
                    ForEach(layout.regions, id: \.tile.id) { r in
                        if r.showsMonster { MonsterSprite(region: r) }
                    }
                    SpellFXLayer(player: player)
                    HeroLayer(player: player, enter: enter, fight: fight, rename: startRename)
                }
                .frame(width: world.width, height: world.height, alignment: .topLeading)
            }
            .overlay { AmbientLayer(theme: game.theme) }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .onTapGesture(count: 2, coordinateSpace: .local) { p in
                focused = true
                player.place(at: player.toWorld(p))
                enter()
            }
            .onTapGesture(coordinateSpace: .local) { p in
                focused = true
                player.walk(to: player.toWorld(p))
            }
            .simultaneousGesture(MagnifyGesture().onEnded { v in
                if v.magnification > 1.15 { model.zoom(by: 1) } else if v.magnification < 0.87 { model.zoom(by: -1) }
            })
            .overlay(alignment: .topTrailing) { MapControls().padding(10) }
            .overlay(alignment: .bottom) { SpellBar(cast: cast).padding(.bottom, 10) }
            .overlay(alignment: .bottomTrailing) {
                if zoom > 1 { MiniMap(player: player, layout: layout).padding(10) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("World map of \(current?.name ?? "")")
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .all, action: key)
        .onChange(of: focused) { if !focused { player.releaseAll() } }
        .onAppear {
            focused = true
            player.onRegionChange = { region in arrived(in: region) }
            player.lastNode = model.current
            if let land = player.layout?.land { player.place(at: CGPoint(x: land.midX, y: land.midY)) }
        }
        .onChange(of: model.current.map(ObjectIdentifier.init)) { arrivedInFolder() }
        .padding(10)
        .alert("Name this territory", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { if let p = renaming?.path { game.rename(p, to: newName) } }
            Button("Use default name") { if let p = renaming?.path { game.rename(p, to: "") } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only the name on your map changes. The folder \(renaming?.tile.name ?? "") keeps its real name on disk.")
        }
        .confirmationDialog(fireTitle, isPresented: Binding(get: { pendingFire != nil }, set: { if !$0 { pendingFire = nil } }),
                            titleVisibility: .visible) {
            Button("Cast Fireball 🔥", role: .destructive) { if let items = pendingFire { castFireball(items) } }
        } message: {
            Text("Caches, logs and build leftovers that are recreated automatically. Everything goes to the Trash, so you can still put it back.")
        }
    }

    private var fireTitle: String {
        guard let items = pendingFire else { return "" }
        return "Burn \(items.count) safe bounties in this realm (\(Fmt.bytes(items.reduce(0) { $0 + $1.size })))?"
    }

    // MARK: Input

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let down = press.phase != .up
        let shift = press.modifiers.contains(.shift)
        let chars = press.characters.lowercased()
        let move: String?
        switch press.key {
        case .upArrow: move = "up"
        case .downArrow: move = "down"
        case .leftArrow: move = "left"
        case .rightArrow: move = "right"
        default: move = ["w": "up", "s": "down", "a": "left", "d": "right"][chars]
        }
        if let move {
            player.key(move, down: down, shift: shift)
            return .handled
        }
        guard press.phase == .down else { return .ignored }
        switch press.key {
        case .return, .space: enter(); return .handled
        case .escape, .delete: model.up(); return .handled
        default: break
        }
        if chars == "f" { fight(); return .handled }
        if chars == "n" { startRename(); return .handled }
        if chars == "+" || chars == "=" { model.zoom(by: 1); return .handled }
        if chars == "-" { model.zoom(by: -1); return .handled }
        if let n = Int(chars), let spell = Spell(rawValue: n - 1) { cast(spell); return .handled }
        return .ignored
    }

    private func enter() {
        guard let n = player.region?.node, !n.children.isEmpty else { Sound.shared.play(.denied); return }
        model.open(n, game: game)
    }

    private func fight() {
        guard let n = player.region?.node, player.nearMonster, model.canSlay(n) else {
            Sound.shared.play(.denied)
            if let n = player.region?.node {
                player.say(model.canSlay(n) ? "Get closer to the monster" : "This one is protected")
            }
            return
        }
        model.pending = .folder(n)
    }

    private func startRename() {
        guard let r = player.region, let p = r.path else { return }
        newName = game.customName(for: p) ?? r.title
        renaming = r
    }

    private func arrived(in region: Region?) {
        guard let region, let path = region.path, game.discover(path) else { return }
        Sound.shared.play(.discover)
        player.say("Discovered \(region.title)! +3 XP")
    }

    /// After diving in or climbing out: land next to where we came from.
    private func arrivedInFolder() {
        let previous = player.lastNode
        player.lastNode = model.current
        DispatchQueue.main.async {
            guard let layout = player.layout else { return }
            if let previous, let r = layout.regions.first(where: { $0.node === previous }) {
                player.place(at: CGPoint(x: r.capital.x + r.monsterSize * 1.1, y: r.capital.y))
            } else {
                player.place(at: CGPoint(x: layout.land.midX, y: layout.land.midY))
            }
        }
    }

    // MARK: Magic

    private func cast(_ spell: Spell) {
        guard let layout = player.layout, let current = model.current else { return }
        guard magic.canCast(spell) else {
            Sound.shared.play(.noMana)
            player.say("Not enough mana (\(spell.cost) needed)")
            return
        }
        let here = player.point
        switch spell {
        case .reveal:
            let hidden = layout.regions.compactMap { $0.explored ? nil : $0.path }
            guard !hidden.isEmpty else { player.say("Nothing hidden in this realm"); return }
            commit(spell)
            player.show(SpellFX(kind: .ring, points: [here], duration: 1.4))
            for p in hidden { _ = game.discover(p) }
            player.say("The fog lifts from \(hidden.count) territories")

        case .sense:
            let rich = layout.regions.compactMap { r -> (Region, UInt64)? in
                guard let p = r.path else { return nil }
                let bytes = model.bounties(under: p).reduce(0) { $0 + $1.size }
                return bytes > 0 ? (r, bytes) : nil
            }.max { $0.1 < $1.1 }
            guard let (target, bytes) = rich else { player.say("No treasure in this realm"); return }
            commit(spell)
            player.show(SpellFX(kind: .trail, points: [here, target.capital], duration: 8))
            player.say("Treasure: \(Fmt.bytes(bytes)) in \(target.title)")

        case .teleport:
            let targets = layout.regions.filter(\.showsMonster).sorted { ($0.node?.size ?? 0) > ($1.node?.size ?? 0) }
            guard let target = targets.first(where: { $0.tile.id != player.region?.tile.id }) ?? targets.first else {
                player.say("Nowhere to go"); return
            }
            commit(spell)
            let dest = CGPoint(x: target.capital.x + target.monsterSize * 1.1, y: target.capital.y)
            player.show(SpellFX(kind: .swirl, points: [here, dest], duration: 0.8))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { player.place(at: dest) }

        case .fireball:
            let items = model.bounties(under: current.path).filter {
                $0.safety == .safe && $0.actionable && model.canSlay(path: $0.path)
            }
            guard !items.isEmpty else { player.say("No safe bounties to burn here"); return }
            pendingFire = items          // confirmed in castFireball

        case .recall:
            guard let root = model.root, root !== current else { player.say("You're already home"); return }
            commit(spell)
            player.show(SpellFX(kind: .swirl, points: [here], duration: 0.6))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.open(root, game: game) }
        }
    }

    private func castFireball(_ items: [Advice]) {
        guard let layout = player.layout, magic.canCast(.fireball) else { return }
        commit(.fireball)
        var points = items.compactMap { layout.regionIndex(containing: $0.path).map { layout.regions[$0].capital } }
        if points.isEmpty { points = [player.point] }
        player.show(SpellFX(kind: .fire, points: points, duration: 1.4))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { model.slayAll(items, game: game) }
    }

    private func commit(_ spell: Spell) {
        magic.spend(spell)
        game.noteSpell(total: magic.casts)
        Sound.shared.play(spell.sound)
    }
}

/// Offsets the world so the hero stays in view; observes only the player.
struct CameraRig<Content: View>: View {
    @ObservedObject var player: Player
    let view: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        content
            .offset(player.cameraOffset)
            .frame(width: view.width, height: view.height, alignment: .topLeading)
            .clipped()
    }
}

/// Everything static: sea, coast, rivers, territories, scenery, fog, borders, markers and place names.
struct WorldCanvas: View, Equatable {
    let layout: WorldLayout
    let title: String

    static func == (a: Self, b: Self) -> Bool { a.layout.key == b.layout.key && a.title == b.title }

    var body: some View {
        let theme = layout.theme
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.sea))
            if theme.showsGrid {                       // futuristic: a hologram grid instead of waves
                var grid = Path()
                for x in stride(from: CGFloat(0), through: size.width, by: 32) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
                for y in stride(from: CGFloat(0), through: size.height, by: 32) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
                ctx.stroke(grid, with: .color(theme.wave), lineWidth: 0.6)
            } else if let glyph = theme.waveGlyph {
                for w in layout.waves {
                    ctx.draw(Text(glyph).font(.system(size: 12)).foregroundStyle(theme.wave), at: w)
                }
            }
            ctx.stroke(layout.coast, with: .color(theme.shallows), lineWidth: 18)

            for r in layout.regions {
                ctx.fill(r.shape, with: .color(r.tier?.fill ?? theme.sand))
                if r.shade != 0 {
                    ctx.fill(r.shape, with: .color(r.shade > 0 ? .white.opacity(r.shade) : .black.opacity(-r.shade)))
                }
                ctx.drawLayer { l in            // soft inner edge keeps neighbours apart
                    l.clip(to: r.shape)
                    l.stroke(r.shape, with: .color(.black.opacity(0.12)), lineWidth: 8)
                }
                if r.explored {
                    let glyph = r.tier?.scenery ?? theme.neutralScenery
                    ctx.drawLayer { l in
                        l.opacity = 0.75
                        for p in r.scenery { l.draw(Text(glyph).font(.system(size: 13)), at: p) }
                    }
                }
            }
            for river in layout.rivers {
                ctx.stroke(river, with: .color(theme.shallows), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                ctx.stroke(river, with: .color(theme.river), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round,
                                                                                 dash: theme.showsGrid ? [6, 5] : []))
            }
            for r in layout.regions where !r.explored {
                ctx.fill(r.shape, with: .color(.fog))
                for c in r.clouds { ctx.draw(Text("☁️").font(.system(size: 18)), at: c) }
            }
            for r in layout.regions {
                ctx.stroke(r.shape, with: .color(theme.showsGrid ? theme.accent.opacity(0.7) : .border),
                           style: StrokeStyle(lineWidth: theme.showsGrid ? 1.2 : 1, dash: theme.borderDash))
            }
            if theme.showsGrid {                       // neon coastline
                ctx.drawLayer { l in
                    l.addFilter(.shadow(color: theme.accent, radius: 6))
                    l.stroke(layout.coast, with: .color(theme.accent), lineWidth: 2)
                }
            } else {
                ctx.stroke(layout.coast, with: .color(.border), lineWidth: 1.5)
            }

            for r in layout.regions where r.hasLabel {
                let ink = r.tier?.ink ?? .inkPrimary
                let y = r.capital.y + (r.showsMonster ? r.monsterSize * 0.62 + 10 : 0)
                let room = r.rect.width - 12
                ctx.drawLayer { l in
                    l.addFilter(.shadow(color: .halo.opacity(0.4), radius: 2))
                    fit(l, theme.label(r.title, size: 13).foregroundStyle(ink), at: CGPoint(x: r.capital.x, y: y), width: room)
                    if r.rect.height > 76 {
                        fit(l, Text(r.subtitle).font(.system(size: 10).monospacedDigit()).foregroundStyle(ink.opacity(0.9)),
                            at: CGPoint(x: r.capital.x, y: y + 15), width: room)
                    }
                }
            }
            for r in layout.regions where r.bounties > 0 && min(r.rect.width, r.rect.height) > 30 {
                let at = CGPoint(x: r.capital.x + (r.showsMonster ? r.monsterSize * 0.75 : 14),
                                 y: r.capital.y - (r.showsMonster ? r.monsterSize * 0.55 : 14))
                ctx.drawLayer { l in
                    l.addFilter(.shadow(color: Color(red: 1, green: 0.8, blue: 0.2).opacity(0.9), radius: 5))
                    l.draw(Text("💰").font(.system(size: 17)), at: at)
                }
                if r.bounties > 1 {
                    l2(ctx, "\(r.bounties)", at: CGPoint(x: at.x + 12, y: at.y + 8))
                }
            }

            ctx.drawLayer { l in
                l.addFilter(.shadow(color: .halo.opacity(0.7), radius: 3))
                l.draw(theme.label(title, size: 16, weight: .bold).foregroundStyle(Color.inkPrimary),
                       at: CGPoint(x: layout.land.minX + 4, y: max(13, layout.land.minY / 2)), anchor: .leading)
            }
            ctx.draw(Text("🧭").font(.system(size: 26)), at: CGPoint(x: 26, y: size.height - 26))
        }
    }

    /// Draws a label centred at `p`, shrunk (never below 60%) so it stays inside its territory.
    private func fit(_ ctx: GraphicsContext, _ text: Text, at p: CGPoint, width: CGFloat) {
        let resolved = ctx.resolve(text)
        let w = resolved.measure(in: CGSize(width: 10_000, height: 100)).width
        let k = max(0.6, min(1, width / max(w, 1)))
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        c.scaleBy(x: k, y: k)
        c.draw(resolved, at: .zero)
    }

    private func l2(_ ctx: GraphicsContext, _ s: String, at p: CGPoint) {
        let badge = CGRect(x: p.x - 8, y: p.y - 7, width: 16, height: 14)
        ctx.fill(Path(roundedRect: badge, cornerRadius: 7), with: .color(Color(red: 0.85, green: 0.25, blue: 0.2)))
        ctx.draw(Text(s).font(.system(size: 9, weight: .heavy)).foregroundStyle(.white), at: p)
    }
}

struct RegionHighlight: View {
    @ObservedObject var player: Player

    var body: some View {
        if let r = player.region {
            r.shape.stroke(Color.inkPrimary, lineWidth: 2.5)
                .allowsHitTesting(false)
        }
    }
}

struct MonsterSprite: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let region: Region
    @State private var breathe = false

    var body: some View {
        let dying = model.isDying(region.path)
        let size = region.monsterSize
        ZStack {
            if region.explored, let tier = region.tier {
                MonsterGlyph(kind: tier.kind, size: size)
                    .scaleEffect(dying ? 0.2 : (breathe ? 1.08 : 1))
                    .rotationEffect(.degrees(dying ? 20 : 0))
                    .opacity(dying ? 0 : 1)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
            } else {
                Text("❔").font(.system(size: size * 0.6)).opacity(0.7)
            }
            if dying {
                Text("💥")
                    .font(.system(size: size * 1.6))
                    .keyframeAnimator(initialValue: 0.3, repeating: true) { boom, s in
                        boom.scaleEffect(s).opacity(s < 2 ? 1 : 0)
                    } keyframes: { _ in
                        SpringKeyframe(1.6, duration: 0.25)
                        CubicKeyframe(2.2, duration: 0.3)
                    }
                Text("+\(model.dying?.xp ?? 0) XP")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Color.inkPrimary)
                    .keyframeAnimator(initialValue: 0.0, repeating: true) { label, y in
                        label.offset(y: -y).opacity(1 - y / 90)
                    } keyframes: { _ in
                        CubicKeyframe(90, duration: 0.55)
                    }
            }
        }
        .position(region.capital)
        .allowsHitTesting(false)
        .onAppear {
            if let t = region.tier, t.rawValue >= Tier.dragon.rawValue, !reduceMotion {
                withAnimation(.easeInOut(duration: t == .titan ? 1.8 : 1.2).repeatForever()) { breathe = true }
            }
        }
        // VoiceOver: each monster is a territory you can enter or slay
        .accessibilityElement()
        .accessibilityLabel("\(region.title), \(region.tier?.title ?? "") territory, \(region.subtitle)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Enter") {
            if let n = region.node, !n.children.isEmpty { model.open(n, game: game) }
        }
        .accessibilityAction(named: "Slay") {
            if let n = region.node, model.canSlay(n) { model.pending = .folder(n) }
        }
    }
}

/// The hero plus the context bubble ("⏎ Enter · F Fight · ✎").
struct HeroLayer: View {
    @ObservedObject var player: Player
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let enter: () -> Void
    let fight: () -> Void
    let rename: () -> Void

    var body: some View {
        let p = player.point
        let r = player.region
        // Bubble goes above the hero, else below, right or left: the first spot that keeps the
        // monster and its place name visible and stays on the map.
        let spots = [CGPoint(x: p.x, y: p.y - 46), CGPoint(x: p.x, y: p.y + 44),
                     CGPoint(x: p.x + 150, y: p.y), CGPoint(x: p.x - 150, y: p.y)]
        let world = player.layout?.size ?? .zero
        let bubble = spots.first { c in
            let rect = CGRect(x: c.x - 115, y: c.y - 16, width: 230, height: 32)
            return !(r.map { rect.intersects($0.labelZone) } ?? false)
                && rect.minY > 4 && rect.maxY < world.height - 4 && rect.minX > 4 && rect.maxX < world.width - 4
        } ?? spots[0]
        let flip = bubble.y > p.y - 10

        ZStack {
            if let r {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.title).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(r.subtitle).font(.caption2).foregroundStyle(Color.inkSecondary).lineLimit(1)
                    }
                    if let n = r.node, !n.children.isEmpty { Button("⏎ Enter", action: enter) }
                    if player.nearMonster, let n = r.node, model.canSlay(n) { Button("F Fight", action: fight) }
                    if r.path != nil {
                        Button(action: rename) { Image(systemName: "pencil") }.help("Name this territory (N)")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())
                .fixedSize()
                .position(bubble)
                .animation(.easeOut(duration: 0.15), value: bubble)
            }
            if let f = player.floater {
                Text(f.text)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Color.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.thinMaterial, in: Capsule())
                    .fixedSize()
                    .position(x: p.x, y: flip ? p.y - 44 : p.y - 78)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(f.id)
            }
            TimelineView(.animation(paused: !player.moving || reduceMotion)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                ZStack {
                    Ellipse().fill(.black.opacity(0.25)).frame(width: 22, height: 7).offset(y: 16)
                    Text(game.hero)
                        .font(.system(size: 30))
                        .scaleEffect(x: player.facingLeft ? -1 : 1, y: 1)
                        .offset(y: player.moving && !reduceMotion ? -abs(sin(t * 14)) * 4 : 0)
                }
            }
            .position(p)
            .allowsHitTesting(false)
            .accessibilityLabel("\(game.heroName), standing in \(r?.title ?? "the sea")")
        }
    }
}

// MARK: - Overlays

struct MiniMap: View {
    @ObservedObject var player: Player
    let layout: WorldLayout

    var body: some View {
        let w: CGFloat = 180
        let s = w / layout.size.width
        let h = layout.size.height * s
        Canvas { ctx, _ in
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(.sea))
            var world = ctx
            world.scaleBy(x: s, y: s)
            for r in layout.regions {
                world.fill(r.shape, with: .color(r.tier?.fill ?? .sand))
                if !r.explored { world.fill(r.shape, with: .color(.fog)) }
                if r.bounties > 0 {
                    world.fill(Path(ellipseIn: CGRect(x: r.capital.x - 9 / s / 2, y: r.capital.y - 9 / s / 2,
                                                      width: 9 / s, height: 9 / s)),
                               with: .color(Color(red: 1, green: 0.8, blue: 0.2)))
                }
            }
            let o = player.cameraOffset
            let viewport = CGRect(x: -o.width * s, y: -o.height * s,
                                  width: player.viewSize.width * s, height: player.viewSize.height * s)
            ctx.stroke(Path(roundedRect: viewport, cornerRadius: 3), with: .color(.white), lineWidth: 1.5)
            let p = player.point
            ctx.fill(Path(ellipseIn: CGRect(x: p.x * s - 4, y: p.y * s - 4, width: 8, height: 8)), with: .color(.red))
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x * s - 4, y: p.y * s - 4, width: 8, height: 8)), with: .color(.white), lineWidth: 1.5)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.inkPrimary.opacity(0.25)))
        .shadow(radius: 6)
        .onTapGesture(coordinateSpace: .local) { pt in player.walk(to: CGPoint(x: pt.x / s, y: pt.y / s)) }
        .help("Minimap · click to walk there")
        .accessibilityHidden(true)
    }
}

struct MapControls: View {
    @EnvironmentObject var model: Model
    @State private var help = false

    var body: some View {
        VStack(spacing: 6) {
            Button { model.zoom(by: 1) } label: { Image(systemName: "plus") }
                .disabled(model.zoomLevel == Model.zoomSteps.count - 1).help("Zoom in (⌘=)")
            Button { model.zoom(by: -1) } label: { Image(systemName: "minus") }
                .disabled(model.zoomLevel == 0).help("Zoom out (⌘−)")
            Button { help.toggle() } label: { Image(systemName: "info") }
                .help("Controls, spells and map key")
                .popover(isPresented: $help, arrowEdge: .leading) { MapHelp() }
        }
        .buttonStyle(.borderless)
        .frame(width: 30)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }
}

struct MapHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How to play").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                ForEach([("WASD / arrows", "walk (⇧ to sprint)"), ("Click", "walk there · double-click enters"),
                         ("⏎ / Space", "enter the territory you're in"), ("Esc", "leave to the parent realm"),
                         ("F", "fight the monster next to you"), ("N", "name this territory"),
                         ("⌘= / ⌘− / pinch", "zoom · ⌘0 shows the whole realm"), ("1 – 5", "cast a spell")], id: \.0) { k, v in
                    GridRow {
                        Text(k).font(.caption.monospaced().weight(.semibold))
                        Text(v).font(.caption).foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            Divider()
            Text("Spells").font(.headline)
            ForEach(Spell.allCases) { s in
                HStack(alignment: .top, spacing: 8) {
                    Text(s.emoji)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(s.key) · \(s.name) · \(s.cost) mana").font(.caption.weight(.semibold))
                        Text(s.detail).font(.caption).foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            Divider()
            Text("Map key").font(.headline)
            ForEach(Tier.allCases, id: \.rawValue) { t in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(t.fill).frame(width: 14, height: 14)
                    MonsterGlyph(kind: t.kind, size: 18)
                    Text("\(t.title) · \(t.terrain) \(t.scenery)").font(.caption.weight(.medium))
                    Spacer()
                    Text(["< 100 MB", "< 1 GB", "< 10 GB", "< 50 GB", "50 GB+"][t.rawValue])
                        .font(.caption.monospacedDigit()).foregroundStyle(Color.inkSecondary)
                }
            }
            HStack(spacing: 8) {
                Text("💰").frame(width: 36)
                Text("Bounty: something here is safe to clean up").font(.caption)
            }
            HStack(spacing: 8) {
                Text("☁️").frame(width: 36)
                Text("Unexplored: walk in or cast \(Spell.reveal.name)").font(.caption)
            }
            if let credit = Theme.current.credit {
                Text(credit).font(.caption2).foregroundStyle(Color.inkSecondary)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}
