import Foundation

/// What a key offers while it is held: the finger slides to one and lifts.
public struct KeyMenu: Equatable, Sendable {
    /// Top row first, each from left to right.
    public let rows: [[String]]
    /// The one that is chosen when the finger does not move; it stands above the key.
    public let first: Place

    public struct Place: Equatable, Sendable {
        public let row: Int, column: Int
        public init(row: Int, column: Int) { (self.row, self.column) = (row, column) }
    }

    /// The system keyboard shows a menu after this long.
    public static let delay: TimeInterval = 0.5

    public subscript(_ place: Place) -> String { rows[place.row][place.column] }

    /// What the system keyboard offers on `key`, or nil if holding it does nothing.
    /// `endings` are the ones of the user's region and languages, after the general ones.
    public static func held(_ key: KeyboardKey, endings: WebEndings) -> KeyMenu? {
        switch key.id {
        case "field-.com": return endings.menu
        case "field-.": return key.offersEndings ? endings.menu : KeyMenu(rows: [[".", "\u{2026}"]], first: Place(row: 0, column: 0))
        default:
            guard case .character(let character) = key.action, let menu = menus[character] else { return nil }
            return menu
        }
    }

    /// As they are on the system's English keyboard, read from its pictures and compared choice by choice
    /// (docs/evidence/key-geometry). The key's own character is the first choice.
    private static let menus: [String: KeyMenu] = {
        var menus: [String: KeyMenu] = [:]
        for (key, rows) in [
            ("w", ["wŵ"]), ("e", ["ëéeèêěẽēėę"]), ("r", ["rř"]), ("t", ["tțťþ"]), ("y", ["ÿŷýy"]), ("u", ["ųůűũüúùuûǔū"]),
            ("i", ["įıīĩïíìiîǐ"]), ("o", ["őōõøœǒöóòoô"]), ("a", ["æãåāăą", "aàáâäǎ"]), ("s", ["sßşșśš"]), ("d", ["dďð"]),
            ("g", ["gğġ"]), ("h", ["hħ"]), ("k", ["ķk"]), ("l", ["ľļłl"]), ("z", ["zźžż"]), ("c", ["cçćčċ"]), ("n", ["ňņńñn"]),
            ("0", ["°0"]), ("-", ["-–—•"]), ("/", ["/\\"]), ("$", ["₽¥€$¢£₩"]), ("&", ["&§"]), ("\"", ["«»„“”\""]),
            (".", [".…"]), ("?", ["?¿"]), ("!", ["!¡"]), ("'", ["`‘’'"]),
        ] {
            let last = rows.count - 1
            menus[key] = KeyMenu(rows: rows.map { $0.map(String.init) }, first: Place(row: last, column: Array(rows[last]).firstIndex(of: Character(key))!))
        }
        return menus
    }()
}

/// The endings of web addresses that the user is offered: `languages` are those of the keyboards they have, as the
/// system keyboard goes by these and not by the languages of the iPhone.
public struct WebEndings: Equatable, Sendable {
    /// From the key outwards: general ones first, then those of the region and of the languages typed in.
    public let near: [String]
    /// A second row above them.
    public let far: [String]

    public init(region: String?, languages: [String]) {
        var near = [".edu", ".org"]
        if let region, region.count == 2, region.allSatisfy({ $0.isASCII && $0.isLetter }) { near.append("." + region.lowercased()) }
        let isChinese = languages.contains { $0.hasPrefix("zh-Hans") || $0.hasPrefix("zh_Hans") }
        for ending in isChinese ? [".cn", ".sg", ".中国"] : [] where !near.contains(ending) { near.append(ending) }
        self.near = near
        far = isChinese ? [".台湾", ".香港", ".澳门", ".新加坡"] : []
    }

    var menu: KeyMenu {
        guard far.isEmpty else {
            let row = near.reversed() + [".com", ".net"]
            return KeyMenu(rows: [far, row], first: .init(row: 1, column: row.count - 2))
        }
        // A few go to the right and the left in turn.
        var row = [".com"], column = 0
        for (index, ending) in ([".net"] + near).enumerated() {
            if index % 2 == 0 { row.append(ending) } else { row.insert(ending, at: 0); column += 1 }
        }
        return KeyMenu(rows: [row], first: .init(row: 0, column: column))
    }
}
