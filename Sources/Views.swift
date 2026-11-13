import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    @EnvironmentObject var magic: Magic
    @EnvironmentObject var updater: Updater

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            Divider()
            if model.scanning {
                ScanningView()
            } else if model.current != nil {
                Group {
                    switch model.mode {
                    case .map: WorldView()
                    case .ranking: RankingView()
                    case .bounties: BountyView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WelcomeView()
            }
        }
        .navigationTitle("Storage Sweep")
        .navigationSubtitle(model.scanning ? "Charting…" : (model.current?.name ?? ""))
        .onAppear {
            // `open StorageSweep.app --args --scan=/some/folder` scans that folder straight away.
            // (A bare path would make AppKit treat it as a document and skip opening the window.)
            let arg = CommandLine.arguments.first { $0.hasPrefix("--scan=") }
            if let path = arg?.dropFirst("--scan=".count).description, !path.isEmpty, model.root == nil, !model.scanning {
                model.scanPath = path
                model.scan(game: game)
            }
        }
        .onChange(of: model.metric) { Sound.shared.play(.click) }
        .onChange(of: model.mode) { Sound.shared.play(.click) }
        .onChange(of: game.reclaimed) { magic.gain(1) }          // every slay refills a little mana
        .overlay(alignment: .top) { ToastView() }
        .overlay { if let start = game.confetti { Confetti(start: start).id(start) } }
        .confirmationDialog(slayTitle, isPresented: Binding(
            get: { model.pending != nil }, set: { if !$0 { model.pending = nil } }
        ), titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) {
                switch model.pending {
                case .folder(let n): model.slay(n, game: game)
                case .file(let f): model.slay(f, game: game)
                case .bulk(let items): model.slayAll(items, game: game)
                case nil: break
                }
            }
        } message: {
            if case .bulk = model.pending {
                Text("These are caches, logs and build leftovers that get recreated automatically. Quit the apps they belong to first for best results. Everything goes to the Trash, so you can still put it back.")
            } else {
                Text("It goes to the Trash, so you can still put it back.")
            }
        }
        .sheet(isPresented: $updater.showSheet) { UpdateSheet() }
        .alert("Couldn't slay that one", isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
        )) {} message: { Text(model.error ?? "") }
    }

    private var slayTitle: String {
        switch model.pending {
        case .folder(let n): return "Slay the \(Tier(bytes: n.size).title) of “\(n.name)” and reclaim \(Fmt.bytes(n.size))?"
        case .file(let f): return "Slay “\(f.name)” and reclaim \(Fmt.bytes(f.size))?"
        case .bulk(let items):
            return "Slay all \(items.count) safe items and reclaim \(Fmt.bytes(items.reduce(0) { $0 + $1.size }))?"
        case nil: return ""
        }
    }
}

// MARK: - Top bar (player, navigation and controls in one row)

struct TopBar: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    @State private var sheet = false

    var body: some View {
        HStack(spacing: 10) {
            Button { sheet.toggle() } label: {
                HStack(spacing: 8) {
                    HeroBadge()
                    VStack(alignment: .leading, spacing: 1) {
                        Text(game.heroName).font(.headline).lineLimit(1)
                        Text("Lv \(game.level) \(game.rank) · 🏅 \(game.unlocked.count)/\(Achievement.all.count)")
                            .font(.caption).foregroundStyle(Color.inkSecondary).lineLimit(1)
                    }
                    .fixedSize()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Character sheet: hero, achievements and settings")
            .popover(isPresented: $sheet, arrowEdge: .bottom) { CharacterSheet() }

            if model.current != nil {
                Divider().frame(height: 28)
                Button { model.up() } label: { Image(systemName: "chevron.left") }
                    .disabled(model.current?.parent == nil)
                    .help("Up one level (Esc or ⌘↑)")
                Breadcrumbs()
            } else {
                Spacer()
            }

            UpdateBadge()
            QuestRing()
            LootChips()

            if model.current != nil {
                Picker("View", selection: $model.mode) {
                    Image(systemName: "map").help("World map").tag(Mode.map)
                    Image(systemName: "chart.bar.fill").help("Ranking").tag(Mode.ranking)
                    Text(model.advice.isEmpty ? "💰" : "💰 \(model.advice.count)").help("Bounty board").tag(Mode.bounties)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Picker("Measure", selection: $model.metric) {
                    ForEach(Metric.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .help("Size territories by disk space or by number of files")
            }
            Button { model.choose(game: game) } label: { Image(systemName: "folder") }
                .help("Choose another folder")
            if model.root != nil {
                Button { model.scan(game: game) } label: { Image(systemName: "arrow.clockwise") }
                    .help("Rescan (⌘R)")
            }
            VolumeButton()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct HeroBadge: View {
    @EnvironmentObject var game: Game

    var body: some View {
        ZStack {
            Circle().stroke(Color.track, lineWidth: 3.5)
            Circle().trim(from: 0, to: game.levelProgress)
                .stroke(Tier.dragon.fill, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.5), value: game.levelProgress)
            Text(game.hero).font(.system(size: 20))
            Text("\(game.level)")
                .font(.system(size: 9, weight: .heavy).monospacedDigit())
                .foregroundStyle(Tier.dragon.ink)
                .padding(.horizontal, 4).padding(.vertical, 1)
                .background(Capsule().fill(Tier.dragon.fill))
                .offset(y: 17)
        }
        .frame(width: 38, height: 38)
        .keyframeAnimator(initialValue: 1.0, trigger: game.level) { badge, scale in
            badge.scaleEffect(scale)
        } keyframes: { _ in
            SpringKeyframe(1.45, duration: 0.18)
            SpringKeyframe(1.0, duration: 0.6, spring: .bouncy)
        }
        .accessibilityElement()
        .accessibilityLabel("Level \(game.level), \(Int(game.levelProgress * 100)) percent to next level")
    }
}

struct QuestRing: View {
    @EnvironmentObject var game: Game

    var body: some View {
        let progress = min(1, Double(game.questBytes) / Double(Game.questGoal))
        ZStack {
            Circle().stroke(Color.track, lineWidth: 3)
            Circle().trim(from: 0, to: progress)
                .stroke(Tier.ogre.fill, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(game.questDone ? "✅" : "📜").font(.system(size: 13))
        }
        .frame(width: 28, height: 28)
        .help(game.questDone ? "Daily quest complete!"
              : "Daily quest: reclaim 1 GB · \(Fmt.bytes(game.questBytes)) so far")
        .accessibilityElement()
        .accessibilityLabel("Daily quest, \(Int(progress * 100)) percent")
    }
}

struct LootChips: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game

    var body: some View {
        HStack(spacing: 6) {
            Label(Fmt.bytes(game.reclaimed), systemImage: "sparkles")
                .font(.callout.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText(value: Double(game.reclaimed)))
                .animation(.snappy, value: game.reclaimed)
                .help("Everything you've slain so far")
            if game.trashBytes > 0 {
                Button { model.openTrash() } label: {
                    Label("\(Fmt.bytes(game.trashBytes)) in Trash", systemImage: "trash")
                        .font(.caption.monospacedDigit())
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Slain items wait in the Trash and still use space. Empty the Trash in Finder to free it.")
            }
        }
        .fixedSize()
    }
}

struct VolumeButton: View {
    @State private var open = false
    @State private var volume = Sound.volume
    @State private var muted = Sound.muted

    var body: some View {
        Button { open.toggle() } label: {
            Image(systemName: muted ? "speaker.slash.fill" : volume < 0.4 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")
                .frame(width: 18)
        }
        .buttonStyle(.borderless)
        .help("Sound")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Sound effects", isOn: Binding(get: { !muted }, set: { muted = !$0; Sound.muted = muted }))
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(Color.inkSecondary)
                    Slider(value: $volume, in: 0...1) { editing in
                        if !editing { Sound.shared.play(.discover) }
                    }
                    .onChange(of: volume) { Sound.volume = volume }
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(Color.inkSecondary)
                }
                .disabled(muted)
            }
            .padding(14)
            .frame(width: 240)
        }
    }
}

struct Breadcrumbs: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(model.current?.ancestors ?? []) { n in
                    if n.parent != nil {
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Color.inkSecondary)
                    }
                    Button(n.name) { model.open(n, game: game) }
                        .buttonStyle(.plain)
                        .fontWeight(n === model.current ? .semibold : .regular)
                        .foregroundStyle(n === model.current ? Color.inkPrimary : Color.inkSecondary)
                        .help(n.path)
                }
                if let c = model.current {
                    Text("· \(Fmt.bytes(c.size))")
                        .font(.callout.monospacedDigit()).foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .frame(minWidth: 80)
        .defaultScrollAnchor(.trailing)
    }
}

// MARK: - Character sheet

struct CharacterSheet: View {
    @EnvironmentObject var game: Game
    @EnvironmentObject var magic: Magic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Text(game.hero).font(.system(size: 46))
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Hero name", text: $game.heroName)
                            .textFieldStyle(.plain).font(.title3.weight(.bold))
                        Text("Level \(game.level) · \(game.rank)").font(.callout).foregroundStyle(Color.inkSecondary)
                        Meter(value: game.levelProgress, tint: Tier.dragon.fill)
                        Text("\(Fmt.count(game.xp)) XP · \(Fmt.count(game.xpToNext)) to level \(game.level + 1)")
                            .font(.caption).foregroundStyle(Color.inkSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("World theme").font(.headline)
                    ThemePicker()
                    if let credit = game.theme.credit {
                        Text(credit).font(.caption2).foregroundStyle(Color.inkSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Choose your hero").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(40)), count: 6), spacing: 6) {
                        ForEach(game.theme.heroes, id: \.self) { h in
                            Button { game.hero = h; Sound.shared.play(.click) } label: {
                                Text(h).font(.system(size: 24)).frame(width: 38, height: 38)
                                    .background(RoundedRectangle(cornerRadius: 8)
                                        .fill(h == game.hero ? Tier.gremlin.fill.opacity(0.5) : Color.track.opacity(0.5)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                    GridRow { stat("Slain", Fmt.bytes(game.reclaimed)); stat("In Trash", Fmt.bytes(game.trashBytes)) }
                    GridRow { stat("Territories found", Fmt.count(game.seen.count)); stat("Spells cast", Fmt.count(magic.casts)) }
                }
                HStack { Text("Mana").font(.caption).foregroundStyle(Color.inkSecondary); ManaOrbs() }

                UpdateSettings()

                Toggle("Themed place names on the map", isOn: $game.fantasyNames)
                Text("Real folder names always show under each place name. Press N on the map to name a territory yourself.")
                    .font(.caption).foregroundStyle(Color.inkSecondary)

                Divider()
                Text("Achievements · \(game.unlocked.count)/\(Achievement.all.count)").font(.headline)
                ForEach(Achievement.all) { a in
                    let done = game.unlocked.contains(a.id)
                    HStack(spacing: 10) {
                        Text(done ? a.emoji : "🔒").font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(a.title).font(.subheadline.weight(.semibold))
                            Text(a.detail).font(.caption).foregroundStyle(Color.inkSecondary)
                        }
                        Spacer()
                        if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.inkSecondary) }
                    }
                    .opacity(done ? 1 : 0.55)
                }
            }
            .padding(16)
        }
        .frame(width: 380, height: 600)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption).foregroundStyle(Color.inkSecondary)
            Text(value).font(.callout.weight(.semibold).monospacedDigit())
        }
    }
}

struct Meter: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.track)
                Capsule().fill(tint).frame(width: max(6, g.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 6)
        .animation(.spring(duration: 0.5), value: value)
    }
}

// MARK: - Shared

struct TileMenu: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    let tile: Tile

    var body: some View {
        if let n = tile.node {
            Button("Open") { model.open(n, game: game) }.disabled(n.children.isEmpty)
            Button("Show on Map") { model.locate(n, game: game) }
            Button("Reveal in Finder") { model.reveal(n.path) }
            Divider()
            Button("⚔️ Slay (Move to Trash)…") { model.pending = .folder(n) }.disabled(!model.canSlay(n))
        } else if let c = model.current {
            Button("Reveal Folder in Finder") { model.reveal(c.path) }
        }
    }
}

/// Squarified treemap layout (Bruls et al.). `values` must be sorted descending.
func squarify(_ values: [Double], in rect: CGRect) -> [CGRect] {
    var result = [CGRect](repeating: .zero, count: values.count)
    let total = values.reduce(0, +)
    guard total > 0, rect.width > 0, rect.height > 0 else { return result }
    let scale = Double(rect.width * rect.height) / total
    let areas = values.map { $0 * scale }

    func worst(_ sum: Double, _ hi: Double, _ lo: Double, _ side: Double) -> Double {
        max(side * side * hi / (sum * sum), sum * sum / (side * side * lo))
    }

    var r = rect
    var i = 0
    while i < areas.count {
        let side = Double(min(r.width, r.height))
        var sum = areas[i]
        var best = worst(sum, areas[i], areas[i], side)
        var j = i + 1
        while j < areas.count {
            let next = worst(sum + areas[j], areas[i], areas[j], side)
            if next > best { break }
            best = next
            sum += areas[j]
            j += 1
        }
        if r.width >= r.height {
            let colW = CGFloat(sum / Double(r.height))
            var y = r.minY
            for k in i..<j {
                let h = CGFloat(areas[k]) / colW
                result[k] = CGRect(x: r.minX, y: y, width: colW, height: h)
                y += h
            }
            r = CGRect(x: r.minX + colW, y: r.minY, width: max(0, r.width - colW), height: r.height)
        } else {
            let rowH = CGFloat(sum / Double(r.width))
            var x = r.minX
            for k in i..<j {
                let w = CGFloat(areas[k]) / rowH
                result[k] = CGRect(x: x, y: r.minY, width: w, height: rowH)
                x += w
            }
            r = CGRect(x: r.minX, y: r.minY + rowH, width: r.width, height: max(0, r.height - rowH))
        }
        i = j
    }
    return result
}

// MARK: - Ranking (bar leaderboard)

struct RankingView: View {
    @EnvironmentObject var model: Model

    var body: some View {
        let tiles = model.tiles(limit: 100)
        let top = tiles.first?.value ?? 1
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(Array(tiles.enumerated()), id: \.element.id) { i, t in
                    RankRow(rank: i + 1, tile: t, fraction: t.value / top)
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity)))
                }
            }
            .padding(12)
        }
    }
}

struct RankRow: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    let rank: Int
    let tile: Tile
    let fraction: Double

    @State private var grown = false
    @State private var hot = false

    var body: some View {
        let tier = tile.node.map { Tier($0, metric: model.metric) }
        let dying = model.dying != nil && model.dying?.path == tile.node?.path
        HStack(spacing: 10) {
            Text(rank <= 3 ? ["🥇", "🥈", "🥉"][rank - 1] : "#\(rank)")
                .font(.callout.monospacedDigit()).foregroundStyle(Color.inkSecondary)
                .frame(width: 34, alignment: .trailing)
            Group {
                if dying { Text("💥") } else if let tier { MonsterGlyph(kind: tier.kind, size: 24) } else { Text("📄") }
            }
            .frame(width: 26)
            .scaleEffect(dying ? 1.8 : (hot ? 1.25 : 1))
            .animation(.spring(response: 0.25, dampingFraction: 0.45), value: hot)
            Text(tile.name).lineLimit(1).truncationMode(.middle)
                .frame(width: 220, alignment: .leading)
            GeometryReader { g in
                UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                    .fill(tier?.fill ?? .neutralFill)
                    .frame(width: max(2, g.size.width * fraction * (grown ? 1 : 0)))
                    .frame(maxHeight: .infinity)
            }
            .frame(height: 14)
            Text(model.metric.format(tile.value))
                .font(.callout.monospacedDigit())
                .frame(width: 110, alignment: .trailing)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(hot ? Color.track : .clear))
        .offset(x: dying ? 40 : 0)
        .opacity(dying ? 0.3 : 1)
        .contentShape(Rectangle())
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(min(rank, 25)) * 0.02)) { grown = true }
        }
        .onChange(of: model.metric) {
            grown = false
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(min(rank, 25)) * 0.02)) { grown = true }
        }
        .onHover { inside in
            hot = inside
            if inside, let tier { Sound.shared.play(.hover(tier)) }
        }
        .onTapGesture {
            if let n = tile.node, !n.children.isEmpty { model.open(n, game: game) } else { Sound.shared.play(.denied) }
        }
        .contextMenu { TileMenu(tile: tile) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Rank \(rank), \(tile.name), \(model.metric.format(tile.value))")
    }
}

// MARK: - Scanning: the island rises from the sea as each folder is charted

struct ScanningView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game

    var body: some View {
        GeometryReader { geo in
            let nodes = model.partial.sorted { $0.size > $1.size }.prefix(40)
            let tiles = nodes.map { Tile(id: $0.name, kind: .folder($0), name: $0.name, value: Double(max($0.size, 4096))) }
            let name = (model.scanPath as NSString).lastPathComponent
            ZStack {
                if tiles.isEmpty {
                    Color.sea
                } else {
                    WorldCanvas(layout: WorldLayout(
                        tiles: Array(tiles), size: geo.size, seedKey: model.scanPath,
                        title: { t, tier in game.displayName(path: t.node?.path, name: t.name, tier: tier) }),
                                title: "Charting \(name)").equatable()
                        .transition(.opacity)
                }
                AmbientLayer(theme: game.theme)
                VStack {
                    Spacer()
                    HStack(spacing: 14) {
                        TimelineView(.animation) { tl in
                            Text("🧹").font(.system(size: 34))
                                .rotationEffect(.degrees(sin(tl.date.timeIntervalSinceReferenceDate * 6) * 18), anchor: .bottom)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Charting \(name)…").font(.headline)
                            Text("\(model.partial.count) territories charted · \(Fmt.count(model.progress.files)) files · \(Fmt.bytes(model.progress.bytes))")
                                .font(.callout.monospacedDigit()).foregroundStyle(Color.inkSecondary)
                                .contentTransition(.numericText())
                        }
                        Button("Stop") { model.cancel() }.keyboardShortcut(.cancelAction)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.bottom, 24)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(10)
    }
}

struct WelcomeView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 6) {
                ForEach(MonsterKind.allCases, id: \.rawValue) { MonsterGlyph(kind: $0, size: 40 + CGFloat($0.rawValue) * 6) }
            }
            Text("\(game.hero) \(game.heroName), your disk is full of monsters").font(.title.weight(.bold))
            ThemePicker(compact: true).frame(maxWidth: 560)
            Text("Scan a folder and it becomes an island to explore. Bigger folders are bigger monsters —\nslay them (Move to Trash), claim bounties, cast spells and level up.")
                .multilineTextAlignment(.center).foregroundStyle(Color.inkSecondary)
            HStack {
                Button("Scan Home Folder") {
                    model.scanPath = NSHomeDirectory()
                    model.scan(game: game)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                Button("Choose Folder…") { model.choose(game: game) }.controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

// MARK: - Rewards

struct ToastView: View {
    @EnvironmentObject var game: Game

    var body: some View {
        ZStack {
            if let t = game.toast {
                HStack(spacing: 12) {
                    Text(t.emoji).font(.system(size: 28))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.headline)
                        Text(t.subtitle).font(.caption).foregroundStyle(Color.inkSecondary)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.inkPrimary.opacity(0.1)))
                .shadow(radius: 10, y: 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(t.id)
            }
        }
        .padding(.top, 64)
        .animation(.spring(duration: 0.4), value: game.toast)
        .allowsHitTesting(false)
    }
}

struct Confetti: View {
    let start: Date
    private let bits: [(vx: Double, vy: Double, spin: Double, color: Color)] = (0..<70).map { _ in
        let palette: [Color] = [.dyn(0x2a78d6, 0x3987e5), .dyn(0xeb6834, 0xd95926), .dyn(0x1baf7a, 0x199e70),
                                .dyn(0xeda100, 0xc98500), .dyn(0xe87ba4, 0xd55181), .dyn(0x4a3aa7, 0x9085e9)]
        return (Double.random(in: -380...380), Double.random(in: -620 ... -220),
                Double.random(in: -8...8), palette.randomElement()!)
    }

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            Canvas { ctx, size in
                guard t < 2 else { return }
                for b in bits {
                    let x = size.width / 2 + b.vx * t
                    let y = size.height * 0.3 + b.vy * t + 700 * t * t
                    var c = ctx
                    c.opacity = max(0, 1 - t / 2)
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(b.spin * t))
                    c.fill(Path(CGRect(x: -4, y: -2, width: 8, height: 4)), with: .color(b.color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Bounty board (cleanup recommendations)

struct BountyView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game

    var body: some View {
        let groups = Advice.Safety.allCases
            .map { s in (s, model.advice.filter { $0.safety == s }) }
            .filter { !$0.1.isEmpty }
        let safe = model.advice.filter { $0.safety == .safe && $0.actionable && model.canSlay(path: $0.path) }
        let reclaimable = model.advice.filter(\.actionable).reduce(0) { $0 + $1.size }

        if model.advice.isEmpty {
            VStack(spacing: 10) {
                Text("🏁").font(.system(size: 56))
                Text("Board cleared").font(.title2.weight(.bold))
                Text("Nothing here over 25 MB that's known to be safe to delete.\nUse the map or Ranking to hunt manually.")
                    .multilineTextAlignment(.center).foregroundStyle(Color.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("💰 Bounty board").font(.title2.weight(.bold))
                            Text("\(model.advice.count) recommendations · up to \(Fmt.bytes(reclaimable)) reclaimable")
                                .foregroundStyle(Color.inkSecondary)
                                .contentTransition(.numericText())
                            Text("Slain items wait in the Trash. Empty it in Finder to actually free the space.")
                                .font(.caption).foregroundStyle(Color.inkSecondary)
                        }
                        Spacer()
                        if !safe.isEmpty {
                            Button {
                                model.pending = .bulk(safe)
                            } label: {
                                Label("Slay all safe · \(Fmt.bytes(safe.reduce(0) { $0 + $1.size }))", systemImage: "bolt.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                        }
                    }

                    ForEach(groups, id: \.0) { safety, items in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: safety.icon).foregroundStyle(safety.tint)
                                Text(safety.title).font(.headline)
                                Text("\(items.count) · \(Fmt.bytes(items.reduce(0) { $0 + $1.size }))")
                                    .font(.callout.monospacedDigit()).foregroundStyle(Color.inkSecondary)
                            }
                            Text(safety.explainer).font(.caption).foregroundStyle(Color.inkSecondary)
                            VStack(spacing: 2) {
                                ForEach(items) { item in
                                    BountyRow(item: item)
                                        .transition(.asymmetric(insertion: .opacity,
                                                                removal: .move(edge: .trailing).combined(with: .opacity)))
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
    }
}

struct BountyRow: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var game: Game
    let item: Advice
    @State private var hot = false

    var body: some View {
        let tier = Tier(bytes: item.size)
        let dying = model.isDying(item.path)
        let home = NSHomeDirectory()
        let shownPath = item.path.hasPrefix(home) ? "~" + item.path.dropFirst(home.count) : item.path
        let slayable = item.actionable && model.canSlay(path: item.path)

        HStack(spacing: 10) {
            Group {
                if dying { Text("💥").font(.title2) } else { MonsterGlyph(kind: tier.kind, size: 30) }
            }
            .frame(width: 32)
            .scaleEffect(dying ? 1.8 : (hot ? 1.2 : 1))
            .rotationEffect(.degrees(hot ? -8 : 0))
            .animation(.spring(response: 0.25, dampingFraction: 0.45), value: hot)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: item.isFile ? "doc.fill" : "folder.fill")
                        .font(.caption).foregroundStyle(Color.inkSecondary)
                    Text(item.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                }
                Text(item.reason).font(.caption).foregroundStyle(Color.inkSecondary).lineLimit(2)
                Text(shownPath).font(.caption2).foregroundStyle(Color.inkSecondary.opacity(0.8))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.bytes(item.size)).font(.callout.monospacedDigit().weight(.semibold))
                if slayable {
                    Text("+\(Game.xp(forBytes: item.size) + 10) XP").font(.caption.monospacedDigit())
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .frame(width: 90, alignment: .trailing)
            HStack(spacing: 4) {
                Button { model.reveal(item.path) } label: { Image(systemName: "magnifyingglass") }
                    .help("Reveal in Finder")
                if case .folder(let n) = item.target {
                    Button { model.locate(n, game: game) } label: { Image(systemName: "map") }
                        .help("Show on the map")
                }
                Button("Slay") {
                    switch item.target {
                    case .folder(let n): model.pending = .folder(n)
                    case .file(let f): model.pending = .file(f)
                    }
                }
                .disabled(!slayable)
                .help(slayable ? "Move to Trash" : "Handle this one outside the app (see the note)")
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(hot ? Color.track : .clear))
        .offset(x: dying ? 60 : 0)
        .opacity(dying ? 0 : 1)
        .onHover { inside in
            hot = inside
            if inside { Sound.shared.play(.hover(tier)) }
        }
        .contextMenu {
            Button("Reveal in Finder") { model.reveal(item.path) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.path, forType: .string)
            }
        }
    }
}

// MARK: - Theme picker

struct ThemePicker: View {
    @EnvironmentObject var game: Game
    var compact = false

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: compact ? 4 : 2), spacing: 8) {
            ForEach(Theme.allCases) { t in
                let selected = t == game.theme
                Button { game.setTheme(t) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6).fill(t.sea)
                            HStack(spacing: 2) {
                                ForEach(0..<5, id: \.self) { k in
                                    RoundedRectangle(cornerRadius: 2).fill(Color.dyn(t.ramp.light[k], t.ramp.dark[k]))
                                }
                            }
                            .padding(5)
                            HStack(spacing: -4) {
                                ForEach([MonsterKind.microbe, .ogre, .titan], id: \.rawValue) { k in
                                    MonsterGlyph(kind: k, size: compact ? 26 : 30, theme: t)
                                }
                            }
                        }
                        .frame(height: compact ? 44 : 50)
                        Text("\(t.emblem) \(t.name)").font(.subheadline.weight(.semibold))
                        if !compact {
                            Text(t.tagline).font(.caption).foregroundStyle(Color.inkSecondary)
                                .lineLimit(2, reservesSpace: true)
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.track.opacity(selected ? 0.9 : 0.35)))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(selected ? Color.inkPrimary : .clear, lineWidth: 2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(t.tagline)
                .accessibilityLabel("\(t.name) theme\(selected ? ", selected" : "")")
            }
        }
    }
}

// MARK: - Updates

/// Appears in the top bar only when there's something to do.
struct UpdateBadge: View {
    @EnvironmentObject var updater: Updater

    var body: some View {
        switch updater.state {
        case .available(let r), .manual(let r, _):
            badge("⬆️ \(r.version)", help: "Storage Sweep \(r.version) is available")
        case .downloading(let p):
            ProgressView(value: p).frame(width: 40).help("Downloading the update…")
        case .ready(let r):
            badge("⬆️ Restart", help: "Storage Sweep \(r.version) is ready: restart to update (or it installs when you quit)")
        default:
            EmptyView()
        }
    }

    private func badge(_ title: String, help: String) -> some View {
        Button(title) { updater.showSheet = true }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .help(help)
    }
}

struct UpdateSheet: View {
    @EnvironmentObject var updater: Updater
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text("You have version \(Updater.current).").font(.callout).foregroundStyle(Color.inkSecondary)
                }
            }
            content
        }
        .padding(20)
        .frame(width: 420)
    }

    private var title: String {
        switch updater.state {
        case .checking: "Checking for updates…"
        case .upToDate, .idle: "You're up to date"
        case .available(let r): "Storage Sweep \(r.version) is available"
        case .downloading: "Downloading the update…"
        case .ready(let r): "Storage Sweep \(r.version) is ready to install"
        case .manual(let r, _): "Storage Sweep \(r.version) is downloaded"
        case .failed: "Couldn't update"
        }
    }

    @ViewBuilder private var content: some View {
        switch updater.state {
        case .checking:
            ProgressView().controlSize(.small)
        case .upToDate, .idle:
            buttons { Button("OK") { dismiss() }.keyboardShortcut(.defaultAction) }
        case .available(let r):
            notes(r)
            Text("\(Fmt.bytes(UInt64(r.size))) · signed by the publisher and checked before installing")
                .font(.caption).foregroundStyle(Color.inkSecondary)
            buttons {
                Button("Skip This Version") { updater.skip(r) }
                Spacer()
                Button("Later") { dismiss() }
                Button("Download & Install") { Task { await updater.download(r) } }.keyboardShortcut(.defaultAction)
            }
        case .downloading(let p):
            ProgressView(value: p)
            Text("\(Int(p * 100))%").font(.caption.monospacedDigit()).foregroundStyle(Color.inkSecondary)
        case .ready(let r):
            notes(r)
            Text("Your progress, heroes and settings stay as they are.").font(.caption).foregroundStyle(Color.inkSecondary)
            buttons {
                Button("Install When I Quit") { dismiss() }
                Spacer()
                Button("Restart Now") { updater.install(relaunch: true) }.keyboardShortcut(.defaultAction)
            }
        case .manual(_, let dmg):
            Text("Storage Sweep is running from a place it can't update itself (the disk image, or Downloads before it was moved). Drag the new version into Applications, replacing the old one.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            buttons {
                Button("Close") { dismiss() }
                Spacer()
                Button("Open the New Version") { updater.openDownloadedDisk(dmg) }.keyboardShortcut(.defaultAction)
            }
        case .failed(let message):
            Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
            buttons {
                Button("Close") { dismiss() }
                Spacer()
                Button("Try Again") { Task { await updater.check(userInitiated: true) } }.keyboardShortcut(.defaultAction)
            }
        }
    }

    @ViewBuilder private func notes(_ r: Release) -> some View {
        if !r.notes.isEmpty {
            ScrollView {
                Text(r.notes).font(.callout).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(maxHeight: 160)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.track.opacity(0.5)))
        }
    }

    private func buttons<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        HStack { v() }.padding(.top, 4)
    }
}

struct UpdateSettings: View {
    @EnvironmentObject var updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Updates").font(.headline)
                Spacer()
                Text("Version \(Updater.current)").font(.caption).foregroundStyle(Color.inkSecondary)
            }
            Toggle("Check for updates automatically", isOn: $updater.autoCheck)
            Toggle("Download and install updates automatically", isOn: $updater.autoInstall)
                .disabled(!updater.autoCheck)
            HStack {
                Button("Check Now") { Task { await updater.check(userInitiated: true) } }
                if let last = updater.lastCheck {
                    Text("Last checked \(last.formatted(.relative(presentation: .named)))")
                        .font(.caption).foregroundStyle(Color.inkSecondary)
                }
            }
            Text("Checking only asks downloads.unclejabs.com for the latest version number. Nothing about your files is sent.")
                .font(.caption).foregroundStyle(Color.inkSecondary)
        }
    }
}
