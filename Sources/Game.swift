import SwiftUI
import AppKit

/// Monster class of a folder, by how big it is under the active metric.
enum Tier: Int, CaseIterable {
    case microbe, gremlin, ogre, dragon, titan

    init(bytes: UInt64) {
        self = Tier(value: Double(bytes), metric: .size)
    }

    init(_ node: Node, metric: Metric) {
        self = Tier(value: metric.value(node), metric: metric)
    }

    private init(value v: Double, metric: Metric) {
        let cuts: [Double] = metric == .size
            ? [100e6, 1e9, 10e9, 50e9]          // bytes
            : [1_000, 10_000, 50_000, 200_000]  // files
        self = Tier(rawValue: cuts.firstIndex { v < $0 } ?? 4)!
    }

    var emoji: String { Theme.current.tierEmoji[rawValue] }
    var title: String { Theme.current.tierNames[rawValue] }

    /// The theme's ordinal ramp, used everywhere a tier has a colour (map, bars, badges).
    var fill: Color {
        let r = Theme.current.ramp
        return .dyn(r.light[rawValue], r.dark[rawValue])
    }

    var ink: Color {
        let r = Theme.current.ramp
        return .inkOn(light: r.light[rawValue], dark: r.dark[rawValue])
    }

    var kind: MonsterKind { MonsterKind(rawValue: rawValue)! }
}

struct Achievement: Identifiable {
    let id: String, emoji: String, title: String, detail: String

    static let all: [Achievement] = [
        .init(id: "first_scan", emoji: "🧭", title: "Cartographer", detail: "Complete your first scan"),
        .init(id: "explorer", emoji: "🥾", title: "Explorer", detail: "Visit 25 different folders"),
        .init(id: "deep_diver", emoji: "🤿", title: "Deep Diver", detail: "Drill 8 levels deep"),
        .init(id: "dragon", emoji: "🐉", title: "Dragon Spotter", detail: "Find a folder over 10 GB"),
        .init(id: "titan", emoji: "🗿", title: "Titan Spotter", detail: "Find a folder over 50 GB"),
        .init(id: "hoarder", emoji: "📚", title: "Hoard Finder", detail: "Find a folder with 100,000+ files"),
        .init(id: "first_blood", emoji: "⚔️", title: "First Blood", detail: "Slay your first folder"),
        .init(id: "sweep_1g", emoji: "🧹", title: "Clean Sweep", detail: "Reclaim 1 GB"),
        .init(id: "sweep_10g", emoji: "✨", title: "Tidy Legend", detail: "Reclaim 10 GB"),
        .init(id: "sweep_100g", emoji: "🏆", title: "Disk Whisperer", detail: "Reclaim 100 GB"),
        .init(id: "quest", emoji: "📜", title: "Questor", detail: "Finish a daily quest"),
        .init(id: "bounty", emoji: "💰", title: "Bounty Hunter", detail: "Claim a bounty from the board"),
        .init(id: "walker", emoji: "🗺️", title: "World Walker", detail: "Discover 100 regions on foot"),
        .init(id: "archmage", emoji: "🔮", title: "Archmage", detail: "Cast 25 spells"),
        .init(id: "namer", emoji: "✒️", title: "Mapmaker", detail: "Give a territory a name of your own"),
    ]
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let emoji: String, title: String, subtitle: String
    var sound: Sound.Sfx? = nil
}

@MainActor
final class Game: ObservableObject {
    private let d = UserDefaults.standard

    @Published private(set) var xp: Int
    @Published private(set) var reclaimed: UInt64
    @Published private(set) var unlocked: Set<String>
    @Published private(set) var questBytes: UInt64
    @Published var toast: Toast?
    @Published var confetti: Date?

    // Imagination: who you are and what the lands are called
    @Published var hero: String { didSet { d.set(hero, forKey: "hero.\(theme.rawValue)") } }
    @Published var theme: Theme {
        didSet {
            d.set(hero, forKey: "hero.\(oldValue.rawValue)")      // keep the hero chosen for the old theme
            Theme.current = theme
            d.set(theme.rawValue, forKey: "theme")
            hero = d.string(forKey: "hero.\(theme.rawValue)") ?? theme.heroes[0]
        }
    }
    @Published var heroName: String { didSet { d.set(heroName, forKey: "heroName") } }
    @Published var fantasyNames: Bool { didSet { d.set(fantasyNames, forKey: "fantasyNames") } }
    @Published private(set) var customNames: [String: String]

    /// Items this app moved to the Trash (path inside the Trash → bytes), until the Trash is emptied.
    @Published private(set) var trashed: [String: Double]
    var trashBytes: UInt64 { UInt64(trashed.values.reduce(0, +)) }
    private var trashTimer: Timer?


    @Published private(set) var seen: Set<String>
    private var questDay: String
    private var queue: [Toast] = []

    static let questGoal: UInt64 = 1_000_000_000

    init() {
        xp = d.integer(forKey: "xp")
        reclaimed = UInt64(d.double(forKey: "reclaimed"))
        unlocked = Set(d.stringArray(forKey: "unlocked") ?? [])
        seen = Set(d.stringArray(forKey: "visited") ?? [])
        questDay = Self.today
        questBytes = d.string(forKey: "questDay") == questDay ? UInt64(d.double(forKey: "questBytes")) : 0
        theme = Theme.current
        // each theme remembers its own hero (the pre-themes "hero" key belongs to Fantasy)
        hero = d.string(forKey: "hero.\(Theme.current.rawValue)")
            ?? (Theme.current == .fantasy ? d.string(forKey: "hero") : nil) ?? Theme.current.heroes[0]
        heroName = d.string(forKey: "heroName") ?? "Sweeper"
        fantasyNames = d.object(forKey: "fantasyNames") as? Bool ?? true
        customNames = d.dictionary(forKey: "customNames") as? [String: String] ?? [:]
        trashed = d.dictionary(forKey: "trashed") as? [String: Double] ?? [:]

        refreshTrash()
        trashTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTrash() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTrash() }
        }
    }

    // MARK: Names

    /// What a territory is called on the map: your own name, else a fantasy name, else the folder name.
    func displayName(path: String?, name: String, tier: Tier?) -> String {
        if let path, let custom = customNames[path] { return custom }
        return fantasyNames ? Lore.placeName(for: name, tier: tier, theme: theme) : name
    }

    func customName(for path: String) -> String? { customNames[path] }

    func setTheme(_ t: Theme) {
        guard t != theme else { return }
        withAnimation(.easeInOut(duration: 0.3)) { theme = t }
        Sound.shared.play(.discover)
        show(Toast(emoji: t.emblem, title: "\(t.name) world", subtitle: t.tagline))
    }

    func rename(_ path: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { customNames[path] = nil } else { customNames[path] = trimmed; unlock("namer") }
        d.set(customNames, forKey: "customNames")
    }

    // MARK: Trash

    func noteTrashed(_ url: URL?, bytes: UInt64) {
        guard let url else { return }
        trashed[url.path] = Double(bytes)
        d.set(trashed, forKey: "trashed")
    }

    /// Forget items that are no longer in the Trash (emptied or put back).
    func refreshTrash() {
        let gone = trashed.keys.filter { path in
            var st = stat()
            return lstat(path, &st) != 0 && errno == ENOENT
        }
        guard !gone.isEmpty else { return }
        for g in gone { trashed[g] = nil }
        d.set(trashed, forKey: "trashed")
    }

    func noteSpell(total: Int) {
        if total >= 25 { unlock("archmage") }
    }

    // MARK: Levels

    var level: Int { Int((Double(xp) / 50).squareRoot()) + 1 }
    private func xpFor(level l: Int) -> Int { 50 * (l - 1) * (l - 1) }
    var levelProgress: Double {
        let lo = xpFor(level: level), hi = xpFor(level: level + 1)
        return Double(xp - lo) / Double(hi - lo)
    }
    var xpToNext: Int { xpFor(level: level + 1) - xp }

    var rank: String {
        let ranks = theme.ranks
        return ranks[min(ranks.count - 1, (level - 1) / 3)]
    }

    var questDone: Bool { questBytes >= Self.questGoal }

    // MARK: Events

    func scanned(_ root: Node) {
        var biggest: UInt64 = 0, mostFiles = 0
        root.walk { n in
            guard n !== root else { return }
            biggest = max(biggest, n.size)
            mostFiles = max(mostFiles, n.files)
        }
        award(25 + min(75, root.files / 20_000), reason: nil)
        unlock("first_scan")
        if biggest >= 10_000_000_000 { unlock("dragon") }
        if biggest >= 50_000_000_000 { unlock("titan") }
        if mostFiles >= 100_000 { unlock("hoarder") }
        save()
    }

    func visit(_ node: Node) {
        if node.depth >= 8 { unlock("deep_diver") }
        guard !seen.contains(node.path) else { return }
        seen.insert(node.path)
        award(2, reason: nil)
        if seen.count >= 25 { unlock("explorer") }
        save()
    }

    func isExplored(_ path: String) -> Bool { seen.contains(path) }

    /// Walking into a region for the first time lifts its fog. Returns true if it was new.
    func discover(_ path: String) -> Bool {
        guard !seen.contains(path) else { return false }
        seen.insert(path)
        award(3, reason: nil)
        if seen.count >= 25 { unlock("explorer") }
        if seen.count >= 100 { unlock("walker") }
        save()
        return true
    }

    /// One or more things moved to the Trash. `sizes` holds each item's size so XP stays per-monster.
    func slain(_ sizes: [UInt64], bounty: Bool = false) {
        guard !sizes.isEmpty else { return }
        let bytes = sizes.reduce(0, +)
        let tier = Tier(bytes: sizes.max()!)
        if questDay != Self.today { questDay = Self.today; questBytes = 0 }
        let wasQuestDone = questDone
        reclaimed += bytes
        questBytes += bytes
        let gained = sizes.reduce(0) { $0 + Self.xp(forBytes: $1) } + (bounty ? 10 * sizes.count : 0)
        award(gained, reason: Toast(emoji: sizes.count == 1 ? tier.emoji : "🧹",
                                    title: sizes.count == 1 ? "\(tier.title) slain!" : "Swept \(sizes.count) monsters!",
                                    subtitle: "+\(gained) XP · \(Fmt.bytes(bytes)) to the Trash"))
        unlock("first_blood")
        if bounty { unlock("bounty") }
        if reclaimed >= 1_000_000_000 { unlock("sweep_1g") }
        if reclaimed >= 10_000_000_000 { unlock("sweep_10g") }
        if reclaimed >= 100_000_000_000 { unlock("sweep_100g") }
        if !wasQuestDone && questDone {
            award(100, reason: Toast(emoji: "📜", title: "Daily quest complete", subtitle: "+100 XP bonus", sound: .quest))
            unlock("quest")
        }
        save()
    }

    static func xp(forBytes bytes: UInt64) -> Int {
        max(5, Int(bytes / 50_000_000)) * (Tier(bytes: bytes).rawValue + 1)
    }

    func notify(_ t: Toast) { show(t) }

    // MARK: Internals

    private func award(_ amount: Int, reason: Toast?) {
        let before = level
        xp += amount
        if let reason { show(reason) }
        if level > before {
            show(Toast(emoji: "⬆️", title: "Level \(level)!", subtitle: "\(rank) · \(xpToNext) XP to level \(level + 1)",
                       sound: .levelUp))
            confetti = Date()
        }
    }

    private func unlock(_ id: String) {
        guard !unlocked.contains(id), let a = Achievement.all.first(where: { $0.id == id }) else { return }
        unlocked.insert(id)
        xp += 30
        show(Toast(emoji: a.emoji, title: "Achievement: \(a.title)", subtitle: "\(a.detail) · +30 XP",
                   sound: .achievement))
        confetti = Date()
    }

    private func show(_ t: Toast) {
        queue.append(t)
        if toast == nil { next() }
    }

    private func next() {
        guard !queue.isEmpty else { toast = nil; return }
        toast = queue.removeFirst()
        if let sfx = toast?.sound { Sound.shared.play(sfx) }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            next()
        }
    }

    private static var today: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private func save() {
        d.set(xp, forKey: "xp")
        d.set(Double(reclaimed), forKey: "reclaimed")
        d.set(Array(unlocked), forKey: "unlocked")
        d.set(Array(seen.prefix(5000)), forKey: "visited")
        d.set(questDay, forKey: "questDay")
        d.set(Double(questBytes), forKey: "questBytes")
    }
}
