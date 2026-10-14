import Foundation

/// Themed place names for folders. Deterministic: a folder always gets the same name in a theme.
enum Lore {
    private static let landmarks: [Theme: [String: String]] = [
        .fantasy: [
            "library": "The Great Archive", "caches": "Caverns of Echoes", "cache": "Echo Grotto",
            "downloads": "Port of Arrivals", "documents": "The Scriptorium", "desktop": "The Workbench",
            "pictures": "Gallery of Visions", "movies": "Theatre of Dreams", "music": "The Bardic Halls",
            "applications": "Guild of Artificers", "projects": "The Forge", "developer": "Tinkerer's Den",
            "logs": "Hall of Records", "containers": "The Jar Fields", "group containers": "The Shared Jars",
            "application support": "Quartermaster's Keep", "mobile documents": "Cloud Citadel",
            "mail": "Raven Post", "public": "Town Square", "node_modules": "The Endless Thicket",
            ".git": "Chronicle Vault", ".trash": "Sea of Forgotten Things", ".npm": "Packrat's Burrow",
            ".cache": "Hoarder's Attic", ".ssh": "Keymaster's Lock", ".docker": "Harbour of Crates",
            "com.docker.docker": "Harbour of Crates", ".ollama": "Oracle's Grove", "models": "Hall of Oracles",
            "deriveddata": "Smithy Ashes", "venv": "Serpent's Den", ".venv": "Serpent's Den",
            "target": "Rust Forge", "build": "Builder's Yard", "dist": "The Distillery", ".next": "Next Frontier",
            "go": "Gopher Warrens", "pkg": "Parcel Depot", "src": "The Wellspring", "users": "Commons of Folk",
            "system": "The Clockwork Core",
        ],
        .kingdoms: [   // Game of Thrones fan theme
            "library": "The Citadel", "caches": "The Crypts of Winterfell", "cache": "The Crypts",
            "downloads": "Blackwater Bay", "documents": "Oldtown", "desktop": "The Small Council",
            "pictures": "The Painted Table", "movies": "The Mummers of Braavos", "music": "The Rains of Castamere",
            "applications": "The Iron Bank of Braavos", "projects": "The Red Keep", "developer": "Qyburn's Workshop",
            "logs": "The Maesters' Ledgers", "application support": "Castle Black", "mail": "The Rookery",
            "node_modules": "The Haunted Forest", ".git": "The Weirwood Net", ".trash": "Flea Bottom",
            ".npm": "Harrenhal", ".cache": "The Crypts", "users": "The Seven Kingdoms", "system": "The Iron Throne",
            "public": "The Dragonpit", "src": "The Godswood", "containers": "The Free Cities",
            "group containers": "Essos", "deriveddata": "The Ruins of Valyria", ".docker": "The Iron Islands",
            "com.docker.docker": "The Iron Islands", "models": "The House of Black and White",
            ".ollama": "The Three-Eyed Raven's Cave", "venv": "Dorne", ".venv": "Dorne", "go": "The Neck",
            "build": "The Wall", "target": "The Forge of Qohor",
        ],
        .anime: [      // One Piece × Hunter x Hunter fan theme
            "library": "Ohara", "caches": "Impel Down", "cache": "Impel Down", "downloads": "Water 7",
            "documents": "The Poneglyphs", "desktop": "Thousand Sunny", "pictures": "Skypiea",
            "movies": "Heavens Arena", "music": "Soul King Stage", "applications": "Hunter Association HQ",
            "projects": "Whale Island", "developer": "Vegapunk's Lab", "logs": "Log Pose",
            "node_modules": "Greed Island", ".git": "Zoldyck Mansion", ".trash": "Meteor City",
            ".npm": "Yorknew City", ".cache": "Sabaody Archipelago", "users": "East Blue", "system": "Mary Geoise",
            "mail": "News Coo Post", "public": "Dawn Island", "src": "Laugh Tale", "application support": "Marineford",
            "containers": "Fishman Island", "models": "Egghead", ".ollama": "Egghead", "deriveddata": "Enies Lobby",
            "venv": "Kukuroo Mountain", ".venv": "Kukuroo Mountain", "build": "Galley-La Docks",
        ],
        .futuristic: [
            "library": "Core Library", "caches": "Cache Vaults", "cache": "Cache Vault",
            "downloads": "Uplink Port", "documents": "Archive Node", "desktop": "Command Deck",
            "pictures": "Holo Gallery", "movies": "Media Grid", "music": "Synth District",
            "applications": "App Foundry", "projects": "R&D Labs", "developer": "Dev Bay",
            "logs": "Log Stacks", "node_modules": "Dependency Sprawl", ".git": "Version Vault",
            ".trash": "The Recycler", "users": "Habitat Ring", "system": "The Kernel", "mail": "Comms Relay",
            ".npm": "Package Depot", ".docker": "Container Docks", "com.docker.docker": "Container Docks",
        ],
    ]

    // %@ is the folder's own name, tidied up. One row per tier, then one for non-folders.
    private static let forms: [Theme: [[String]]] = [
        .fantasy: [["Meadows of %@", "%@ Downs", "%@ Fields", "Little %@"],
                   ["%@ Woods", "Glade of %@", "%@ Hollow", "%@ Copse"],
                   ["Forest of %@", "%@ Weald", "Deepwood %@", "%@ Wildwood"],
                   ["%@ Highlands", "Crags of %@", "%@ Ridge", "Dragonback %@"],
                   ["Peaks of %@", "Mount %@", "%@ Spires", "Throne of %@"],
                   ["%@ Isles", "%@ Shoals", "%@ Reef"]],
        .kingdoms: [["%@ Village", "The Inn at %@", "%@ Crossroads"],
                    ["%@wood", "The %@ Forest", "Kingswood %@"],
                    ["%@ Hills", "%@ Hold", "%@ Tower"],
                    ["House %@", "%@ Keep", "Castle %@"],
                    ["%@ Beyond the Wall", "The Frozen %@", "Fist of %@"],
                    ["The %@ Isles", "%@ Stepstones"]],
        .anime: [["%@ Village", "%@ Port", "Little %@"],
                 ["%@ Island", "%@ Jungle", "%@ Archipelago"],
                 ["Wano %@", "%@ Kingdom", "%@ Garden"],
                 ["Fort %@", "%@ Tower", "%@ Arena"],
                 ["%@ of the New World", "Dark Continent %@", "%@ Volcano"],
                 ["%@ Islands", "%@ Reef"]],
        .futuristic: [["Node %@", "%@ Block", "Sub-%@"],
                      ["%@ District", "Grid %@", "%@ Sector"],
                      ["%@ Arcology", "Neo %@", "%@ Complex"],
                      ["%@ Citadel", "Fort %@", "%@ Spire"],
                      ["%@ Core", "Prime %@", "%@ Nexus"],
                      ["%@ Shards", "%@ Debris"]],
    ]
    private static let veils: [Theme: [String]] = [
        .fantasy: ["Veiled", "Secret", "Hidden", "Shrouded"],
        .kingdoms: ["Faceless", "Sealed", "Forbidden", "Hidden"],
        .anime: ["Secret", "Cursed", "Hidden", "Forbidden"],
        .futuristic: ["Encrypted", "Hidden", "Dark", "Shadow"],
    ]

    static func placeName(for name: String, tier: Tier?, theme: Theme = .current) -> String {
        if let known = landmarks[theme]?[name.lowercased()] { return known }
        let h = name.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        let tidy = name
            .replacingOccurrences(of: "[._\\-~]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
            .split(separator: " ").prefix(3)
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
        let base = tidy.isEmpty ? name : tidy
        let options = forms[theme]![tier?.rawValue ?? 5]
        let place = options[Int(h % UInt64(options.count))].replacingOccurrences(of: "%@", with: base)
        let veil = veils[theme]!
        return name.hasPrefix(".") ? "\(veil[Int((h / 7) % UInt64(veil.count))]) \(place)" : place
    }
}
