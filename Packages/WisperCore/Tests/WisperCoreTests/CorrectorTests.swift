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
