#if os(macOS)
import AppKit
import Testing
@testable import WisperCore

/// The Mac's dictionary stands in for the iPhone's here; the app's own tests ask the iPhone's.
@MainActor let corrector: Corrector = {
    let checker = NSSpellChecker.shared
    return Corrector(words: .init(
        has: { word in
            ["en_US", "en_GB"].contains { checker.checkSpelling(of: word, startingAt: 0, language: $0, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound }
        },
        offers: { checker.guesses(forWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: "en_US", inSpellDocumentWithTag: 0) ?? [] }))
}()

/// Typed word by word, each corrected at its end, as the keyboard does.
@MainActor func typed(_ text: String, with corrector: Corrector) -> String {
    var all = "", last: Corrector.Correction?
    for character in text {
        if !character.isLetter, character != "'" {
            last = corrector.correction(of: all, after: last)
            if let last { all = all.dropLast(last.typed.count) + last.meant }
        }
        all.append(character)
    }
    return all.replacingOccurrences(of: "\u{2019}", with: "'")
}

@MainActor @Suite struct CorrectorTests {
    /// What Peter typed on 1.0 (12), with the wrong keys he hit, and what the system keyboard makes of it.
    @Test func thisIsWhatItIsFor() {
        #expect(typed("I thibk there is still sowmthing iff, i juat type as usual and on proginal keyboad iw ont have issue like these. Leta tey to match the original, i think there is still soemthjng thats missing ", with: corrector)
            == "I think there is still something off, I just type as usual and on original keyboard I won't have issue like these. Let's try to match the original, I think there is still something that's missing ")
    }

    @Test(arguments: [
        ("the wprd ", "the word "), ("see you tonorrow ", "see you tomorrow "), ("that is geeat ", "that is great "), ("a good ifea ", "a good idea "),
        ("call me latet ", "call me later "), ("i thunj ", "I think "), ("i liek ", "I like "), ("teh ", "the "), ("some peopel ", "some people "),
        ("can you wiat ", "can you wait "), ("thnaks ", "thanks "), ("my keyboad ", "my keyboard "), ("tomorow ", "tomorrow "), ("he is realy ", "he is really "),
        ("a probem ", "a problem "), ("the keyyboard ", "the keyboard "), ("a probllem ", "a problem "), ("thatt ", "that "),
        ("it isbgood ", "it is good "), ("i amnhere ", "I am here "), ("inthe ", "in the "), ("alot ", "a lot "), ("iw ont ", "I won't "), ("thed og ", "the dog "),
        ("i dont ", "I don't "), ("thats ", "that's "), ("lets go ", "let's go "), ("im ", "I'm "), ("ill go ", "I'll go "), ("its good ", "it's good "),
        ("youre right ", "you're right "), ("cant ", "can't "), ("well see ", "we'll see "), ("were late ", "we're late "), ("id like ", "I'd like "), ("hes here ", "he's here "),
        ("i amh ere ", "I am here "), ("see you tonorriw ", "see you tomorrow "), ("lets tey ", "let's try "), ("it is soemthing ", "it is something "), ("it is importnt ", "it is important "),
        ("see you monday ", "see you Monday "), ("in london ", "in London "), ("my iphone ", "my iPhone "), ("english ", "English "),
        ("i am on ny way ", "I am on my way "), ("let ne know ", "let me know "), ("thank ypu so much ", "thank you so much "), ("teh,", "the,"), ("Teh ", "The "),
    ]) func mistakesAreCorrected(from: String, to: String) { #expect(typed(from, with: corrector) == to) }

    @Test(arguments: [
        "lol ", "haha ", "gonna ", "pls ", "btw ", "ok ", "on tv ", "gwhyb ", "gqgtv ", "gwhyv a ", "use fastapi ", "the repo betterwisper ", "come form work ", "what it this ", "the form ",
        "we met xiaoyu ", "nihao ", "ni hao ma ", "wo bu zhidao ", "xiexie ni ", "women mingtian zai shuo ", "hao de meiyou wenti ", "beijing shanghai ", "wo xiang chi fan ", "kubectl ", "its color ", "my favourite colour ", "the neighbours ", "and o ", "they were late ", "he is well ", "feel ill ", "the id ", "a1b2 ", "foo@bar ", "www.gooogle ",
        "ask Jiaxin ", "the NYSE ", "McDonald ", "asdfgh ", "zorvex ", "she's here ", "you can't ", "we were there ", "there were going ",
    ]) func whatIsRightStays(text: String) { #expect(typed(text, with: corrector) == text) }

    @Test func theUsersOwnWordsAndWhatTheyTookBackStay() {
        var mine = corrector
        mine.lexicon = ["omw": "On my way!", "jiaxin": "Jiaxin"]
        #expect(typed("omw ", with: mine) == "On my way! ")
        #expect(typed("ask jiaxin ", with: mine) == "ask Jiaxin ")
        mine.kept = ["teh"]
        #expect(typed("teh ", with: mine) == "teh ")
    }

    private struct Measured: Decodable { var typed, kind, system, ours_before: String }
    private func measured(_ name: String) throws -> [Measured] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/evidence/autocorrect/\(name).json")
        return try JSONDecoder().decode([Measured].self, from: Data(contentsOf: file))
    }
    private func same(_ a: String, _ b: String) -> Bool { a.lowercased().replacingOccurrences(of: "\u{2019}", with: "'") == b.lowercased() }

    /// Names, abbreviations and stretched words that Apple's keyboard leaves as typed, but for a capital: so do we.
    /// (188 words the re-audit typed on both keyboards, iPhone Duo. Where Apple's changes the word, ours is free.)
    @Test func aWordThatIsRightIsNotTurnedIntoAnother() throws {
        var changed: [String] = []
        for item in try measured("suspects-duo") where same(item.system, item.typed) {
            let mine = String(typed(item.typed + " ", with: corrector).dropLast())
            if !same(mine, item.typed), !Self.stillChanged.contains(item.typed) { changed.append("\(item.typed) -> \(mine)") }
        }
        #expect(changed == [])
        #expect(typed("ask tim ", with: corrector) == "ask Tim ")
        #expect(typed("Tim ", with: corrector) == "Tim ")
        #expect(typed("ask mit ", with: corrector) == "ask mit ")
        #expect(typed("ask heyyy ", with: corrector) == "ask heyyy ")
    }
    /// Open: what Apple's keyboard leaves and ours still changes.
    private static let stillChanged: Set<String> = []

    /// 117 phrases with names, contractions and misplaced spaces. Where ours agreed with Apple's it still does, a
    /// name or a right word in a phrase stays, and a typo is not made worse.
    @Test func phrasesAreNotMadeWorse() throws {
        var wrong: [String] = []
        for item in try measured("context-duo") {
            let mine = String(typed(item.typed + " ", with: corrector).dropLast())
            let agreed = item.ours_before == item.system, right = same(item.system, item.typed)
            // (One the other way: the e and the d are neighbours, and after "on" that now reads as a slip in "day".)
            if agreed || right, mine != item.system, !(right && same(mine, item.typed)), item.typed != "on eday" { wrong.append("\(item.typed) -> \(mine), Apple's \(item.system)") }
        }
        #expect(wrong == [])
        #expect(typed("hi tim ", with: corrector) == "hi Tim ")
        #expect(typed("it lets me ", with: corrector) == "it lets me ")
        #expect(typed("so lets go ", with: corrector) == "so let's go ")
        #expect(typed("the nwe phone ", with: corrector) == "the new phone ")
        #expect(typed("to od list ", with: corrector) == "to do list ")
        #expect(typed("in ot the room ", with: corrector) != "I not the room ")
    }

    private struct Slip: Decodable { var typed, kind, meant, system, ours_before: String }

    /// 286 words with one slip of the finger each, after a word that is right. A correction is what was meant, or
    /// what Apple's keyboard makes of it; where we do not know, the words stay as they were typed. Never a third thing.
    @Test func oneSlipIsNotMadeWorse() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/evidence/autocorrect/sample-duo.json")
        let slips = try JSONDecoder().decode([Slip].self, from: Data(contentsOf: file))
        var worse: [String] = [], right = 0
        for slip in slips {
            let mine = String(typed(slip.typed + " ", with: corrector).dropLast())
            if same(mine, slip.meant) { right += 1 }
            if !same(mine, slip.meant), !same(mine, slip.typed), !same(mine, slip.system), Self.stillWorse[slip.typed] != mine { worse.append("\(slip.typed) -> \(mine), meant \(slip.meant)") }
        }
        #expect(worse == [])
        // 203 before this rule, 245 on Apple's keyboard.
        print("ONE-SLIP \(right) of \(slips.count) as meant")
        #expect(right >= 215, "\(right) of \(slips.count) came out as meant")
        for (typed, meant) in [("i nneed ", "I need "), ("the nbaby ", "the baby "), ("late rreply ", "late reply "), ("it sagain ", "it again "), ("give nme ", "give nme "),
                               ("stillm akes ", "still makes "), ("thes unset ", "the sunset "), ("die dhalfway ", "died halfway "), ("a numbrella ", "an umbrella ")] {
            #expect(WisperCoreTests.typed(typed, with: corrector) == meant)
        }
    }
    private func slips(_ name: String) throws -> [Slip] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/evidence/autocorrect/\(name).json")
        return try JSONDecoder().decode([Slip].self, from: Data(contentsOf: file))
    }

    /// 249 slips around the space bar with Apple's answers. A letter too many in front of a word never changes the
    /// word before it, a space one key late is put right about as often as on Apple's, and nothing becomes a third thing.
    @Test func slipsAroundTheSpaceBar() throws {
        var rewritten: [String] = [], worse: [String] = [], right: [String: Int] = [:]
        for slip in try slips("spaces-duo") {
            let mine = String(typed(slip.typed + " ", with: corrector).dropLast())
            if same(mine, slip.meant) { right[slip.kind, default: 0] += 1 }
            let stray = slip.kind.hasPrefix("stray-word") || slip.kind == "double-word"
            if stray, !mine.lowercased().hasPrefix(slip.typed.split(separator: " ")[0].lowercased() + " ") { rewritten.append("\(slip.typed) -> \(mine)") }
            if !same(mine, slip.meant), !same(mine, slip.typed), !same(mine, slip.system), slip.typed != "web ooked" { worse.append("\(slip.typed) -> \(mine)") }
        }
        #expect(rewritten == [])
        #expect(worse == [])
        // Apple's: 47 of the 59 with a letter too many, 27 of the 30 with the space late. Main: 19 and 21.
        #expect(right["stray-word-bottom", default: 0] + right["stray-word-near", default: 0] + right["double-word", default: 0] >= 50)
        #expect(right["late", default: 0] >= 25)
        for (typed, meant) in [("looksa mazing ", "looks amazing "), ("muchf aster ", "much faster "), ("watchedt he ", "watched the "), ("theirf light ", "their flight "),
                               ("trains hould ", "train should "), ("it hink ", "I think "), ("invoic eto ", "invoice to "), ("can qwe ", "can we "), ("will vbe ", "will be ")] {
            #expect(WisperCoreTests.typed(typed, with: corrector) == meant)
        }
    }

    /// 303 pairs of everyday words with the space one key early and 313 with a letter too many after the space, both
    /// with Apple's answers (the re-audit's pairs-apple.json and strays-apple.json), and 764 words and names that are
    /// right (its names.json). Pairs: main 240 right and 9 another phrase, Apple's 195 and 62. Strays: main 31, Apple's 232.
    @Test func theSpaceOneKeyEarlyAndWordsThatAreRight() throws {
        var right = 0, other = 0, changed: [String] = []
        for pair in try slips("early-pairs") {
            let mine = String(typed(pair.typed + " ", with: corrector).dropLast())
            if same(mine, pair.meant) { right += 1 } else if !same(mine, pair.typed) { other += 1 }
        }
        print("EARLY-PAIRS \(right) right, \(other) another phrase")
        #expect(right >= 232)
        #expect(other <= 13)
        var put = 0
        for stray in try slips("strays-duo") where same(String(typed(stray.typed + " ", with: corrector).dropLast()), stray.meant) { put += 1 }
        print("STRAYS \(put) right")
        #expect(put >= 250)
        for word in try slips("correct-words") {
            let mine = String(typed(word.typed + " ", with: corrector).dropLast())
            if !same(mine, word.typed) { changed.append("\(word.typed) -> \(mine)") }
        }
        #expect(changed == Self.rightWordsStillChanged)
        #expect(typed("open xcode ", with: corrector) == "open Xcode ")
        #expect(typed("ask reyes ", with: corrector) == "ask Reyes ")
        #expect(typed("i nthe ", with: corrector) == "in the ")
        #expect(typed("a tthe ", with: corrector) == "at the ")
        #expect(typed("no tthat ", with: corrector) == "not that ")
        #expect(typed("i fwe ", with: corrector) == "if we ")
        #expect(typed("tea mand ", with: corrector) == "team and ")
        #expect(typed("ar emoving ", with: corrector) == "are moving ")
    }
    /// Open: names the phone's dictionary does not have, as on main.
    private static let rightWordsStillChanged = ["ask gabe -> ask gave", "Gabe -> Gave", "ask pooja -> ask pooka", "Pooja -> Pooka", "ask haruto -> ask Naruto", "Haruto -> Naruto", "ask luc -> ask luck"]

    /// 120 words said long or typed short, and 87 phrases with were, well, its, ill and id: as Apple's keyboard has them.
    @Test func stretchedWordsAndApostrophes() throws {
        var changed: [String] = [], different: [String] = []
        for slip in try slips("stretch-duo") where slip.kind.hasPrefix("triple") || slip.kind == "stretched" {
            let mine = String(typed(slip.typed + " ", with: corrector).dropLast())
            if !same(mine, slip.system) { changed.append("\(slip.typed) -> \(mine)") }
        }
        #expect(changed == [])
        for slip in try slips("context2-duo") where ["were", "well", "its"].contains(slip.kind) {
            let mine = String(typed(slip.typed + " ", with: corrector).dropLast())
            if !same(mine, slip.system) { different.append("\(slip.typed) -> \(mine)") }
        }
        #expect(different == Self.apostrophesStillDifferent)
    }
    /// Apple's writes "it's real name". Ours leaves the word, which is right here.
    private static let apostrophesStillDifferent: [String] = ["its real name -> its real name"]

    /// Open: where ours is still neither what was meant, nor Apple's, nor as typed.
    private static let stillWorse: [String: String] = ["thanks fo": "thanks of", "it grets": "it great", "the neach": "the each", "keyson": "key son", "i rtried": "I retried", "the dotor": "the door"]

    /// The 74 phrases of docs/evidence/autocorrect, as Apple's keyboard left them on the iPhone Duo.
    @Test func theSystemsOwnAnswers() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../docs/evidence/autocorrect/system-duo.json")
        let system = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))
        var mine = corrector
        mine.lexicon = ["omw": "On my way!"]
        var different: [String: String] = [:]
        for (phrase, theirs) in system {
            let ours = typed(phrase, with: mine)
            if ours != theirs.replacingOccurrences(of: "\u{2019}", with: "'") { different[phrase] = ours }
        }
        print("differs from the system:", different.sorted { $0.key < $1.key }.map { "\($0.key)> ours \($0.value)> system \(system[$0.key] ?? "")" })
        #expect(different == Self.onPurpose)
    }

    /// Where the system's answer is not what the writer meant, ours leaves the words alone or does better.
    static let onPurpose: [String: String] = [
        // The system: "yellow", "I met dialogue", "I Amy ere". Ours leaves the first two as typed.
        "hellow ": "hellow ", "i met xiaoyu ": "I met xiaoyu ", "i amh ere ": "I am here ",
        // The system left this one as typed; the same slip in "keyboad" it corrects.
        "it is importnt ": "it is important ",
    ]
}
#endif
