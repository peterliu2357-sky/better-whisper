import Foundation

/// What a mistyped word was meant to be. Asked when a word ends, never while it is typed.
///
/// It would rather leave a mistake than spoil a word that was right: a word that the dictionary has, that looks
/// like pinyin, a name or a code, or that has no clearly best reading stays as it is.
public struct Corrector {
    /// A dictionary of English: whether it has a word exactly as given, capitals included, and what it would offer instead.
    public struct Words {
        public var has: (String) -> Bool
        public var offers: (String) -> [String]
        public init(has: @escaping (String) -> Bool, offers: @escaping (String) -> [String]) { (self.has, self.offers) = (has, offers) }
    }

    /// What ends a word when it is typed. A hyphen, a digit or an @ goes on with it.
    public static func endsWord(_ text: String) -> Bool { text.count == 1 && " \n.,?!;:)\"\u{201D}\u{2026}".contains(text) }

    /// Replaces the last characters of the text.
    public struct Correction: Equatable, Sendable {
        public var typed: String, meant: String
        public init(typed: String, meant: String) { (self.typed, self.meant) = (typed, meant) }
    }

    private let words: Words
    /// The user's own text replacements and the names of their contacts, the key in lower case.
    public var lexicon: [String: String] = [:]
    /// Words that the user has taken back a correction of. They are right.
    public var kept: Set<String> = []

    private let ranks: [String: Int]
    private let spellings: [(word: String, letters: [UInt8], rank: Int)]

    public init(words: Words) {
        self.words = words
        var ranks: [String: Int] = [:]
        for word in everydayEnglish.split(whereSeparator: \.isWhitespace).map(String.init) where ranks[word] == nil { ranks[word] = ranks.count }
        for word in Self.alsoEveryday where ranks[word] == nil { ranks[word] = 150 }
        self.ranks = ranks
        // "leta" was meant to be "lets", which is then written with its apostrophe.
        spellings = ranks.map { ($0.key, Array($0.key.utf8), $0.value) }
            + Self.contractions.keys.filter { ranks[$0] == nil }.map { ($0, Array($0.utf8), 80) }
    }

    /// The correction of the end of `text`, where a word has just ended. `last` is the correction made where the
    /// word before this one ended, if there was one: the two may turn out to be one mistake, as in "thed og".
    public func correction(of text: String, after last: Correction? = nil) -> Correction? {
        let word = String(text.reversed().prefix { $0.isLetter || "'\u{2019}".contains($0) }.reversed())
        guard !word.isEmpty, word.allSatisfy({ $0.isASCII || $0 == "\u{2019}" }), !kept.contains(word.lowercased()) else { return nil }
        let head = text.dropLast(word.count)
        // Part of an address, a code or a name with digits.
        if let before = head.last, !before.isWhitespace, !"(\u{201C}\"\u{2018}-\u{2014}\u{2026}".contains(before) { return nil }
        let earlier = Earlier(head)
        let isFirst = earlier.word == nil
        // A contact called Will does not make every will a name.
        if let meant = lexicon[word.lowercased()], meant.lowercased() != word.lowercased() || !isKnown(word.lowercased()) { return meant == word ? nil : Correction(typed: word, meant: isFirst ? meant.withCapital : meant) }

        let lower = word.lowercased()
        // Capitals the user typed themselves mean a name or an abbreviation.
        let capitals = word.filter(\.isUppercase).count
        let isPlain = capitals == 0 || capitals == 1 && word.first!.isUppercase && isFirst || word == "I"
        guard isPlain else { return nil }
        func result(_ meant: String) -> Correction? {
            let meant = word.first!.isUppercase && meant != "lol" ? meant.withCapital : meant
            return meant == word ? nil : Correction(typed: word, meant: meant)
        }

        // Where the space could be moved after an everyday word, a first letter typed twice or together with the key
        // next to it is rather a slip in this word, and the word before stays as it is: "i nneed", "the nbaby".
        // Where two letters are left nobody can tell ("give nme"), and both words stay.
        func slipped(after before: String, movable: Bool) -> Correction?? {
            guard lower.count >= 3, !isKnown(lower) else { return nil }
            let letters = Array(lower.utf8), rest = String(lower.dropFirst())
            // After a word that is only in the dictionary the space is as likely: "bu tthen". Not in "learning sspanish".
            let everyday = ranks[before] != nil || before == "i"
            guard everyday || isKnown(before) && letters[0] == letters[1] && (ranks[before + lower.prefix(1)] ?? 9999) >= 900 else { return nil }
            guard !Self.isStretched(rest), movable && rest.count > 2 ? isKnown(rest) : ranks[rest] != nil else { return nil }
            // "A numbrella" is the one place where the n is wanted before the space.
            if before == "a", letters[0] == UInt8(ascii: "n"), "aeiou".utf8.contains(letters[1]) { return nil }
            let twice = letters[0] == letters[1], thumb = movable && "cvbnm".utf8.contains(letters[0])
            guard twice || thumb || Self.slip(letters[0], letters[1]) < 4 else { return nil }
            if movable {
                // The letter belongs to the word before where that makes the commoner word ("tea mand"), or where
                // what is left cannot follow the word as it stands: "i nthe", "a tthe", "no tthat".
                let longer = before + lower.prefix(1)
                if let rank = ranks[longer], rank < (before == "i" ? 0 : ranks[before] ?? 9999) { return nil }
                if !Self.canFollow(rest, before) { return nil }
                // "A mgoing", "a mstill": what follows "am".
                if before == "a", letters[0] == UInt8(ascii: "m"), rest.hasSuffix("ing") || Self.afterIs.contains(rest) || rest == "sure" || rest == "glad" { return nil }
            }
            // A key next to the one meant only, after any other word: the space is as likely where it makes an
            // everyday word, and it keeps every letter ("you rtime", "late rthis").
            if movable, !twice, !thumb, !["i", "a", "an", "the", "no"].contains(before), (ranks[before + lower.prefix(1)] ?? 9999) < 900 { return nil }
            // Twice, or one of the keys above the space bar, which the thumb takes along: that letter was not meant.
            if twice || thumb { return .some(rest.count > 2 ? result(rest) : nil) }
            // A key next to the one meant, where the space could be moved as well ("no tyet", "the yupdate"): nobody can tell.
            return .some(rest.count < 4 ? nil : result(rest))
        }
        // Two words at once: the space came a letter early or late, or the one before needs the one after to be told.
        if let before = last, head.hasSuffix(before.meant + " "), !before.typed.contains(" "),
           let moved = spaceMoved(before.typed.lowercased(), lower) {
            if let slip = slipped(after: before.typed.lowercased(), movable: true) { return slip }
            return Correction(typed: before.meant + " " + word, meant: before.typed.first!.isUppercase ? moved.withCapital : moved)
        }
        if let last = earlier.word, !last.isEmpty, earlier.gap == " ", !kept.contains(last.lowercased()) {
            let typed = last + " " + word
            func both(_ meant: String) -> Correction? {
                let meant = last.first!.isUppercase ? meant.withCapital : meant
                return meant == typed ? nil : Correction(typed: typed, meant: meant)
            }
            if let moved = spaceMoved(last.lowercased(), lower) {
                if let slip = slipped(after: last.lowercased(), movable: true) { return slip }
                return both(moved)
            }
            // After a stray letter the space is what went wrong. Without a reading of both together, a guess at
            // one of them would hide that: the system keyboard leaves "w ont" as it is.
            if last.count == 1, !["a", "i"].contains(last.lowercased()), last.first!.isLetter { return nil }
            if let short = Self.contraction(last.lowercased(), before: lower, startsSentence: earlier.isFirst) {
                return both(short + " " + (single(word, after: last.lowercased()) ?? word))
            }
        }
        // And without a space to move, where what is left is too long to be a word by chance: "i rtried".
        let alone = single(word, after: earlier.word?.lowercased())
        if alone.map({ ranks[$0.lowercased()] == nil && $0.lowercased() != lower }) ?? true, let before = earlier.word?.lowercased(), earlier.gap == " ", let slip = slipped(after: before, movable: false) { return slip }
        return alone.flatMap(result)
    }

    /// One word by itself, whatever is before it. Nil where it stays.
    private func single(_ word: String, after previous: String?) -> String? {
        let lower = word.lowercased()
        if lower == "i" { return "I" }
        // The system keyboard writes it small even where a sentence begins.
        if lower == "lol" { return "lol" }
        // "It lets me" is as right as "let's go": only the word after it tells, or that a sentence begins with it.
        if let short = Self.contractions[lower], lower != "lets" || previous == nil { return short }
        guard lower.count > 1, !Self.slang.contains(lower), !Self.abbreviations.contains(lower), !lower.contains(where: { "'\u{2019}".contains($0) }) else { return nil }
        if Self.names.contains(lower) { return lower.withCapital }
        if ranks[lower] != nil { return nil }
        if Self.isStretched(lower) { return nil }
        // "iff" is in the dictionary, but nobody means it.
        if !Self.hardlyMeant.contains(lower) {
            if words.has(lower) { return nil }
            // London and such: only right with a capital. Names of few letters are mistakes more often than names.
            if lower.count > 4, !Self.pinyin.contains(lower), !Self.looksLikePinyin(lower), words.has(lower.withCapital) { return lower.withCapital }
        }
        // Tim is not a slip of the finger on the way to "time", though the dictionary knows many more names than
        // anyone means: "nad" and "btu" are in it with a capital.
        if Self.givenNames.contains(lower) { return lower.withCapital }
        // Where a sentence begins, a rarer name is as likely as a mistake.
        if word.first!.isUppercase && Self.rarerNames.contains(lower) || Self.rarestNames.contains(lower) { return nil }
        return best(for: lower, after: previous)
    }

    // MARK: Near misses

    /// What a candidate may cost at most. Short words have too many neighbours to be sure of much.
    private static func most(_ count: Int) -> Double { count <= 2 ? 5 : (count == 3 ? 7 : (count == 4 ? 8.5 : 10.5)) }

    private func best(for word: String, after previous: String?) -> String? {
        let ordered = readings(of: word, after: previous)
        guard let least = ordered.first else { return nil }
        if Self.looksLikePinyin(word), least.cost > 5 { return nil }
        if Self.pinyin.contains(word), !Self.hardlyMeant.contains(word), least.cost > 3.4 { return nil }
        // Two readings that are about as likely: whoever typed it knows better.
        if ordered.count > 1, ordered[1].cost - least.cost < 0.35 { return nil }
        // A long word without its last letter is a word often enough by chance: "fastr" is not "fast".
        if word.count > 4, least.word == String(word.dropLast()), word.last != word.dropLast().last, !"cvbnm".contains(word.last!) { return nil }
        return least.word
    }

    /// What the word may have been meant to be, the likeliest first.
    func readings(of word: String, after previous: String?) -> [(word: String, cost: Double)] {
        let typed = Array(word.utf8), most = Self.most(typed.count)
        var found: [String: Double] = [:]
        func offer(_ meant: String, _ cost: Double) { if cost <= most, cost < found[meant] ?? .infinity { found[meant] = cost } }
        for (candidate, letters, rank) in spellings where abs(letters.count - typed.count) <= 1 {
            let distance = Self.distance(typed, letters, atMost: most)
            // Three letters are an abbreviation as easily as a word: "thu", "cto". Only what a finger does by itself
            // counts there, a key next to the one meant, two in the wrong order, one doubled or left out.
            // What was typed without its last letter is a word often enough by chance: "fastr", "tok".
            let cut = letters.count == typed.count - 1 && typed.starts(with: letters) && typed[typed.count - 1] != typed[typed.count - 2] && !"cvbnm".utf8.contains(typed[typed.count - 1]) && typed.count <= 4 ? 1.5 : 0
            if cut > 0 { continue }
            offer(Self.contractions[candidate] ?? candidate, distance + cut + Self.rarity(rank) - Self.fit(candidate, after: previous))
        }
        let isPinyin = Self.looksLikePinyin(word) || Self.pinyin.contains(word)
        // Asking the dictionary takes the longest, and the everyday words settle most mistakes.
        if typed.count > 3, !isPinyin, (found.values.min() ?? .infinity) > 5.6 {
            for (place, meant) in words.offers(word).prefix(6).enumerated() where meant.allSatisfy({ $0.isASCII && $0.isLetter }) && abs(meant.count - typed.count) <= 1 && !(typed.count <= 4 && meant.lowercased() == String(word.dropLast())) {
                // "iPhone" is written the same but for its capitals.
                offer(meant, Self.distance(typed, Array(meant.lowercased().utf8), atMost: most) + (meant.lowercased() == word ? 0 : ranks[meant].map(Self.rarity) ?? 5.2 + 0.5 * Double(place)))
            }
        }
        for (first, second, cost) in splits(typed) { offer(Self.joined(first, second), cost) }
        return found.map { (word: $0.key, cost: $0.value) }.sorted { ($0.cost, $0.word) < ($1.cost, $1.word) }
    }

    /// How much better a word becomes by the one before it.
    private static func fit(_ word: String, after previous: String?) -> Double {
        guard let previous else { return 0 }
        switch word {
        case "me": return ["let", "give", "tell", "show", "help", "for", "to", "with", "call", "send", "ask", "text", "of", "from", "about", "and"].contains(previous) ? 1.5 : 0
        case "try": return ["let\u{2019}s", "let's", "to", "i", "you", "we", "and", "can", "will", "please", "just"].contains(previous) ? 1.5 : 0
        case "do": return previous == "to" ? 1.5 : 0
        case "off": return ["something", "turn", "turned", "take", "day", "time", "bit", "little", "way", "log", "sign"].contains(previous) ? 2.5 : 0
        default: return 0
        }
    }

    private static func rarity(_ rank: Int) -> Double { 0.55 * log(Double(rank) + 2) }

    /// In the order of the rows; the x is in keys.
    private static let places: [(x: Double, y: Double)] = {
        var places = [(x: Double, y: Double)](repeating: (0, 0), count: 26)
        for (row, (letters, start)) in [("qwertyuiop", 0.0), ("asdfghjkl", 0.5), ("zxcvbnm", 1.5)].enumerated() {
            for (index, letter) in letters.utf8.enumerated() { places[Int(letter) - 97] = (start + Double(index), Double(row)) }
        }
        return places
    }()

    /// What it costs to have hit one key for another: little for its neighbours.
    private static func slip(_ a: UInt8, _ b: UInt8) -> Double {
        if a == b { return 0 }
        guard (97...122).contains(a), (97...122).contains(b) else { return 9 }
        let (p, q) = (places[Int(a) - 97], places[Int(b) - 97]), across = abs(p.x - q.x), down = abs(p.y - q.y)
        if down == 0, across <= 1 { return 2.2 }
        if down == 1, across <= 1 { return 3 }
        return 6
    }

    /// Wrong keys, letters missing, doubled, too many or swapped, each at its price.
    static func distance(_ typed: [UInt8], _ meant: [UInt8], atMost most: Double) -> Double {
        let n = typed.count, m = meant.count
        var two = [Double](repeating: .infinity, count: m + 1), one = two, now = two
        for j in 0...m { one[j] = j == 0 ? 0 : one[j - 1] + missing(meant, j - 1) }
        guard n > 0 else { return one[m] }
        for i in 1...n {
            now[0] = one[0] + 4.5
            var least = now[0]
            if m > 0 {
                for j in 1...m {
                    var cost = one[j - 1] + slip(typed[i - 1], meant[j - 1]) + (i == 1 && typed[0] != meant[0] ? 0.8 : 0)
                    // A letter too many: typed twice, or by a finger that also touched the neighbour.
                    let twice = i > 1 && typed[i - 1] == typed[i - 2]
                    let beside = slip(typed[i - 1], meant[j - 1]) < 4
                    // The thumb takes a key above the space bar along with the space.
                    let withSpace = i == n && j == m && n > 3 && (99...110).contains(typed[i - 1]) && "cvbnm".utf8.contains(typed[i - 1])
                    cost = min(cost, one[j] + (twice ? 2 : (beside ? 3.4 : 4.5)))
                    cost = min(cost, now[j - 1] + missing(meant, j - 1))
                    if i > 1, j > 1, typed[i - 1] == meant[j - 2], typed[i - 2] == meant[j - 1], typed[i - 1] != typed[i - 2] { cost = min(cost, two[j - 2] + 2) }
                    // Swapped, and one of the two on a neighbour as well: "sowmthing".
                    if i > 1, j > 1, typed[i - 1] != typed[i - 2] {
                        let (a, b) = (slip(typed[i - 1], meant[j - 2]), slip(typed[i - 2], meant[j - 1]))
                        if min(a, b) == 0, max(a, b) < 4 { cost = min(cost, two[j - 2] + 2.4 + max(a, b)) }
                    }
                    now[j] = cost
                    least = min(least, cost)
                }
            }
            if least > most { return .infinity }
            (two, one, now) = (one, now, two)
        }
        return one[m]
    }

    private static func missing(_ meant: [UInt8], _ at: Int) -> Double { at > 0 && meant[at] == meant[at - 1] ? 2 : 3.4 }

    // MARK: Spaces

    /// Two everyday words without the space between them, or with a letter in its place.
    private func splits(_ typed: [UInt8]) -> [(String, String, Double)] {
        guard typed.count >= 3 else { return [] }
        var found: [(String, String, Double)] = []
        func word(_ letters: ArraySlice<UInt8>) -> (String, Int)? {
            let word = String(decoding: letters, as: UTF8.self)
            // Every letter is in the list of one-letter words otherwise.
            if letters.count == 1, word != "a" && word != "i" || typed.count <= 3 { return nil }
            return ranks[word].map { (word, $0) } ?? Self.contractions[word].map { ($0, 60) }
        }
        for cut in 1..<typed.count {
            if typed.count > 4 || cut < typed.count - 1, let a = word(typed[..<cut]), let b = word(typed[cut...]) {
                // Short ones fit anywhere by chance.
                let chance = a.1 + b.1 > 500 && typed.count < 7 ? 3.0 : 0
                found.append((a.0, b.0, 3 + chance + (cut == typed.count - 1 ? 1.2 : 0) + 0.6 * (Self.rarity(a.1) + Self.rarity(b.1))))
            }
            // The keys above the space bar.
            if cut < typed.count - 1, "cvbnm".utf8.contains(typed[cut]), let a = word(typed[..<cut]), let b = word(typed[(cut + 1)...]) {
                found.append((a.0, b.0, (cut == 1 ? 4.4 : 3.2) + 0.6 * (Self.rarity(a.1) + Self.rarity(b.1))))
            }
        }
        return found
    }

    /// "thed og", "iw ont": the space one letter off.
    private func spaceMoved(_ first: String, _ second: String) -> String? {
        let before = isKnown(first), after = isKnown(second)
        guard !(before && after), second.count > 1, first.count + second.count >= 4 else { return nil }
        // A name after a word is a name after a word: "hi tim" is not "hit I'm".
        guard !Self.givenNames.contains(second), !Self.abbreviations.contains(second) else { return nil }
        // Short words fit anywhere by chance, so only the everyday ones count. A long one only has to be a word.
        func common(_ word: String) -> Bool {
            if word.count < 2 { return word == "a" || word == "i" }
            // Only where the first word is none as typed: "stillm akes". "out sgain" is not "outs gain".
            return (ranks[word] ?? 9999) < 900 || Self.contractions[word] != nil || !before && word.count > 3 && isKnown(word)
        }
        // After a word that is right, a slip inside the next one is likelier than a space in the wrong place:
        // "the nwe phone", "he rold".
        let everyday = ranks[first] != nil || first == "i"
        // "I few" is no start of a sentence, so "i fwe" is "if we".
        func follows(_ word: String) -> Bool { Self.canFollow(word.lowercased(), first) }
        if everyday, second.count >= 3, isSwapped(second), single(second, after: first).map(follows) ?? true { return nil }
        // "In ot" is "in to" before it is "I not".
        if everyday, second.count == 2, ranks[String(second.reversed())] != nil { return nil }
        func everydayWord(_ word: String) -> Bool { (ranks[word] ?? 9999) < 900 }
        // Both everyday words with the space a key later: "ar emoving" is "are moving" before it is "a removing".
        if !before, second.count > 2, everydayWord(first + second.prefix(1)), everydayWord(String(second.dropFirst())) {
            return Self.joined(first + String(second.prefix(1)), String(second.dropFirst()))
        }
        // The space a key late: "trains hould", "it hink".
        if first.count > 1 {
            let (a, b) = (String(first.dropLast()), String(first.suffix(1)) + second)
            if common(a), common(b) || !before && b.count > 4 && isKnown(b) { return Self.joined(Self.contractions[a] ?? a, Self.contractions[b] ?? b) }
        }
        if everyday, second.count >= 3, let alone = single(second, after: first), alone.count == second.count, follows(alone),
           (ranks[alone.lowercased()] ?? 9999) <= (ranks[String(second.dropFirst())] ?? 9999) { return nil }
        // And "die dhalfway": what is left of the second word is too long to be a word by chance.
        if before, second.count > 6 {
            let (a, b) = (first + String(second.prefix(1)), String(second.dropFirst()))
            if ranks[b] != nil || b.count > 6 && isKnown(b), (ranks[a] ?? 9999) < 900 || a.count > 3 && isKnown(a) { return Self.joined(a, b) }
        }
        if second.count > 1 {
            let (a, b) = (first + String(second.prefix(1)), String(second.dropFirst()))
            if common(a), common(b) { return Self.joined(Self.contractions[a] ?? a, Self.contractions[b] ?? b) }
        }
        return nil
    }

    /// Two letters next to each other the other way round make an everyday word.
    private func isSwapped(_ word: String) -> Bool {
        var letters = Array(word)
        for at in 0..<(letters.count - 1) where letters[at] != letters[at + 1] {
            letters.swapAt(at, at + 1)
            if (ranks[String(letters)] ?? 9999) < 1500 { return true }
            letters.swapAt(at, at + 1)
        }
        return false
    }

    private func isKnown(_ word: String) -> Bool {
        word.count == 1 ? word == "a" || word == "i" : ranks[word] != nil || Self.contractions[word] != nil || Self.slang.contains(word) || Self.abbreviations.contains(word) || Self.givenNames.contains(word) || Self.names.contains(word) || words.has(word)
    }

    /// Whether a word can come after i, a, an, the or no as they stand. After any other word, anything can.
    private static func canFollow(_ word: String, _ before: String) -> Bool {
        switch before {
        case "i": return afterWill.contains(word) || afterI.contains(word) || word.hasSuffix("ed") || contractions[word] != nil
        // "A error" and "an time" are not said.
        case "a": return !functionWords.contains(word) && !"aeio".contains(word.first ?? "x")
        case "an": return !functionWords.contains(word) && "aeiou".contains(word.first ?? "x")
        case "the", "no": return !functionWords.contains(word)
        default: return true
        }
    }
    private static let afterI: Set<String> = Set("am was were will would could should can cannot might may must shall do did does had has got went came saw said told took made knew thought felt found left kept gave heard meant met paid sent lost won ran sat stood read bought brought caught taught forgot wrote spoke ate drank slept woke want like love hate hope guess mean feel wish miss agree believe remember forget understand wonder suppose doubt prefer enjoy work live play run walk eat drink sleep feel hear say speak read sing help learn love really still already actually usually often sometimes too only even almost hardly barely totally literally honestly simply truly sure".split(separator: " ").map(String.init))
    private static let functionWords: Set<String> = Set("the this that these those a an my your his her our their its we you i he she it they me him us them is are was were am be been to of in on at for from with by and or but if not so do did does have has had can will would could should when where what who why how there here just now out up go about also then".split(separator: " ").map(String.init))

    private static func joined(_ first: String, _ second: String) -> String {
        func written(_ word: String) -> String { word == "i" ? "I" : (names.contains(word) ? word.withCapital : word) }
        return written(first) + " " + written(second)
    }

    // MARK: Apostrophes

    /// Without the apostrophe these are no words, or hardly ever meant.
    private static let contractions: [String: String] = {
        var all = ["im": "I\u{2019}m", "ive": "I\u{2019}ve", "lets": "let\u{2019}s", "yall": "y\u{2019}all", "oclock": "o\u{2019}clock"]
        for word in ["don", "can", "won", "isn", "aren", "wasn", "weren", "didn", "doesn", "couldn", "wouldn", "shouldn", "haven", "hasn", "hadn", "mustn", "ain"] { all[word + "t"] = word + "\u{2019}t" }
        for word in ["you", "they"] { for end in ["re", "ve", "ll", "d"] { all[word + end] = word + "\u{2019}" + end } }
        for word in ["that", "what", "there", "here", "he", "she", "who", "where", "how"] { all[word + "s"] = word + "\u{2019}s" }
        for word in ["could", "would", "should", "might", "we"] { all[word + "ve"] = word + "\u{2019}ve" }
        for word in ["that", "it", "there"] { all[word + "ll"] = word + "\u{2019}ll" }
        return all
    }()

    /// Words of their own that the next word shows to be short for two.
    private static func contraction(_ word: String, before next: String, startsSentence: Bool) -> String? {
        let isDoing = next.count > 4 && next.hasSuffix("ing")
        switch word {
        // "In its early stages", "were there any", "well let me think": these are words of their own first.
        // Apple's keyboard changes them where a sentence begins and not before these words; so do we.
        case "its": return startsSentence && (isDoing || afterIs.contains(next)) ? "it\u{2019}s" : nil
        case "were": return startsSentence && (isDoing || afterIs.contains(next)) && !["you", "there", "all", "the", "my", "your"].contains(next) ? "we\u{2019}re" : nil
        case "well": return startsSentence && afterWill.contains(next) && !["let", "come", "look", "tell", "just", "also", "do", "think", "know", "ask"].contains(next) ? "we\u{2019}ll" : nil
        case "ill": return afterWill.contains(next) ? "I\u{2019}ll" : nil
        case "lets": return afterWill.contains(next) ? "let\u{2019}s" : nil
        case "id": return ["like", "love", "rather", "say", "prefer", "be", "have", "go", "appreciate", "recommend", "suggest"].contains(next) ? "I\u{2019}d" : nil
        default: return nil
        }
    }

    private static let afterIs: Set<String> = Set("a an the not no so too very just really good great fine ok okay nice bad hard easy late early ready here there my your been all almost always already still about because like pretty quite only time true in on at going cold hot cool amazing possible impossible important better worse beautiful done over up funny sad weird crazy".split(separator: " ").map(String.init))
    private static let afterWill: Set<String> = Set("be go do see get have call take send let try make come bring need tell ask check give meet talk look find put wait start finish keep use leave stay pay buy text write think know never just also probably definitely always".split(separator: " ").map(String.init))

    /// Always written with a capital. May, March and Polish are words of their own as well.
    private static let names: Set<String> = Set("monday tuesday wednesday thursday friday saturday sunday january february april june july august september october november december english chinese french spanish german italian japanese korean american british european london paris america china japan korea canada europe africa asia australia india france germany italy spain mexico russia california google".split(separator: " ").map(String.init))

    /// First names that are typed often, and never mean the everyday word one key away. Not all the names a
    /// dictionary has: most of those are mistakes more often than names.
    private static let givenNames: Set<String> = Set("""
        aaron abby abe adam adrian aidan alan albert alex alexa alexis alfred alice alicia alison allen allison alyssa amanda amber amelia amy andrea andrew andy angela anita ann anna anne annie anthony antonio april ariana arthur ashley audrey austin ava
        barbara barry bea becky bella ben benjamin bernard beth betty beverly billie bobby bonnie brad bradley brandon brenda brent brett brian brianna bridget brittany bruce bryan caleb calvin cameron carl carla carlos carmen carol caroline carolyn carrie casey catherine cathy cecilia cedric celia chad charles charlie charlotte chelsea cheryl chloe chris christian christina christine christopher cindy claire clara clarence clem cody colin connor craig crystal curtis cynthia
        daisy dale dan dana daniel danielle danny darren dave david dean deborah debra denise dennis derek diana diane dmitri dominic donna doris dorothy doug douglas dustin dylan eddie edgar edith edward edwin eileen elaine eleanor elena eli elijah elizabeth ella ellen ellie emily emma eric erica erik erin ethan eugene eva evan evelyn felix fiona florence frances francis frank fred gabriel gail gary gavin gene george gerald gil gina gloria gordon greg gregory gus gwen
        hal hannah harold harry harv heather hector heidi helen henry herbert holly howard hugh hugo ian irene iris isaac isabel isabella ivan jack jackie jacob jake james jamie jane janet janice jared jasmine jason jay jean jeff jeffrey jen jenna jennie jennifer jenny jeremy jerry jesse jessica jill jim jimmy joan joanna joanne jodi jody joe joel joey johnny jon jonathan jordan jorge jose joseph josh joshua joyce juan judith judy julia julian julie justin
        karen kate katherine kathleen kathryn kathy katie kayla keith kelly ken kenneth kenny kevin kim kimberly kristen kristin kyle lance larry laura lauren laurie lawrence leah len leo leon leonard leslie lewis liam linda lindsay lisa liz lloyd logan lois lori louis louise lucas lucy luis luke lydia lynn
        madison maggie mandy mann marc marcus margaret maria marian marie marilyn mario marion marsha martha martin marvin maryann mason matt matthew maureen megan meghan mel melanie melinda melissa meredith mia michael michele michelle miguel mike mitch mitchell molly monica morgan mott nancy naomi natalie natasha nate nathan neil nicholas nicole nina noah noel nora norma norman oliver olivia oscar owen
        pam pamela patricia patrick paul paula pedro peggy penny pete peter phil philip phillip phyllis priya rachel raif ralph ramon randy raul raymond rebecca regina renee rhonda ricardo richard rick ricky rita robert roberta robin rodney roger ron ronald ronnie rosa rosemary roy ruben russell ruth ryan
        sally sam samantha samuel sandra sandy sara sarah scott sean sebastian seth shane shannon sharon shaun shawn sheila shelly sherry shirley sid simon sofia sonia sophia sophie stacy stanley stefan stella stephanie stephen steve steven stu stuart susan suzanne sylvia
        tamara tammy tanya tara taylor ted teresa terry tessa theo theodore theresa thomas tiffany tim timothy tina todd tom tommy toni tony tracy travis trevor tricia tyler valerie vanessa vera veronica vicky victor victoria vincent virginia vivian walter wanda warren wayne wendy wes wesley whitney william willie xavier yolanda yvonne zach zachary zoe
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// Names that few people have. In small letters they are mistakes; with the capital of a first word they may be meant.
    /// (Only the ones that were tried on the system keyboard. Others still become the everyday word next to them.)
    private static let rarerNames: Set<String> = ["hsi", "hwa", "luc", "merril", "moe", "naim", "nichael", "pim", "saad", "ssi"]
    /// And these it leaves in small letters as well.
    private static let rarestNames: Set<String> = ["cindie", "dori", "gregge", "hein", "joon", "kyu", "ric", "tal"]

    /// Written in small letters when typed in a hurry, and no mistakes for the everyday words next to them.
    private static let abbreviations: Set<String> = Set("""
        atm ceo cfo coo cto cv diy eta eu faq fri goa gpa gps hr ide io ip iq llm mit nyc orm pdf pr pto qa rsvp si sql tba tbd tcp thu tue tues udp ui uk un usa usb ux vp vpn wip
        changelog dropdown dropdowns frontend frontends backend backends
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// "heyyy", "nooo": said that way on purpose.
    private static func isStretched(_ word: String) -> Bool {
        let letters = Array(word)
        return letters.count > 2 && (2..<letters.count).contains(where: { letters[$0] == letters[$0 - 1] && letters[$0] == letters[$0 - 2] })
    }

    /// In the dictionary, or a name in it, and nearly always a mistake all the same.
    private static let hardlyMeant: Set<String> = ["iff", "ne", "og", "ont", "leta", "ond", "fo", "te", "ot", "ans", "nd", "hte"]

    /// Missing from the list of everyday words.
    private static let alsoEveryday = ["am", "are", "original", "keyboard", "type", "typing", "issue", "match", "word", "problem", "system"]

    // MARK: What is right though no dictionary has it

    private static let slang: Set<String> = Set("lol lmao haha hahaha hehe gonna wanna gotta kinda sorta dunno pls plz btw idk imo tbh fyi asap thx ty np omg wtf brb ttyl ok okay okayy yay yayy yep yeah yea nope nah hmm hm umm um uh ugh aww wow hey ya yo bro dude tho cuz cos fr ngl rn irl dm gm gn pm am tv pc ai app apps wifi emoji url html css api sdk ios repo async oss localhost github ni hao wo ta shi bu hen zai women nimen xie xiexie".split(separator: " ").map(String.init))

    /// Two or more syllables of Mandarin from the first letter to the last, as in nihao and xiaoyu.
    static func looksLikePinyin(_ word: String) -> Bool {
        guard word.count >= 4 else { return false }
        let letters = Array(word)
        // The least number of syllables that make up the first letters.
        var syllables = [Int?](repeating: nil, count: letters.count + 1)
        syllables[0] = 0
        for end in 1...letters.count {
            for start in max(0, end - 6)..<end {
                guard let before = syllables[start], pinyin.contains(String(letters[start..<end])) else { continue }
                syllables[end] = min(syllables[end] ?? .max, before + 1)
            }
        }
        guard let count = syllables[letters.count] else { return false }
        return count >= 2 && Double(letters.count) / Double(count) >= 2
    }

    private static let pinyin: Set<String> = {
        let ends: [String: String] = [
            "": "a ai an ang ao e en er o ou yi ya yao ye you yan yin yang ying yong yu yue yuan yun wu wa wo wai wei wan wen wang weng",
            "b": "a o ai ei ao an en ang eng i ie iao ian in ing u", "p": "a o ai ei ao ou an en ang eng i ie iao ian in ing u",
            "m": "a o e ai ei ao ou an en ang eng i ie iao iu ian in ing u", "f": "a o ei ou an en ang eng u",
            "d": "a e ai ei ao ou an ang eng ong i ie iao iu ian ing u uo ui uan un", "t": "a e ai ao ou an ang eng ong i ie iao ian ing u uo ui uan un",
            "n": "a e ai ei ao ou an en ang eng ong i ie iao iu ian in iang ing u uo uan ve v", "l": "a e ai ei ao ou an ang eng ong i ia ie iao iu ian in iang ing u uo uan un v ve",
            "g": "a e ai ei ao ou an en ang eng ong u ua uo uai ui uan un uang", "k": "a e ai ao ou an en ang eng ong u ua uo uai ui uan un uang",
            "h": "a e ai ei ao ou an en ang eng ong u ua uo uai ui uan un uang", "j": "i ia ie iao iu ian in iang ing iong u ue uan un",
            "q": "i ia ie iao iu ian in iang ing iong u ue uan un", "x": "i ia ie iao iu ian in iang ing iong u ue uan un",
            "zh": "a e i ai ei ao ou an en ang eng ong u ua uo uai ui uan un uang", "ch": "a e i ai ao ou an en ang eng ong u ua uo uai ui uan un uang",
            "sh": "a e i ai ei ao ou an en ang eng u ua uo uai ui uan un uang", "r": "e i ao ou an en ang eng ong u uo ui uan un",
            "z": "a e i ai ei ao ou an en ang eng ong u uo ui uan un", "c": "a e i ai ao ou an en ang eng ong u uo ui uan un", "s": "a e i ai ao ou an en ang eng ong u uo ui uan un",
        ]
        return Set(ends.flatMap { start, ends in ends.split(separator: " ").map { start + $0 } })
    }()
}

/// The word before the last one, and whether it began the sentence.
private struct Earlier {
    var word: String?, gap = "", isFirst = true

    init(_ head: Substring) {
        gap = String(head.reversed().prefix { $0.isWhitespace }.reversed())
        guard !gap.contains(where: \.isNewline) else { return }
        let rest = head.dropLast(gap.count)
        let word = String(rest.reversed().prefix { $0.isLetter || "'\u{2019}".contains($0) }.reversed())
        if word.isEmpty {
            // After a comma or a digit the sentence goes on, but the two words do not belong together.
            if let last = rest.last, !".!?\u{2026}".contains(last) { self.word = ""; gap = "" }
            return
        }
        self.word = word
        let before = rest.dropLast(word.count).last { !$0.isWhitespace || $0.isNewline }
        isFirst = before.map { ".!?\n".contains($0) } ?? true
    }
}

private extension String {
    var withCapital: String { prefix(1).uppercased() + dropFirst() }
}
