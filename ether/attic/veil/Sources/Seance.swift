import AppKit
import AVFoundation
import SwiftUI

/// A phrase of the prompt, placed around the body. Position is in veil radii from the
/// body's centre: inside 1 it is heard, outside 1 it is banished.
struct Whisper: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var x: Double
    var y: Double

    var distance: Double { (x * x + y * y).squareRoot() }
    var banished: Bool { distance > 1 }

    static let nearest = 0.42
    static let farthest = 1.24

    /// 1 for the nearest a word can be, 0 at the veil and beyond it.
    var nearness: Double { 1 - min(max((distance - Whisper.nearest) / (1 - Whisper.nearest), 0), 1) }
    var fontSize: Double { text.count > 60 ? 15 + 4 * nearness : 16 + 13 * nearness }

    /// Half the size its text takes up, roughly, in points.
    var half: CGSize {
        let long = Double(text.count) * fontSize * 0.42, lines = (long / 210).rounded(.up)
        return CGSize(width: min(long, 210) / 2, height: lines * fontSize * 0.62)
    }

    enum Weight { case strong, plain, faint }
    var weight: Weight { distance < 0.62 ? .strong : distance < 0.83 ? .plain : .faint }

    /// Long sentences and "Key: value" tags are passed on exactly as written.
    var isLiteral: Bool { text.count > 60 || text.contains(":") }
}

/// A finished sound, as engine.py describes it in Music/Ether/.ether.
struct Sound: Identifiable, Codable, Equatable {
    struct Region: Codable, Equatable { var path: String; var start: Double; var end: Double }
    var path: String
    var title: String?
    var prompt: String
    var negative: String?
    var model: String
    var seconds: Double
    var steps: Int
    var seed: Int
    var guidance: Double
    var change: Double?
    var guide: String?
    var region: Region?
    var whispers: [Whisper]?
    var created: Double
    var peaks: [Float]
    var bands: [[Float]]

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
    var name: String { title.flatMap { $0.isEmpty ? nil : $0 } ?? (prompt.isEmpty ? "Untitled" : prompt) }
}

struct Source: Equatable { var url: URL; var seconds: Double }

/// Plays the current sound. It only announces changes of course: starting, stopping and jumping.
/// Whatever follows the position in between asks for it, or animates on its own.
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    @Published private(set) var turns = 0       // goes up whenever the position jumps
    @Published var loops = UserDefaults.standard.bool(forKey: "loops") {
        didSet { audio?.numberOfLoops = loops ? -1 : 0; UserDefaults.standard.set(loops, forKey: "loops") }
    }
    private var audio: AVAudioPlayer?
    private var bands: [[Float]] = []

    // An audio interface that has gone to sleep takes about half a second to start, and whoever
    // starts it has to wait. So silence is played first, on this queue.
    private let hardware = DispatchQueue(label: "ether.audio", qos: .userInteractive)
    private var silence: AVAudioEngine?         // only touched on that queue

    var position: Double { audio?.currentTime ?? 0 }

    func load(_ sound: Sound) throws {
        stop()
        audio = try AVAudioPlayer(contentsOf: sound.url)
        audio?.delegate = self
        audio?.numberOfLoops = loops ? -1 : 0
        audio?.prepareToPlay()
        bands = sound.bands
        turns += 1
    }

    /// Wakes the audio hardware ahead of a sound that is on its way.
    func rouse() {
        hardware.async { [self] in
            if silence?.isRunning == true { return }
            let engine = AVAudioEngine()
            _ = engine.mainMixerNode            // connects it to the output
            try? engine.start()
            silence = engine
        }
    }

    /// Lets the hardware sleep again.
    func settle() {
        hardware.async { [self] in
            silence?.stop()
            silence = nil
        }
    }

    func play() {
        guard let audio else { return }
        rouse()
        hardware.async {
            DispatchQueue.main.async { [self] in
                guard self.audio === audio else { return }
                if audio.play() {
                    isPlaying = true
                    turns += 1
                }
                settle()
            }
        }
    }

    func pause() {
        audio?.pause()
        isPlaying = false
        turns += 1
    }

    func toggle() { isPlaying ? pause() : play() }

    func seek(_ time: Double) {
        audio?.currentTime = time
        turns += 1
    }

    func stop() {
        pause()
        audio = nil
        bands = []
    }

    func audioPlayerDidFinishPlaying(_ finished: AVAudioPlayer, successfully flag: Bool) {
        guard finished === audio else { return }
        finished.currentTime = 0
        pause()
    }

    /// How far through the sound playback is, 0 to 1, or nil when it isn't playing.
    func progress() -> Float? {
        guard isPlaying, let audio, audio.duration > 0 else { return nil }
        return Float(audio.currentTime / audio.duration)
    }

    /// Low, mid and high loudness right now, each 0 to 1.
    func loudness() -> SIMD3<Float> {
        guard let audio, !bands.isEmpty else { return .zero }
        let row = bands[min(max(Int(audio.currentTime * 30), 0), bands.count - 1)]
        return row.count == 3 ? SIMD3(row[0], row[1], row[2]) : .zero
    }
}

final class Seance: ObservableObject {
    enum Phase: Equatable {
        case waking
        case ready
        case working(String)
        case missing            // the stable-audio-3 folder can't be found
        case stopped(String)    // the engine quit
    }

    @Published var phase = Phase.waking
    @Published var progress = 0.0
    @Published var message: String?

    @Published var whispers: [Whisper] { didSet { changed() } }
    @Published var omens: [String]
    @Published var draft = ""

    @Published var models: [String] = []
    @Published var model = "medium" { didSet { seconds = min(seconds, longest); warm() } }
    @Published var seconds = 20.0 { didSet { changed() } }
    @Published var guidance = 1.0 { didSet { changed() } }
    @Published var steps = 8.0 { didSet { changed() } }
    @Published var change = 0.7 { didSet { changed() } }
    @Published var seed = Int.random(in: 0..<1_000_000)
    @Published var keepSeed = false

    @Published var source: Source? { didSet { changed() } }
    @Published var sounds: [Sound] = []
    @Published var current: Sound?
    @Published var selection: ClosedRange<Double>?

    let player = Player()
    let body = BodyState()
    private let engine = Engine()
    private var limits: [String: Double] = [:]
    private var canReshape = true
    private var start: Float = 1            // how much noise the forming sound began with
    private var restoring = true
    private var saving: DispatchWorkItem?
    private var resting = false             // the engine has given its memory back
    private var messageID = 0
    var heldOmen: Int?                      // the pointer is on it, so it stays

    init() {
        whispers = [
            Whisper(text: "a choir breathing in a stone well", x: -0.52, y: -0.52),
            Whisper(text: "bowed glass", x: 0.52, y: -0.22),
            Whisper(text: "slow sub-bass heartbeat", x: 0.44, y: 0.70),
        ]
        omens = Array(Omens.all.shuffled().prefix(Omens.places.count))
        restore()
        restoring = false
        body.bands = { [player] in player.loudness() }
        body.playhead = { [player] in player.progress() }
        body.figure = Figure(seed: seed, words: prompt)
        engine.onEvent = { [weak self] in self?.receive($0) }
        engine.onExit = { [weak self] reason in
            self?.finish()
            self?.player.settle()
            let barred = reason.contains("not permitted")
            self?.phase = .stopped(barred ? "macOS is keeping Ether out of the folder its models are in. Allow it in System Settings, under Privacy & Security, Files & Folders." : reason)
        }
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.warm()
            self?.body.wake()
        }
        center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveNow()
            self?.engine.stop()
        }
        let tide = Timer.scheduledTimer(withTimeInterval: 12, repeats: true) { [weak self] _ in self?.drift() }
        tide.tolerance = 3
        loadSounds()
        wake()
    }

    /// The words or settings changed: remember them, and let the figure bend to them.
    private func changed() {
        save()
        bend()
        if resting { warm() }
    }

    /// Nearer words pull the figure towards them, harder with more guidance. Banished ones repel it.
    /// Length sets how deep it reaches, steps how fine it is, and change how much of it is let go.
    func bend() {
        let radius = max(body.radius, 1)
        body.words = whispers.prefix(Painter.most).map { whisper in
            let near = Float(whisper.nearness), strict = Float(guidance - 1)
            return Word(place: SIMD2(Float(whisper.x * body.veil.width / radius), Float(-whisper.y * body.veil.height / radius)),
                        half: SIMD2(Float((whisper.half.width + 16) / radius), Float((whisper.half.height + 8) / radius)),
                        stream: whisper.banished ? 0 : 0.35 + 0.65 * near,
                        pull: whisper.banished ? -0.15 - 0.10 * min(strict, 3) : min((0.25 + 0.75 * near) * (0.30 + 0.14 * strict), 0.95))
        }
        body.length = Float(log(max(seconds, 1)) / log(380))
        body.steps = Float(steps)
        if !isWorking { body.noise = source == nil ? 0 : Float(change) * 0.55 }
        body.wake()
    }

    /// Have the engine load what the next sound needs, so that it starts at once.
    private func warm() {
        guard phase == .ready else { return }
        resting = false
        engine.send(["cmd": "warm", "model": model])
    }

    /// One phrase sinks and another surfaces, but only while somebody is there to see it.
    private func drift() {
        guard NSApp.isActive, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              player.isPlaying || CACurrentMediaTime() - body.touched < 20,
              let index = omens.indices.filter({ $0 != heldOmen }).randomElement() else { return }
        replaceOmen(index)
    }

    var longest: Double { limits[model] ?? 380 }
    var isWorking: Bool { if case .working = phase { return true } else { return false } }
    var heard: [Whisper] { whispers.filter { !$0.banished }.sorted { $0.distance < $1.distance } }
    var banished: [Whisper] { whispers.filter(\.banished) }

    // MARK: Prompt

    /// The prompt the model receives: nearest first, with distance spoken as emphasis.
    var prompt: String {
        let tags = heard.filter { $0.text.contains(":") }, words = heard.filter { !$0.text.contains(":") }
        return (tags + words).map { whisper in
            guard !whisper.isLiteral, heard.count > 1 else { return whisper.text }
            switch whisper.weight {
            case .strong: return "prominent " + whisper.text
            case .plain: return whisper.text
            case .faint: return "faint distant " + whisper.text
            }
        }.joined(separator: ", ")
    }

    var negative: String { banished.map(\.text).joined(separator: ", ") }

    func addDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        // Short lists become separate whispers. A written-out sentence stays whole.
        let parts = text.count > 90 ? [text] : text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        for part in parts where !part.isEmpty { add(part) }
    }

    func add(_ text: String) {
        let spot = freeSpot(for: text)
        whispers.append(Whisper(text: text, x: spot.x, y: spot.y))
    }

    func call(_ omen: Int) {
        add(omens[omen])
        replaceOmen(omen)
    }

    func replaceOmen(_ index: Int) {
        let used = Set(omens + whispers.map(\.text))
        if let next = Omens.all.filter({ !used.contains($0) }).randomElement() { omens[index] = next }
    }

    func surprise() {
        whispers = []
        for text in Omens.all.shuffled().prefix(Int.random(in: 3...4)) { add(text) }
        // Uneven distances make for a less even sound.
        for i in whispers.indices {
            let scale = [0.55, 0.74, 0.90].randomElement()! / whispers[i].distance
            let moved = Whisper(text: "", x: whispers[i].x * scale, y: whispers[i].y * scale)
            if crowding(at: (moved.x, moved.y), text: whispers[i].text, ignoring: whispers[i].id) < 0.05 {
                whispers[i].x = moved.x
                whispers[i].y = moved.y
            }
        }
    }

    func move(_ id: UUID, x: Double, y: Double) {
        guard let i = whispers.firstIndex(where: { $0.id == id }) else { return }
        let far = max((x * x + y * y).squareRoot(), 0.001)
        let scale = min(max(far, Whisper.nearest), Whisper.farthest) / far
        whispers[i].x = x * scale
        whispers[i].y = y * scale
    }

    /// Called when a drag ends: banished words do nothing at guidance 1, so make them count.
    func settle() {
        if !banished.isEmpty, guidance < 1.05 {
            guidance = 2
            say("Guidance raised to 2, so that banished words take effect.")
        }
    }

    func remove(_ id: UUID) { whispers.removeAll { $0.id == id } }

    func edit(_ id: UUID) {
        guard let whisper = whispers.first(where: { $0.id == id }) else { return }
        draft = whisper.text
        remove(id)
    }

    private func freeSpot(for text: String) -> (x: Double, y: Double) {
        var best = (x: 0.0, y: -0.72), least = Double.infinity
        for distance in [0.72, 0.58, 0.90] {
            for step in 0..<24 {
                let angle = Double(step) / 24 * 2 * .pi
                let spot = (x: cos(angle) * distance, y: sin(angle) * distance)
                let cost = crowding(at: spot, text: text, ignoring: nil) + Double.random(in: 0...0.03)
                if cost < least { (best, least) = (spot, cost) }
            }
        }
        return best
    }

    /// Rough overlap between a phrase placed at `spot` and the others, in veil units.
    private func crowding(at spot: (x: Double, y: Double), text: String, ignoring: UUID?) -> Double {
        func size(_ text: String) -> (w: Double, h: Double) {
            let lines = Double((text.count - 1) / 20 + 1)
            return (min(Double(text.count), 20) * 0.026 + 0.06, lines * 0.095 + 0.05)
        }
        let mine = size(text)
        return whispers.filter { $0.id != ignoring }.reduce(0) { sum, other in
            let theirs = size(other.text)
            let dx = (mine.w + theirs.w) / 2 - abs(spot.x - other.x)
            let dy = (mine.h + theirs.h) / 2 - abs(spot.y - other.y)
            return sum + (dx > 0 && dy > 0 ? dx * dy * 20 + 0.1 : 0)
        }
    }

    // MARK: Sounds

    func invoke() {
        addDraft()
        guard phase == .ready else { return }
        guard !heard.isEmpty || source != nil || selection != nil else {
            say("Bring at least one word inside the veil first.")
            return
        }
        if !keepSeed { seed = Int.random(in: 0..<1_000_000) }
        let title = heard.prefix(3).map(\.text).joined(separator: ", ")
        var job: [String: Any] = [
            "cmd": "generate", "id": 1, "model": model, "prompt": prompt, "negative": negative,
            "seconds": seconds.rounded(), "steps": Int(steps), "seed": seed, "guidance": guidance,
            "title": String(title.prefix(80)),
        ]
        if let data = try? JSONEncoder().encode(whispers) {
            job["whispers"] = try? JSONSerialization.jsonObject(with: data)
        }
        if let source {
            job["guide"] = source.url.path
            job["change"] = change
        }
        if let selection, let current {
            job["region"] = ["path": current.path, "start": selection.lowerBound, "end": selection.upperBound]
            job["seconds"] = current.seconds
        }
        message = nil
        progress = 0
        phase = .working("Gathering")
        start = source == nil ? 1 : Float(change)
        body.figure = Figure(seed: seed, words: prompt)
        body.noise = start
        body.forming = true
        body.wake()
        player.rouse()
        engine.send(job)
    }

    func stopWorking() { engine.send(["cmd": "cancel"]) }

    func open(_ sound: Sound, play: Bool = true) {
        do {
            try player.load(sound)
            current = sound
            selection = nil
            show(sound)
            if play { player.play() }
        } catch {
            say("This sound can't be opened. Its file may have been moved or deleted.")
        }
    }

    private func show(_ sound: Sound) {
        body.figure = Figure(seed: sound.seed, words: sound.prompt)
        body.field = Seance.outline(sound.peaks)
        body.wake()
    }

    /// Bring back the words and settings that made a sound.
    func recall(_ sound: Sound) {
        if let past = sound.whispers, !past.isEmpty { whispers = past }
        else { whispers = []; add(sound.prompt) }
        if models.contains(sound.model) { model = sound.model }
        seconds = min(max(sound.seconds.rounded(), 1), longest)
        guidance = sound.guidance
        steps = Double(sound.steps)
        change = sound.change ?? change
        seed = sound.seed
        keepSeed = true
        say("Words, settings and seed restored.")
    }

    func reshape(_ url: URL) {
        guard canReshape else {
            say("Reshaping needs the medium model's encoder. Run optimized/mlx/install.sh and choose medium.")
            return
        }
        guard let file = try? AVAudioFile(forReading: url) else {
            say("\(url.lastPathComponent) can't be read as audio. Try a WAV, AIFF, MP3 or FLAC file.")
            return
        }
        let length = Double(file.length) / file.processingFormat.sampleRate
        source = Source(url: url, seconds: length)
        selection = nil
        seconds = min(max(length.rounded(.up), 1), longest)
    }

    func releaseSource() { source = nil }

    func trash(_ sound: Sound) {
        if current?.id == sound.id { player.stop(); current = nil; selection = nil }
        if source?.url == sound.url { releaseSource() }
        let details = Seance.details(for: sound.url)
        NSWorkspace.shared.recycle([sound.url, details]) { [weak self] _, error in
            DispatchQueue.main.async {
                if error == nil { self?.sounds.removeAll { $0.id == sound.id } }
                else { self?.say("This sound could not be moved to the Trash.") }
            }
        }
    }

    private static func details(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(".ether/\(url.deletingPathExtension().lastPathComponent).json")
    }

    private func loadSounds() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let folder = Engine.library.appendingPathComponent(".ether")
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            let found = files.filter { $0.pathExtension == "json" }.compactMap(Seance.read)
                .filter { FileManager.default.fileExists(atPath: $0.path) }
                .sorted { $0.created > $1.created }
            DispatchQueue.main.async {
                guard let self else { return }
                let made = Set(self.sounds.map(\.id))      // while this was loading
                self.sounds += found.filter { !made.contains($0.id) }
                if self.current == nil, !self.isWorking, let latest = self.sounds.first { self.open(latest, play: false) }
            }
        }
    }

    private static func read(_ url: URL) -> Sound? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Sound.self, from: $0) }
    }

    /// Loudness over time as the 64 values that set how wide the figure is.
    static func outline(_ peaks: [Float]) -> [Float] {
        guard peaks.count >= 64 else { return Array(repeating: 0.5, count: 64) }
        let step = Double(peaks.count) / 64
        return smooth((0..<64).map { i in
            let slice = peaks[Int(Double(i) * step)..<Int(Double(i + 1) * step)]
            return slice.reduce(0, +) / Float(slice.count)
        })
    }

    /// Rounds off single spikes, which would tear the cloth.
    private static func smooth(_ values: [Float]) -> [Float] {
        values.indices.map { i in
            let around = values[max(i - 2, 0)...min(i + 2, values.count - 1)]
            return (around.reduce(0, +) + values[i]) / Float(around.count + 1)
        }
    }

    // MARK: Engine

    func wake() {
        guard let root = Engine.findRoot() else { phase = .missing; return }
        phase = .waking
        message = nil
        do { try engine.start(root: root) } catch { phase = .stopped(error.localizedDescription) }
        // The first launch after a build needs permission to read the models, and waits for it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.phase == .waking { self?.message = "Waiting for macOS. If it asks, let Ether into your Documents folder: the models are there." }
        }
    }

    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose the stable-audio-3 folder"
        panel.prompt = "Use this folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard Engine.isRoot(url) else {
            say("That folder has no Ether engine, or optimized/mlx/install.sh hasn't been run in it.")
            return
        }
        UserDefaults.standard.set(url.path, forKey: "root")
        wake()
    }

    private func receive(_ event: [String: Any]) {
        switch event["event"] as? String {
        case "ready":
            message = nil
            models = event["models"] as? [String] ?? []
            canReshape = event["can_reshape"] as? Bool ?? false
            limits = event["max_seconds"] as? [String: Double] ?? [:]
            if !models.contains(model), let first = models.first { model = first }
            seconds = min(seconds, longest)
            phase = models.isEmpty ? .stopped("No sound models are installed. Run optimized/mlx/install.sh.") : .ready
            warm()
        case "stage":
            guard isWorking else { return }
            if event["name"] as? String == "decoding" { phase = .working("Turning it into sound") }
        case "step":
            guard isWorking, let step = event["i"] as? Int, let total = event["n"] as? Int, total > 0 else { return }
            progress = Double(step) / Double(total)
            body.noise = Float(1 - progress) * start
            if let field = event["field"] as? [Double], field.count == 64 { body.field = Seance.smooth(field.map(Float.init)) }
            if step > 0 { phase = .working("Forming, step \(step) of \(total)") }
        case "done":
            finish()
            guard let path = event["record"] as? String, let sound = Seance.read(URL(fileURLWithPath: path)) else {
                say("The sound was saved in Music/Ether, but its details can't be read.")
                return
            }
            sounds.insert(sound, at: 0)
            open(sound)
        case "cancelled":
            finish()
            player.settle()
            if let current { show(current) }
        case "resting":
            resting = true
        case "error":
            finish()
            player.settle()
            say(event["message"] as? String ?? "The sound could not be made.")
        default:
            break
        }
    }

    private func finish() {
        phase = .ready
        body.forming = false
        bend()
    }

    func say(_ text: String) {
        messageID += 1
        let id = messageID
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
            if self?.messageID == id { self?.message = nil }
        }
    }

    // MARK: Memory

    private struct Memory: Codable {
        var whispers: [Whisper]
        var model: String
        var seconds, guidance, steps, change: Double
    }

    /// Waits for a pause, so that dragging doesn't write on every movement.
    private func save() {
        guard !restoring else { return }
        saving?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func saveNow() {
        let memory = Memory(whispers: whispers, model: model, seconds: seconds,
                            guidance: guidance, steps: steps, change: change)
        if let data = try? JSONEncoder().encode(memory) { UserDefaults.standard.set(data, forKey: "memory") }
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: "memory"),
              let memory = try? JSONDecoder().decode(Memory.self, from: data) else { return }
        whispers = memory.whispers
        model = memory.model
        seconds = memory.seconds
        guidance = memory.guidance
        steps = memory.steps
        change = memory.change
    }
}

/// Phrases that drift outside the veil, waiting to be called in.
enum Omens {
    /// Where they surface, in veil radii: the corners, clear of the body.
    static let places: [(x: Double, y: Double)] = [
        (-0.84, -0.94), (0.86, -0.94), (-0.88, 0.94), (0.84, 0.94), (0.02, -1.13),
    ]

    static let all = [
        "whispering behind a wall", "breath on a cold microphone", "a lullaby hummed underwater",
        "wet stone dripping", "bowed cymbal", "singing wine glasses", "silk dragged over strings",
        "harmonium exhaling", "reversed piano", "broken music box", "tape hiss and dust",
        "a door in an empty house", "moth wings against a lamp", "distant thunder", "sub-bass pulse",
        "808 heartbeat", "granular shimmer", "glitching IDM percussion", "detuned strings",
        "a cello groaning", "church bell under water", "radio static voices", "theremin sigh",
        "slow hip hop drums", "footsteps on wet leaves", "velvet bass drone", "metal scraping softly",
        "a throat singing low", "wind through a keyhole", "crackling vinyl", "ritual frame drum",
        "a gasp in the dark", "prepared piano", "vibraphone in fog", "insects at midnight",
        "ice cracking on a lake", "an organ in an empty cathedral", "warm analogue synth swell",
        "dark ambient guitar", "pointillist plucks", "chains in slow motion", "a kiss close to the ear",
        "saxophone smoke", "dread building slowly", "a whale calling", "cavernous reverb",
    ]
}
