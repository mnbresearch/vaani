import Foundation
import Testing
@testable import VaaniCore

private func p(_ s: String, _ o: ProcessingOptions = { var o = ProcessingOptions(); o.trailingSpace = false; return o }()) -> String {
    TextProcessor.process(s, options: o)
}

@Test func removesFillersAndTidies() {
    #expect(p("um so I think, uh, we should ship it.") == "So I think, we should ship it.")
    #expect(p("Hmm. Let's go.") == "Let's go.")
}

@Test func keepsWordsThatContainFillers() {
    #expect(p("the umbrella and the hummus are here") == "The umbrella and the hummus are here")
    #expect(p("er... um") == "")
}

@Test func voiceCommands() {
    #expect(p("hello comma world full stop") == "Hello, world.")
    #expect(p("Dear team, new paragraph thanks for the update. new line Mridul") == "Dear team,\n\nThanks for the update.\nMridul")
    #expect(p("is it ready question mark") == "Is it ready?")
}

@Test func scratchThatRemovesThePreviousSentence() {
    #expect(p("Send it on Monday. Scratch that. Send it on Friday.") == "Send it on Friday.")
    #expect(p("Call me. Send it Monday, scratch that, send it Friday.") == "Call me. Send it Friday.")
}

@Test func replacementsAreWholePhraseAndCaseInsensitive() {
    var o = ProcessingOptions(); o.trailingSpace = false
    o.replacements = [Replacement(spoken: "m n b research", written: "MNB Research"),
                      Replacement(spoken: "nyaya ai", written: "NyayaAI")]
    #expect(p("I work at M N B Research on Nyaya AI.", o) == "I work at MNB Research on NyayaAI.")
    #expect(p("summnb research", o) == "Summnb research")
}

@Test func snippetsExpand() {
    var o = ProcessingOptions(); o.trailingSpace = false
    o.snippets = [Snippet(trigger: "signature", text: "Best,\nMridul")]
    #expect(p("Thanks for the call. insert signature", o) == "Thanks for the call. Best,\nMridul")
}

@Test func trailingSpaceSoNextDictationDoesNotStick() {
    #expect(TextProcessor.process("hello") == "Hello ")
    #expect(TextProcessor.process("hello new line") == "Hello\n")
    #expect(TextProcessor.process("   ") == "")
}

@Test func featuresCanBeSwitchedOff() {
    var o = ProcessingOptions(); o.trailingSpace = false; o.removeFillers = false; o.voiceCommands = false
    #expect(p("um send a comma", o) == "Um send a comma")
}

@Test func replacementWithSpecialCharacters() {
    var o = ProcessingOptions(); o.trailingSpace = false
    o.replacements = [Replacement(spoken: "dollar sign", written: "$1 \\n")]
    #expect(p("type dollar sign", o) == "Type $1 \\n")
}

@Test func settingsRoundTripAndTolerateOldFiles() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let url = dir.appendingPathComponent("settings.json")
    var s = Preferences()
    s.triggerKey = .fn
    s.vocabulary = ["AuditFlow"]
    s.processing.replacements = [Replacement(spoken: "a", written: "b")]
    try s.save(to: url)
    let back = Preferences.load(from: url)
    #expect(back.triggerKey == .fn && back.vocabulary == ["AuditFlow"])
    #expect(back.processing.replacements.first?.written == "b")
    try #"{"triggerMode":"toggle"}"#.write(to: url, atomically: true, encoding: .utf8)
    let old = Preferences.load(from: url)
    #expect(old.triggerMode == .toggle && old.triggerKey == .rightOption && old.processing.removeFillers)
    try? FileManager.default.removeItem(at: dir)
}

@Test func historyIsCappedAndCountsWords() {
    var h = History()
    for i in 0..<60 { h.add(HistoryEntry(text: "word \(i)")) }
    h.add(HistoryEntry(text: "   "))
    #expect(h.entries.count == History.limit)
    #expect(h.entries.first?.text == "word 59")
    #expect(h.wordCount == 100)
}
