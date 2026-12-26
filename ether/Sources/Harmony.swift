import SwiftUI
import UniformTypeIdentifiers

/// What a sound leans on: chords, a scale, or the notes of another sound. While it is being made, harmony.py pulls
/// it there. The prompt isn't touched.
struct Harmony: Equatable {
    enum Kind: String, Codable, CaseIterable { case chords, scale, sound }
    static let usualPull = 0.4, usualLoose = 0.5

    var kind = Kind.chords
    var chords = ""             // as typed, such as "Dm Bb - A7". They share the Length evenly
    var root = 0                // of the scale, from C as 0
    var scale = ""              // its name, or nothing
    var sound: Source?          // the one that lends its notes
    var pull = usualPull
    var loose = usualLoose      // how freely the chords come and go

    /// "Dm, Bb | A7" has three.
    var words: [String] { chords.split { $0.isWhitespace || ",;|".contains($0) }.map(String.init) }

    /// The first word that can't be read as a chord.
    var riddle: String? { kind == .chords ? words.first { Chord.tones($0) == nil } : nil }

    /// What there is to lean on, one list for each chord, from C as 0. An empty one leaves that time free.
    var tones: [[Int]] {
        switch kind {
        case .chords: words.map { Chord.tones($0) ?? [] }
        case .scale: Scale.steps(scale).map { [$0.map { (root + $0) % 12 }] } ?? []
        case .sound: []
        }
    }

    var isEmpty: Bool { kind == .sound ? sound == nil : kind == .chords ? riddle == nil && tones.allSatisfy(\.isEmpty) : tones.isEmpty }
    var isOn: Bool { !isEmpty && pull > 0 }

    /// For "leaning on …".
    var name: String {
        switch kind {
        case .chords: chords.count <= 28 ? words.joined(separator: " ") : "\(words.count) chords"
        case .scale: "\(Chord.roots[root]) \(scale)"
        case .sound: "another sound"
        }
    }
}

extension Harmony: Codable {
    private enum CodingKeys: String, CodingKey { case kind, chords, root, scale, sound, pull, loose, tones }

    /// Missing or unknown values fall back to the defaults, so older files keep working.
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, into value: inout T) {
            if let found = try? values.decode(T.self, forKey: key) { value = found }
        }
        read(.kind, into: &kind); read(.chords, into: &chords); read(.root, into: &root); read(.scale, into: &scale)
        read(.pull, into: &pull); read(.loose, into: &loose)
        sound = try? values.decode(Source.self, forKey: .sound)
        if Scale.steps(scale) == nil { scale = "" }
        (root, pull, loose) = (min(max(root, 0), 11), min(max(pull, 0), 1), min(max(loose, 0), 1))
    }

    /// The engine doesn't read chords. It gets the tones they stand for as well.
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(kind, forKey: .kind)
        try values.encode(chords, forKey: .chords)
        try values.encode(root, forKey: .root)
        try values.encode(scale, forKey: .scale)
        try values.encodeIfPresent(sound, forKey: .sound)
        try values.encode(pull, forKey: .pull)
        try values.encode(loose, forKey: .loose)
        try values.encode(tones, forKey: .tones)
    }
}

/// Reads chords as musicians write them, such as Dm, F#m7, Bbmaj7 or D/F#.
enum Chord {
    static let roots = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    static let kinds: [(sign: String, name: String, steps: [Int])] = [
        ("", "major", [0, 4, 7]), ("m", "minor", [0, 3, 7]), ("7", "seventh", [0, 4, 7, 10]), ("m7", "minor seventh", [0, 3, 7, 10]),
        ("maj7", "major seventh", [0, 4, 7, 11]), ("mmaj7", "minor, major seventh", [0, 3, 7, 11]), ("5", "fifth only", [0, 7]),
        ("sus2", "suspended second", [0, 2, 7]), ("sus4", "suspended fourth", [0, 5, 7]), ("7sus4", "seventh, suspended fourth", [0, 5, 7, 10]),
        ("6", "sixth", [0, 4, 7, 9]), ("m6", "minor sixth", [0, 3, 7, 9]), ("6/9", "sixth and ninth", [0, 2, 4, 7, 9]),
        ("add9", "added ninth", [0, 2, 4, 7]), ("madd9", "minor, added ninth", [0, 2, 3, 7]), ("9", "ninth", [0, 2, 4, 7, 10]),
        ("m9", "minor ninth", [0, 2, 3, 7, 10]), ("maj9", "major ninth", [0, 2, 4, 7, 11]), ("m11", "minor eleventh", [0, 2, 3, 5, 7, 10]),
        ("13", "thirteenth", [0, 2, 4, 7, 9, 10]), ("7b9", "seventh, flat ninth", [0, 1, 4, 7, 10]), ("7#9", "seventh, sharp ninth", [0, 3, 4, 7, 10]),
        ("dim", "diminished", [0, 3, 6]), ("dim7", "diminished seventh", [0, 3, 6, 9]), ("m7b5", "half-diminished", [0, 3, 6, 10]),
        ("aug", "augmented", [0, 4, 8]), ("7#5", "augmented seventh", [0, 4, 8, 10]),
    ]
    private static let others = ["maj": "", "M": "", "min": "m", "-": "m", "min7": "m7", "-7": "m7", "M7": "maj7", "mM7": "mmaj7", "sus": "sus4",
                                 "69": "6/9", "min9": "m9", "M9": "maj9", "°": "dim", "°7": "dim7", "ø": "m7b5", "ø7": "m7b5", "+": "aug", "+7": "7#5", "aug7": "7#5"]
    private static let steps = Dictionary(uniqueKeysWithValues: kinds.map { ($0.sign, $0.steps) })

    /// From C as 0. Nothing for a moment without a chord, written as "-", and nil if it isn't one at all.
    static func tones(_ word: String) -> [Int]? {
        if ["-", "–", "—", "_", "."].contains(word) { return [] }
        guard let (root, sign) = parts(word) else { return nil }
        if let steps = steps(sign) { return steps.map { (root + $0) % 12 } }
        guard let slash = sign.lastIndex(of: "/"), let steps = steps(String(sign[..<slash])),
              let (bass, rest) = parts(String(sign[sign.index(after: slash)...])), rest.isEmpty else { return nil }
        let tones = steps.map { (root + $0) % 12 }
        return tones.contains(bass) ? tones : tones + [bass]
    }

    /// Whether it could still turn into a chord if more is typed.
    static func isBegun(_ word: String) -> Bool {
        parts(word).map { _, sign in sign.contains("/") || (kinds.map(\.sign) + others.keys).contains { $0.hasPrefix(sign) } } ?? false
    }

    private static func steps(_ sign: String) -> [Int]? {
        for sign in [sign, sign.lowercased()] { if let found = steps[others[sign] ?? sign] { return found } }
        return nil
    }

    /// "F#m7" is 6 and "m7".
    private static func parts(_ word: String) -> (root: Int, sign: String)? {
        var rest = Substring(word.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b"))
        guard let letter = rest.popFirst()?.uppercased(), let natural = roots.firstIndex(of: letter) else { return nil }
        let shift = rest.hasPrefix("#") ? 1 : rest.hasPrefix("b") ? -1 : 0
        return ((natural + shift + 12) % 12, String(rest.dropFirst(abs(shift))))
    }
}

enum Scale {
    static let all: [(name: String, steps: [Int])] = [
        ("Major", [0, 2, 4, 5, 7, 9, 11]), ("Minor", [0, 2, 3, 5, 7, 8, 10]), ("Dorian", [0, 2, 3, 5, 7, 9, 10]), ("Phrygian", [0, 1, 3, 5, 7, 8, 10]),
        ("Lydian", [0, 2, 4, 6, 7, 9, 11]), ("Mixolydian", [0, 2, 4, 5, 7, 9, 10]), ("Locrian", [0, 1, 3, 5, 6, 8, 10]),
        ("Harmonic Minor", [0, 2, 3, 5, 7, 8, 11]), ("Melodic Minor", [0, 2, 3, 5, 7, 9, 11]), ("Phrygian Dominant", [0, 1, 4, 5, 7, 8, 10]),
        ("Hungarian Minor", [0, 2, 3, 6, 7, 8, 11]), ("Major Pentatonic", [0, 2, 4, 7, 9]), ("Minor Pentatonic", [0, 3, 5, 7, 10]),
        ("Minor Blues", [0, 3, 5, 6, 7, 10]), ("Hirajoshi", [0, 2, 3, 7, 8]), ("Iwato", [0, 1, 5, 6, 10]), ("Pelog", [0, 1, 3, 7, 8]),
        ("Whole Tone", [0, 2, 4, 6, 8, 10]), ("Octatonic", [0, 1, 3, 4, 6, 7, 9, 10]),
    ]

    static func steps(_ name: String) -> [Int]? { all.first { $0.name == name }?.steps }

    /// The notes of a scale. One of seven has each letter once, so E Major is written with G#, not with Ab.
    static func notes(_ name: String, on root: Int) -> [String] {
        guard let steps = steps(name) else { return [] }
        let letters = ["C", "D", "E", "F", "G", "A", "B"], first = letters.firstIndex(of: String(Chord.roots[root].prefix(1)))!
        return steps.enumerated().map { i, step in
            let tone = (root + step) % 12, letter = letters[(first + i) % 7]
            let shift = (tone - Chord.roots.firstIndex(of: letter)! + 18) % 12 - 6
            return steps.count == 7 ? letter + String(repeating: shift < 0 ? "b" : "#", count: abs(shift)) : Chord.roots[tone]
        }
    }
}

extension Studio {
    /// Has the next sounds lean on the notes of this one.
    func borrow(from url: URL) {
        guard let seconds = Overview.seconds(of: url) else {
            status.warning = "\(url.lastPathComponent) can't be read as audio. Try WAV, AIFF, MP3, M4A or FLAC."
            return
        }
        var harmony = recipe.harmony
        (harmony.kind, harmony.sound) = (.sound, Source(path: url.path, seconds: seconds))
        if harmony.pull == 0 { harmony.pull = Harmony.usualPull }
        recipe.harmony = harmony
    }

    func chooseLender() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = UTType.sounds
        panel.message = "Choose the sound that lends its notes"
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url { borrow(from: url) }
    }
}

/// The line below the tags: what the next sound leans on, how strongly, and how freely in time. Empty means off.
struct HarmonyBar: View {
    @EnvironmentObject private var studio: Studio
    @EnvironmentObject private var script: Script
    @Environment(\.theme) private var theme
    @Local private var isTarget = false         // a sound is being held over the place for it

    var body: some View {
        let harmony = studio.recipe.harmony
        HStack(spacing: 8) {
            Text("Harmony:").typeset().inked(.label).etched().fixedSize()
            Popup(label: "Harmony", selection: $studio.recipe.harmony.kind, options: [(.chords, "Chords"), (.scale, "Scale"), (.sound, "Notes of a sound")])
                .frame(width: 128)
            switch harmony.kind {
            case .chords: chords
            case .scale: scale
            case .sound: lender
            }
            HintButton(harmony.kind == .sound ? "notes" : harmony.kind.rawValue).id(harmony.kind)
            amount("Pull", \.pull, usual: Harmony.usualPull, hint: "pull").disabled(harmony.isEmpty).padding(.leading, 8)
            amount("Looseness", \.loose, usual: Harmony.usualLoose, hint: "loose").disabled(harmony.isEmpty || harmony.kind == .scale).padding(.leading, 8)
        }
        .frame(height: 22)
    }

    @ViewBuilder private var chords: some View {
        LineField(label: "Chords", text: $studio.recipe.harmony.chords, placeholder: "Such as Dm Bb Gm A")
        Menu {
            ForEach(Chord.roots, id: \.self) { root in
                Menu(root) { ForEach(Chord.kinds, id: \.sign) { kind in Button("\(root)\(kind.sign)  (\(kind.name))") { append(root + kind.sign) } } }
            }
            Divider()
            Button("A Moment Without a Chord") { append("-") }
        } label: { PopupFace(text: "Add") }
            .popupMenu().frame(width: 60).accessibilityLabel("Add a chord")
        let harmony = studio.recipe.harmony, words = harmony.words, riddle = harmony.riddle.flatMap { $0 == words.last && Chord.isBegun($0) ? "" : $0 }
        remark(riddle.map { $0.isEmpty ? "" : "What is “\($0)”?" } ?? (harmony.isEmpty ? "" : "\(share(of: words.count)) each"), isWrong: riddle?.isEmpty == false)
            .frame(width: 92, alignment: .leading)
    }

    @ViewBuilder private var scale: some View {
        let harmony = studio.recipe.harmony
        Popup(label: "Root", selection: $studio.recipe.harmony.root, options: Chord.roots.enumerated().map { ($0, $1) }).frame(width: 56)
        Popup(label: "Scale", selection: $studio.recipe.harmony.scale, options: [("", "Not set")] + Scale.all.map { ($0.name, $0.name) }).frame(width: 150)
        remark(Scale.notes(harmony.scale, on: harmony.root).joined(separator: " ")).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var lender: some View {
        let sound = studio.recipe.harmony.sound, whole = studio.recipe.seconds
        Menu {
            Button("The Open Sound") { studio.current.map { studio.borrow(from: $0.url) } }.disabled(studio.current == nil)
            Button("Choose File…") { studio.chooseLender() }
            Divider()
            Button("None") { studio.recipe.harmony.sound = nil }.disabled(sound == nil)
        } label: { PopupFace(text: sound.map(studio.name(of:)) ?? "Drop a sound here") }
            .popupMenu()
            .overlay { if isTarget { theme.control(.focus, ControlState(isFocused: true)) } }
            .overlay { DropArea(isTarget: $isTarget) { $0.first.map(studio.borrow(from:)) } }
            .accessibilityLabel("Sound that lends its notes")
        remark(sound.map { $0.seconds < whole - 0.05 ? "repeats" : $0.seconds > whole + 0.05 ? "its first \(NumberField.show(whole, 1)) s" : "" } ?? "")
            .frame(width: 76, alignment: .leading)
    }

    private func remark(_ text: String, isWrong: Bool = false) -> some View {
        Text(text).typeset(10, stressed: isWrong).inked(isWrong ? .alert : .faint).etched().lineLimit(1)
    }

    private func amount(_ name: String, _ value: WritableKeyPath<Harmony, Double>, usual: Double, hint: String) -> some View {
        let value = Binding(get: { studio.recipe.harmony[keyPath: value] }, set: { studio.recipe.harmony[keyPath: value] = $0 })
        return HStack(spacing: 8) {
            Text(name + ":").typeset().inked(.label).etched().fixedSize()
            Fader(label: name, value: value, range: 0...1, usual: usual).frame(width: 96)
            NumberField(label: name, value: value, range: 0...1, scale: 100, width: 38)
            Text("%").typeset().inked(.label).etched().fixedSize()
            HintButton(hint)
        }
    }

    private func append(_ word: String) {
        let chords = studio.recipe.harmony.chords.trimmingCharacters(in: .whitespaces)
        studio.recipe.harmony.chords = chords.isEmpty ? word : chords + " " + word
    }

    /// How long each chord lasts: in beats, if the prompt has a tempo.
    private func share(of count: Int) -> String {
        let seconds = studio.recipe.seconds / Double(max(count, 1))
        guard let tempo = Double(Tags.value(.tempo, in: script.text)), tempo > 0 else { return "\(NumberField.show(seconds, 2)) s" }
        let beats = NumberField.show(seconds * tempo / 60, 2)
        return beats == "1" ? "1 beat" : "\(beats) beats"
    }
}
