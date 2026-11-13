import SwiftUI

/// A world theme: palette, monsters, names, spells, sounds and ambience.
/// Every tier ramp below is a validated one-hue ordinal ramp (light mode darkens per tier,
/// dark mode lightens), checked against both the window and the theme's own sea.
enum Theme: String, CaseIterable, Identifiable {
    case fantasy, kingdoms, anime, futuristic

    /// The active theme. Set by `Game.theme`; read wherever drawing needs it.
    nonisolated(unsafe) static var current: Theme =
        Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .fantasy

    var id: String { rawValue }
    private var i: Int { Theme.allCases.firstIndex(of: self)! }

    var name: String { ["Fantasy", "Westeros", "Pirates & Hunters", "Futuristic"][i] }
    var emblem: String { ["🧙", "🐺", "🏴‍☠️", "🤖"][i] }
    var tagline: String {
        [
            "Islands, dragons and spellcraft",
            "Game of Thrones fan theme: Winterfell, the Wall and the Night King",
            "One Piece × Hunter x Hunter fan theme: Haki, Nen and the Grand Line",
            "Neon grids, rogue drones and AI cores",
        ][i]
    }
    /// Fan themes borrow names from their source; the app makes no claim to them.
    var credit: String? {
        [nil,
         "Fan theme. Not affiliated with HBO or George R. R. Martin.",
         "Fan theme. Not affiliated with Eiichiro Oda, Yoshihiro Togashi, Shueisha or Toei Animation.",
         nil][i]
    }

    // MARK: Palette (light, dark)

    var ramp: (light: [UInt32], dark: [UInt32]) {
        switch self {
        case .fantasy: ([0x8bc06e, 0x68a74f, 0x4a8d3e, 0x317030, 0x1b501d], [0x30602b, 0x3b7834, 0x4b913f, 0x68aa55, 0x90c674])
        case .kingdoms: ([0xbfa27a, 0xa07f58, 0x7f5f3d, 0x5e4327, 0x3d2a17], [0x6e5032, 0x86653f, 0xa07c52, 0xbb9a6e, 0xd6bc94])
        case .anime: ([0xe98fb3, 0xd96b98, 0xc04a7c, 0x9b3062, 0x6e1d45], [0x8e2c5e, 0xa83a70, 0xc45087, 0xda74a2, 0xeea0c3])
        case .futuristic: ([0x3fb0c6, 0x2394ad, 0x137790, 0x0a5a6e, 0x053e4c], [0x0f6273, 0x15808f, 0x1f9fae, 0x3bbccb, 0x74dbe6])
        }
    }

    private func pick(_ v: [(UInt32, UInt32)]) -> Color { let p = v[i]; return .dyn(p.0, p.1) }
    var sea: Color { pick([(0x3f7db4, 0x07111c), (0x4d6273, 0x0c1219), (0x237396, 0x0b1324), (0xe6eef6, 0x05070f)]) }
    var shallows: Color { pick([(0x6a9cc9, 0x10283f), (0x6d8293, 0x1b2833), (0x4f9cbd, 0x15263f), (0xcddbe8, 0x0a1426)]) }
    var wave: Color { pick([(0x8db7dc, 0x1d3a57), (0x8a9cab, 0x2a3a48), (0x8fd0e8, 0x22385a), (0xb9cddf, 0x12233d)]) }
    var river: Color { pick([(0x3f7db4, 0x143a5c), (0x4d6273, 0x1d3040), (0x237396, 0x1a3b66), (0x2394ad, 0x1f9fae)]) }
    var sand: Color { pick([(0xe3d3a8, 0x4a4232), (0xd9cbb0, 0x3e3528), (0xf4e3c8, 0x4a3b42), (0xd6dde5, 0x1b2230)]) }
    /// Spell rings, glows and the futuristic neon edge.
    var accent: Color { pick([(0xb38cff, 0xb38cff), (0x9fb3c2, 0xe8eef2), (0xff8fc8, 0xff8fc8), (0x0a93ad, 0x38f2ff)]) }
    var trail: Color { pick([(0xffd34d, 0xffd34d), (0xffd34d, 0xffd34d), (0xff6fae, 0xffb3d9), (0xd61fc4, 0xff3df2)]) }
    var fireGlow: Color { pick([(0xff9500, 0xff9500), (0xff5a1f, 0xff6a2a), (0xffb02e, 0xffc04d), (0x0a93ad, 0x38f2ff)]) }

    // MARK: Map style

    /// How much the noise warp bends borders: the futuristic grid stays nearly straight.
    var warp: Double { [1, 1, 1.1, 0.12][i] }
    var borderDash: [CGFloat] { [[5, 3], [3, 2], [1.5, 4], []][i] }
    var waveGlyph: String? { ["〰", "〰", "〜", nil][i] }
    var showsGrid: Bool { self == .futuristic }
    var fireGlyph: String { ["🔥", "🔥", "💥", "⚡"][i] }
    var ambient: Ambient { [.fireflies, .snow, .petals, .data][i] }
    enum Ambient { case fireflies, snow, petals, data }

    /// Place-name lettering for the map.
    func label(_ s: String, size: CGFloat, weight: Font.Weight = .semibold) -> Text {
        switch self {
        case .fantasy: Text(s).font(.system(size: size, weight: weight, design: .serif)).italic()
        case .kingdoms: Text(s.uppercased()).font(.system(size: size * 0.82, weight: .bold, design: .serif)).tracking(0.8)
        case .anime: Text(s).font(.system(size: size, weight: .bold, design: .rounded))
        case .futuristic: Text(s.uppercased()).font(.system(size: size * 0.85, weight: weight, design: .monospaced)).tracking(0.8)
        }
    }

    // MARK: Names

    var tierNames: [String] {
        [["Microbe", "Gremlin", "Ogre", "Dragon", "Titan"],
         ["Crow", "Gold Cloak", "The Mountain", "Drogon", "Night King"],
         ["Den Den Mushi", "Kiriko", "Wano Oni", "Pacifista", "Sea King"],
         ["Glitch", "Drone", "Sentinel", "Mech", "Overmind"]][i]
    }
    var tierEmoji: [String] {
        [["🦠", "👾", "👹", "🐉", "🗿"], ["🐦‍⬛", "🪙", "⚔️", "🐉", "❄️"],
         ["🐌", "🦊", "👹", "🤖", "🐉"], ["👾", "🛸", "🤖", "🦾", "🧠"]][i]
    }
    var terrain: [String] {
        [["Meadow", "Woods", "Forest", "Highlands", "Peaks"],
         ["The Reach", "Kingswood", "Westerlands", "Crownlands", "Beyond the Wall"],
         ["East Blue isles", "Jungle island", "Wano sakura", "Marine fortress", "New World"],
         ["Server farms", "Grid blocks", "Arcology", "Fortress", "Core"]][i]
    }
    var scenery: [String] {
        [["🌾", "🌳", "🌲", "⛰️", "🏔️"], ["🌾", "🌲", "🪨", "🏰", "❄️"],
         ["🌴", "🎋", "🌸", "🏯", "🌋"], ["🔋", "📡", "🏙️", "🛰️", "💠"]][i]
    }
    var neutralScenery: String { ["🪨", "🪨", "🍃", "🔩"][i] }
    var realmPrefix: String { ["The Realm of", "The Seven Kingdoms of", "Island of", "Sector"][i] }
    var heroes: [String] {
        [["🧙", "🧝", "🥷", "🧚", "🦸", "🧛", "🤖", "🐱", "🦊", "🐸", "🧜", "🐲"],
         ["🐺", "🦁", "🐉", "🦌", "🐙", "🌹", "☀️", "🐟", "🦅", "🗡️", "👑", "🐴"],   // house sigils
         ["👒", "🎣", "⚡", "⚔️", "🍊", "🦌", "💀", "🃏", "⛓️", "🍖", "🤖", "🦊"],
         ["🤖", "👩‍🚀", "🧑‍🚀", "👨‍🚀", "🦾", "👽", "🛸", "🐙", "🦿", "🧬", "🚀", "👾"]][i]
    }
    var ranks: [String] {
        [["Dust Bunny", "Byte Scout", "Folder Ranger", "Cache Hunter", "Gigabyte Knight", "Storage Paladin", "Disk Archmage", "Legend of the Sweep"],
         ["Smallfolk", "Squire", "Hedge Knight", "Kingsguard", "Lord Paramount", "Warden of the North", "Hand of the King", "Lord of the Seven Kingdoms"],
         ["Cabin Boy", "Rookie Hunter", "Supernova", "Pro Hunter", "Warlord of the Sea", "Double-Star Hunter", "Emperor of the Sea", "King of the Pirates"],
         ["Script Kiddie", "Operator", "Hacker", "Sysadmin", "Architect", "Overclocker", "Ghost in the Grid", "Singularity"]][i]
    }

    // MARK: Spells: same powers, themed names

    func spell(_ s: Spell) -> (emoji: String, name: String, detail: String) {
        let table: [[(String, String, String)]] = [
            [("✨", "Reveal", "Lift the fog from every territory in this realm."),
             ("🔮", "Treasure Sense", "A golden trail leads to this realm's richest bounty."),
             ("🌀", "Teleport", "Blink to the biggest monster in this realm."),
             ("🔥", "Fireball", "Burn every ✅ safe bounty in this realm."),
             ("🏠", "Recall", "Return to the top of your world.")],
            [("🐦‍⬛", "Send Ravens", "Ravens fly to every territory and lift the fog."),
             ("🕊️", "Little Birds", "The Spider's little birds whisper where this realm's richest bounty lies."),
             ("🐺", "Warg", "Slip into your direwolf and run to the greatest foe in this realm."),
             ("🔥", "Dracarys", "Your dragon burns every ✅ safe bounty in this realm."),
             ("🏰", "Return to Winterfell", "Ride home to the top of your kingdom.")],
            [("👁️", "Observation Haki", "Sense every hidden island and lift the fog."),
             ("🔮", "En", "Spread your Nen aura to feel where the richest bounty lies."),
             ("⚡", "Godspeed", "Lightning-fast, dash to the strongest foe on this island."),
             ("✊", "Jajanken", "Rock! Smash every ✅ safe bounty on this island."),
             ("⛵", "Return to the Sunny", "Sail home to the top of your world.")],
            [("📡", "Scan", "Ping the sector and decrypt every hidden district."),
             ("🛰️", "Trace", "Plot a route to this sector's richest bounty."),
             ("🌌", "Warp", "Jump to the biggest threat in this sector."),
             ("💥", "EMP Purge", "Purge every ✅ safe bounty in this sector."),
             ("🚀", "Return to Base", "Warp back to the top of your grid.")],
        ]
        let t = table[i][s.rawValue]
        return (t.0, t.1, t.2 + (s == .fireball ? " They go to the Trash, so nothing is lost for good." : ""))
    }
}

extension Color {
    /// Black or white ink, whichever reads better on a theme fill in the current appearance.
    static func inkOn(light: UInt32, dark: UInt32) -> Color {
        func lum(_ c: UInt32) -> Double {
            func ch(_ v: UInt32) -> Double {
                let s = Double(v & 0xff) / 255
                return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * ch(c >> 16) + 0.7152 * ch(c >> 8) + 0.0722 * ch(c)
        }
        let ink = { (c: UInt32) -> UInt32 in lum(c) > 0.18 ? 0x0b0b0b : 0xffffff }
        return .dyn(ink(light), ink(dark))
    }
}
