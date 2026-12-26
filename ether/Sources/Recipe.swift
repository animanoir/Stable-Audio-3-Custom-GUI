import Foundation

/// A sound to start from, or a part of one.
struct Source: Codable, Equatable {
    var path: String
    var start: Double?          // in seconds; nil means from the beginning
    var end: Double?            // nil means to the end
    var seconds: Double         // how long the part is
    var amount = Source.usual   // from 0 to 1: how much of it goes into a blend, next to the others

    static let usual = 0.5
    var url: URL { URL(fileURLWithPath: path) }
}

extension Source {
    /// Files from before there was a blend have no amounts.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(path: try values.decode(String.self, forKey: .path), start: try? values.decode(Double.self, forKey: .start),
                  end: try? values.decode(Double.self, forKey: .end), seconds: try values.decode(Double.self, forKey: .seconds))
        if let amount = try? values.decode(Double.self, forKey: .amount) { self.amount = min(max(amount, 0), 1) }
    }
}

struct Lora: Codable, Equatable {
    var path: String
    var strength = 1.0
    var first = 1               // the steps it is active in
    var last = 0                // 0 means until the end

    var url: URL { URL(fileURLWithPath: path) }
}

/// What a sound is made from. One of these is on, and nothing else counts.
enum Origin: String, Codable, CaseIterable {
    case prompt                 // the prompt alone
    case sources                // the sounds in the list, in their order
    case blend                  // the same sounds, melted into one
}

/// Everything that decides how a sound turns out, except its seed. engine.py uses the same names.
struct Recipe: Codable, Equatable {
    enum Method: String, Codable, CaseIterable { case sequence, connect }

    var prompt = ""
    var negative = ""
    var model = "medium"
    var seconds = 12.0
    var steps = 8
    var guidance = 1.0
    var apg = 1.0
    var sampler = "auto"
    var start = 1.0             // starting noise, when there are no sources
    var room = 0.0              // hidden seconds after the end
    var decoder = "auto"
    var precision = "fp16"
    var chunks = true
    var from = Origin.prompt
    var sources: [Source] = []  // they stay in the list while they aren't used
    var melt = 0.9
    var method = Method.sequence
    var change = 0.7
    var crossfade = 0.5
    var gap = 2.0
    var loras: [Lora] = []
    var harmony = Harmony()

    var isBase: Bool { model.hasSuffix("-base") }

    init() {}

    /// Missing or unknown values fall back to the defaults, so older files keep working.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, into value: inout T) {
            if let found = try? values.decode(T.self, forKey: key) { value = found }
        }
        read(.prompt, into: &prompt); read(.negative, into: &negative); read(.model, into: &model)
        read(.seconds, into: &seconds); read(.steps, into: &steps); read(.guidance, into: &guidance)
        read(.apg, into: &apg); read(.sampler, into: &sampler); read(.start, into: &start)
        read(.room, into: &room); read(.decoder, into: &self.decoder); read(.precision, into: &precision)
        read(.chunks, into: &chunks); read(.sources, into: &sources); read(.method, into: &method)
        read(.change, into: &change); read(.crossfade, into: &crossfade); read(.gap, into: &gap)
        read(.loras, into: &loras); read(.melt, into: &melt); read(.harmony, into: &harmony)
        if values.contains(.from) { read(.from, into: &from) } else { readOld(decoder) }
    }

    /// From before there was a choice, when the sounds in the list were always used.
    private mutating func readOld(_ decoder: Decoder) {
        enum Key: String, CodingKey { case blends }
        let blends = (try? decoder.container(keyedBy: Key.self).decode(Bool.self, forKey: .blends)) ?? false
        from = sources.isEmpty ? .prompt : blends ? .blend : .sources
        change = Recipe.reached(change)
    }

    /// The noise used to go up again after the first step. A Change of 45% reached 77%, and that is what it is called now.
    static func reached(_ change: Double) -> Double { change < 1 ? (100 / (1 + exp(2 - change * 7 / 8 * 8.2))).rounded() / 100 : 1 }

    /// The sounds it is made from.
    var used: [Source] { from == .prompt ? [] : sources }

    /// Whether the model has a part in the sound, and the prompt with it. At next to no noise it only hands on
    /// what it gets, so it is left out. Mirrors pipeline.py.
    var usesModel: Bool {
        switch from {
        case .prompt: true
        case .sources: method == .connect || change > 0.01
        case .blend: melt > 0.012           // a noise level of 0.01
        }
    }

    /// What part of the blend each source makes up.
    var shares: [Double] {
        let total = sources.reduce(0) { $0 + $1.amount }
        return sources.map { total > 0 ? $0.amount / total : 0 }
    }

    /// How long the sources are when put together this way. Mirrors pipeline.py.
    var sourceLength: Double? {
        guard !used.isEmpty else { return nil }
        if from == .blend { return sources.filter { $0.amount > 0 }.map(\.seconds).max() }
        let lengths = sources.map(\.seconds)
        switch method {
        case .sequence:
            let fade = min(crossfade, lengths.min()! / 2)
            return lengths.reduce(0, +) - fade * Double(lengths.count - 1)
        case .connect:
            let frame = 4096 / 44100.0      // each source starts on one of these
            let end = lengths.dropFirst().reduce(lengths[0]) { at, next in
                ((at + max(gap, frame)) / frame).rounded(.up) * frame + next
            }
            return lengths.count > 1 ? end : end + max(gap, frame)
        }
    }
}

/// A finished sound, as engine.py describes it in Music/Ether/.ether.
struct Sound: Identifiable, Decodable, Equatable {
    /// The parts of another sound that were made again to get this one.
    struct Region: Decodable, Equatable {
        var path: String
        var spans: [[Double]]
        var change: Double
        var parts: [ClosedRange<Double>] { spans.filter { $0.count == 2 && $0[0] < $0[1] }.map { $0[0]...$0[1] } }
    }

    var path: String
    var title: String
    var recipe: Recipe?         // nil for a file that wasn't made here
    var region: Region?
    var seed = 0
    var seconds: Double
    var created = 0.0
    var took: Double?
    var peaks: [Float]
    var isOlder = false         // from when much less was left of its sources

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
    var file: String { url.lastPathComponent }

    init(file: URL, seconds: Double, peaks: [Float]) {
        (path, title) = (file.path, file.deletingPathExtension().lastPathComponent)
        (self.seconds, self.peaks) = (seconds, peaks)
    }

    private enum CodingKeys: String, CodingKey {
        case path, title, recipe, region, seed, seconds, created, took, peaks, prompt, guide
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        path = try values.decode(String.self, forKey: .path)
        seconds = try values.decode(Double.self, forKey: .seconds)
        peaks = try values.decode([Float].self, forKey: .peaks)
        seed = (try? values.decode(Int.self, forKey: .seed)) ?? 0
        created = (try? values.decode(Double.self, forKey: .created)) ?? 0
        took = try? values.decode(Double.self, forKey: .took)
        recipe = try? values.decode(Recipe.self, forKey: .recipe)
        region = try? values.decode(Region.self, forKey: .region)
        if recipe == nil {                  // the first Ether kept its settings beside each other
            recipe = try? Recipe(from: decoder)
            if let guide = try? values.decode(String.self, forKey: .guide) {
                recipe?.sources = [Source(path: guide, seconds: seconds)]
                recipe?.from = .sources
            }
        }
        struct Mark: Decodable { var from: String? }
        isOlder = recipe?.used.isEmpty == false && (try? values.decode(Mark.self, forKey: .recipe))?.from == nil
        let written = (try? values.decode(String.self, forKey: .title)) ?? ""
        title = written.isEmpty ? Tags.title(of: recipe?.prompt ?? "") : written
    }
}

func clock(_ seconds: Double) -> String {
    let whole = Int(seconds.rounded())
    return String(format: "%d:%02d", whole / 60, whole % 60)
}

/// The descriptors Stable Audio understands inside a prompt, such as "Genre: Jazz". The prompt is
/// the only place they live in: the tag bar reads them from the text and writes them into it.
enum Tag: String, CaseIterable {
    case type = "TrackType", vocals = "VocalType", format = "Format", genre = "Genre"
    case instruments = "Instruments", moods = "Moods", tempo = "BPM"

    /// Finds the tag in a text, with its value as the first group.
    private static let patterns = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.pattern) })

    private var pattern: NSRegularExpression {
        let next = #"(?=[ \t]*[,|][ \t]*(?:[A-Za-z]+:|\d+(?:\.\d+)?[ \t]*BPM\b)|[ \t]*(?:[|\n]|\.(?:\s|$)|$))"#
        let text: String
        switch self {
        case .type, .vocals, .format, .genre: text = #"\b\#(rawValue):[ \t]*([^,|\n]*?)(?=[ \t]*(?:[,|\n]|\.(?:\s|$)|$))"#
        case .instruments, .moods: text = #"\b\#(rawValue):[ \t]*([^\n]*?)"# + next
        case .tempo: text = #"\b(?:BPM:[ \t]*)?(\d{1,3}(?:\.\d+)?)[ \t]*BPM\b"#
        }
        return try! NSRegularExpression(pattern: text, options: [.caseInsensitive, .anchorsMatchLines])
    }

    fileprivate func matches(in prompt: String) -> [NSTextCheckingResult] {
        Tag.patterns[self]!.matches(in: prompt, range: NSRange(location: 0, length: (prompt as NSString).length))
    }

    /// The value as it follows the name of the tag. Several genres each get a tag of their own.
    fileprivate func spelled(_ value: String) -> String {
        self == .genre ? Tags.items(value).joined(separator: ", Genre: ") : value
    }

    fileprivate func written(_ value: String) -> String {
        self == .tempo ? "\(value) BPM" : "\(rawValue): \(spelled(value))"
    }
}

enum Tags {
    static func items(_ list: String) -> [String] {
        list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func value(_ tag: Tag, in prompt: String) -> String {
        tag.matches(in: prompt).map { (prompt as NSString).substring(with: $0.range(at: 1)).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The prompt with one tag added, changed or, if the value is empty, taken out.
    static func setting(_ tag: Tag, to value: String, in prompt: String) -> String {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines), found = tag.matches(in: prompt)
        var text = prompt
        for match in found.dropFirst(value.isEmpty ? 0 : 1).reversed() { text = removing(match.range, from: text) }
        if value.isEmpty { return text }
        if let first = found.first {
            return (text as NSString).replacingCharacters(in: first.range(at: 1), with: tag.spelled(value))
        }
        return insert(tag.written(value), at: place(for: tag, in: text), in: text)
    }

    /// Whole pieces of music are described tag first, the way Stability writes its examples. Lists come
    /// after the free text, so that it can't be taken for part of them, and the tempo comes last.
    private static func place(for tag: Tag, in prompt: String) -> Int {
        let order = Tag.allCases, mine = order.firstIndex(of: tag)!, head = order.firstIndex(of: .instruments)!
        func ends(_ tags: ArraySlice<Tag>) -> [Int] { tags.compactMap { $0.matches(in: prompt).last?.range }.map { $0.location + $0.length } }
        if mine < head { return ends(order[..<mine]).max() ?? 0 }
        let end = (prompt as NSString).length
        let later = order[(mine + 1)...].compactMap { tag -> Int? in
            guard let range = tag.matches(in: prompt).last?.range else { return nil }
            return tag == .tempo && range.location + range.length < end ? nil : range.location     // "at 90 BPM, wet"
        }
        return later.min() ?? end
    }

    private static func insert(_ piece: String, at place: Int, in prompt: String) -> String {
        let text = prompt as NSString
        let before = text.substring(to: place).replacingOccurrences(of: "[ \t]+$", with: "", options: .regularExpression)
        let after = text.substring(from: place).replacingOccurrences(of: "^[ \t,|]+", with: "", options: .regularExpression)
        var result = before
        if let last = before.last, !last.isNewline { result += ",.;!?|".contains(last) ? " " : ", " }
        result += piece
        if let next = after.first { result += next.isNewline || next == "." ? "" : ", " }
        return result + after
    }

    private static func removing(_ range: NSRange, from prompt: String) -> String {
        let text = prompt as NSString
        var before = text.substring(to: range.location), after = text.substring(from: range.location + range.length)
        if let gap = after.range(of: "^[ \t]*[,|.]?[ \t]*", options: .regularExpression) { after.removeSubrange(gap) }
        if after.isEmpty, let gap = before.range(of: "[ \t]*[,|]?[ \t]*$", options: .regularExpression) { before.removeSubrange(gap) }
        return before + after
    }

    /// A name for a sound: its prompt without the tags, or the tags if there is nothing else.
    static func title(of prompt: String) -> String {
        let bare = Tag.allCases.reduce(prompt) { setting($1, to: "", in: $0) }
        let words = [bare, Tag.allCases.map { value($0, in: prompt) }.filter { !$0.isEmpty }.joined(separator: ", ")]
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.|")) }
            .first { !$0.isEmpty } ?? "Untitled"
        return String(words.prefix(90))
    }
}
