import Foundation

/// Fantasy place names for folders. Deterministic: the same folder always gets the same name.
enum Lore {
    private static let landmarks: [String: String] = [
        "library": "The Great Archive",
        "caches": "Caverns of Echoes",
        "cache": "Echo Grotto",
        "downloads": "Port of Arrivals",
        "documents": "The Scriptorium",
        "desktop": "The Workbench",
        "pictures": "Gallery of Visions",
        "movies": "Theatre of Dreams",
        "music": "The Bardic Halls",
        "applications": "Guild of Artificers",
        "projects": "The Forge",
        "developer": "Tinkerer's Den",
        "logs": "Hall of Records",
        "containers": "The Jar Fields",
        "group containers": "The Shared Jars",
        "application support": "Quartermaster's Keep",
        "mobile documents": "Cloud Citadel",
        "mail": "Raven Post",
        "public": "Town Square",
        "node_modules": "The Endless Thicket",
        ".git": "Chronicle Vault",
        ".trash": "Sea of Forgotten Things",
        ".npm": "Packrat's Burrow",
        ".cache": "Hoarder's Attic",
        ".ssh": "Keymaster's Lock",
        ".docker": "Harbour of Crates",
        "com.docker.docker": "Harbour of Crates",
        ".ollama": "Oracle's Grove",
        "models": "Hall of Oracles",
        "deriveddata": "Smithy Ashes",
        "venv": "Serpent's Den",
        ".venv": "Serpent's Den",
        "target": "Rust Forge",
        "build": "Builder's Yard",
        "dist": "The Distillery",
        ".next": "Next Frontier",
        "go": "Gopher Warrens",
        "pkg": "Parcel Depot",
        "src": "The Wellspring",
        "users": "Commons of Folk",
        "system": "The Clockwork Core",
    ]

    // %@ is the folder's own name, tidied up
    private static let forms: [[String]] = [
        ["Meadows of %@", "%@ Downs", "%@ Fields", "Little %@"],        // microbe
        ["%@ Woods", "Glade of %@", "%@ Hollow", "%@ Copse"],           // gremlin
        ["Forest of %@", "%@ Weald", "Deepwood %@", "%@ Wildwood"],     // ogre
        ["%@ Highlands", "Crags of %@", "%@ Ridge", "Dragonback %@"],   // dragon
        ["Peaks of %@", "Mount %@", "%@ Spires", "Throne of %@"],       // titan
        ["%@ Isles", "%@ Shoals", "%@ Reef"],                           // not a folder
    ]
    private static let veils = ["Veiled", "Secret", "Hidden", "Shrouded"]

    static func fantasyName(for name: String, tier: Tier?) -> String {
        if let known = landmarks[name.lowercased()] { return known }
        let h = name.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        let tidy = name
            .replacingOccurrences(of: "[._\\-~]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
            .split(separator: " ").prefix(3)
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
        let base = tidy.isEmpty ? name : tidy
        let options = forms[tier?.rawValue ?? 5]
        let place = options[Int(h % UInt64(options.count))].replacingOccurrences(of: "%@", with: base)
        return name.hasPrefix(".") ? "\(veils[Int((h / 7) % UInt64(veils.count))]) \(place)" : place
    }
}
