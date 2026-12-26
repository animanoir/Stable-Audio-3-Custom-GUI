import AppKit
import Combine
import UniformTypeIdentifiers

/// What the display at the top says.
final class Status: ObservableObject {
    @Published var line = "Starting"
    @Published var detail: String?          // nil shows a summary of the settings
    @Published var progress: Double?
    @Published var warning: String?
}

/// The prompt, kept apart from the settings so that typing only redraws what shows it.
final class Script: ObservableObject {
    @Published var text = ""
    @Published var tokens: Int?
    @Published var cut: Int?                // where the model stops reading, in UTF-16 units
    var focus: () -> Void = {}              // puts the cursor in the prompt
}

/// The state of the app: the recipe for the next sound, the sounds made so far and the one that is open.
final class Studio: ObservableObject {
    enum Phase {
        case starting, ready, working
        case missing                        // the stable-audio-3 folder can't be found
        case stopped                        // the engine quit
    }

    static let mostSources = 5, mostLoras = 3, mostParts = 10

    @Published private(set) var phase = Phase.starting
    @Published private(set) var installed: [String] = []

    @Published var recipe = Recipe() { didSet { recipeChanged(from: oldValue) } }
    @Published var fits = true { didSet { fit() } }             // Length follows the sources
    @Published var seed = Int.random(in: 0..<1_000_000)
    @Published var keepsSeed = false
    @Published var variations = 1
    @Published var options = Options() { didSet { optionsChanged(from: oldValue) } }

    @Published private(set) var sounds: [Sound] = []
    @Published private(set) var current: Sound?
    @Published var favorites: Set<String> = []                  // the names of their files. See Favorites.swift
    @Published var seeking = 0                                  // goes up when the field above the sounds is asked for
    @Published var parts: [ClosedRange<Double>] = []            // selected in the current sound
    @Published var partChange = 1.0

    @Published var presets: [String] = []                       // their names. See Presets.swift
    @Published var preset: ActivePreset?
    @Published var naming: Naming?                              // a preset is getting a name
    @Published var previous: (state: Preset, preset: ActivePreset?)?        // what was here before the last one

    let script = Script(), status = Status(), player = Player(), store = ModelStore()
    private let engine = Engine()
    private var limits: [String: Double] = [:]
    private var resting = false                                 // the engine has given its memory back
    private var stale = false                                   // a model was installed since it started
    private var redoing: [ClosedRange<Double>]?                 // the parts being made again
    private var queue: [Sound] = []                             // variations waiting to be heard
    private var made = 0, began = Date.now
    private var counted = 0
    private var ownLength: Double?                              // the Length from before the sources set it
    private var watching: Set<AnyCancellable> = []

    init() {
        restoreMemory()
        engine.onEvent = { [weak self] in self?.receive($0) }
        engine.onExit = { [weak self] reason in self?.engineEnded(reason) }
        player.onEnd = { [weak self] in
            guard let self, !self.queue.isEmpty else { return }
            self.show(self.queue.removeFirst(), play: true)
        }
        store.onInstall = { [weak self] in self?.restart() }
        script.$text.debounce(for: .seconds(0.12), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.count() }.store(in: &watching)
        objectWillChange.map { _ in }.merge(with: script.objectWillChange.map { _ in })
            .debounce(for: .seconds(0.6), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.saveMemory() }.store(in: &watching)
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.resting == true { self?.warm() }
            self?.findPresets()
        }
        center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveMemory()
            self?.store.cancel()
            self?.engine.stop()
        }
        loadSounds()
        start()
    }

    var longest: Double { limits[recipe.model] ?? (recipe.model.hasPrefix("medium") ? 380 : 120) }
    var enginePID: pid_t? { engine.pid }

    // MARK: Recipe

    private func recipeChanged(from old: Recipe) {
        if recipe.used != old.used || recipe.from != old.from || recipe.method != old.method
            || recipe.crossfade != old.crossfade || recipe.gap != old.gap { fit() }
        if recipe.model != old.model { warm() }
    }

    /// Makes the sound as long as its sources, if that is wanted. Without them, Length is again what it was before.
    private func fit() {
        guard fits else { ownLength = nil; return }
        if let length = recipe.sourceLength {
            if ownLength == nil { ownLength = recipe.seconds }
            setSeconds((length * 100).rounded(.up) / 100)
        } else if let length = ownLength {
            ownLength = nil
            setSeconds(length)
        }
    }

    private func setSeconds(_ value: Double) {
        let seconds = min(max(value, 0.5), longest)
        if recipe.seconds != seconds { recipe.seconds = seconds }
    }

    /// A length chosen by hand no longer follows the sources.
    func setLength(_ value: Double) {
        if fits, !recipe.used.isEmpty { fits = false }
        ownLength = nil
        setSeconds(value)
    }

    /// The Base models need other settings than the ones tuned from them, so they change together.
    func choose(model: String) {
        let was = recipe.isBase
        recipe.model = model
        setSeconds(recipe.seconds)
        guard recipe.isBase != was else { return }
        recipe.steps = recipe.isBase ? 50 : 8
        recipe.guidance = recipe.isBase ? 7 : 1
        recipe.sampler = "auto"
        status.warning = recipe.isBase
            ? "Base models need more work, so Steps is now 50 and Guidance 7."
            : "Steps is back at 8 and Guidance at 1, as this model was tuned for."
    }

    /// The prompt and every setting, as they are.
    var now: Preset {
        var recipe = recipe
        recipe.prompt = script.text
        return Preset(recipe: recipe, fits: fits, seed: seed, keepsSeed: keepsSeed, variations: variations, partChange: partChange)
    }

    /// Puts a prompt and its settings in place, without the files that are gone. False if there were any.
    @discardableResult func apply(_ new: Preset) -> Bool {
        var wanted = new.recipe
        wanted.sources.removeAll { !FileManager.default.fileExists(atPath: $0.path) }
        wanted.loras.removeAll { !FileManager.default.fileExists(atPath: $0.path) }
        if let lender = wanted.harmony.sound, !FileManager.default.fileExists(atPath: lender.path) { wanted.harmony.sound = nil }
        script.text = wanted.prompt
        ownLength = nil
        (fits, recipe) = (false, wanted)            // Length first stays as it is given
        (fits, seed, keepsSeed, variations, partChange) = (new.fits, new.seed, new.keepsSeed, new.variations, new.partChange)
        return wanted == new.recipe
    }

    /// Every setting back to how the chosen model was tuned. The prompt, the sources, the LoRAs and what the sound leans on stay.
    func useDefaults() {
        var fresh = Recipe()
        (fresh.model, fresh.negative, fresh.sources, fresh.loras) = (recipe.model, recipe.negative, recipe.sources, recipe.loras)
        (fresh.from, fresh.harmony) = (recipe.from, recipe.harmony)
        (fresh.harmony.pull, fresh.harmony.loose) = (Harmony.usualPull, Harmony.usualLoose)
        if fresh.isBase { (fresh.steps, fresh.guidance) = (50, 7) }
        recipe = fresh
        (fits, keepsSeed, variations, partChange) = (true, false, 1, 1)
        status.warning = "All settings are back to normal. The prompt and the sources are untouched."
    }

    // MARK: Sources

    /// Adds sounds to start from, in order, as long as there is room.
    func add(_ urls: [URL], at index: Int? = nil) {
        var fresh: [Source] = [], refused: [String] = []
        for url in urls {
            if let seconds = Overview.seconds(of: url) { fresh.append(Source(path: url.path, seconds: seconds)) }
            else { refused.append(url.lastPathComponent) }
        }
        insert(fresh, at: index)
        if !refused.isEmpty { status.warning = "This can't be read as audio: \(refused.joined(separator: ", ")). Try WAV, AIFF, MP3, M4A or FLAC." }
    }

    private func insert(_ fresh: [Source], at index: Int?) {
        let room = Studio.mostSources - recipe.sources.count
        if fresh.count > room {
            status.warning = "There is room for five sounds. " + (room == 0 ? "Remove one first." : "Only the first \(room) were added.")
        }
        guard room > 0, !fresh.isEmpty else { return }
        var wanted = recipe
        wanted.sources.insert(contentsOf: fresh.prefix(room), at: min(index ?? recipe.sources.count, recipe.sources.count))
        if wanted.from == .prompt { wanted.from = .sources }        // whoever adds a sound wants it to be used
        recipe = wanted
    }

    /// What is missing before Generate can start, and what to do about it. Without its sounds, neither Sources
    /// nor Blend makes anything: a sound from the prompt alone would pass for one of theirs.
    var lack: (what: String, remedy: String)? {
        switch recipe.from {
        case .sources where recipe.sources.isEmpty: ("Sources is empty", "Drop a sound in, or choose Prompt Only.")
        case .blend where recipe.sources.isEmpty: ("Blend is empty", "Drop two or more sounds in, or choose Prompt Only.")
        case .blend where !recipe.sources.contains { $0.amount > 0 }: ("There is nothing in the blend", "Every sound is turned down to 0. Turn one up.")
        default: nil
        }
    }

    /// The selected parts of the open sound, or all of it.
    func useCurrentAsSource() {
        guard let current else { return }
        if parts.isEmpty { insert([Source(path: current.path, seconds: current.seconds)], at: nil) }
        else { insert(parts.map { Source(path: current.path, start: $0.lowerBound, end: $0.upperBound, seconds: $0.upperBound - $0.lowerBound) }, at: nil) }
    }

    /// Moves a source so that it ends up in front of the one now at `target`.
    func moveSource(_ index: Int, to target: Int) {
        guard recipe.sources.indices.contains(index), target != index, target != index + 1 else { return }
        var sources = recipe.sources
        let moved = sources.remove(at: index)
        sources.insert(moved, at: min(target > index ? target - 1 : target, sources.count))
        recipe.sources = sources
    }

    func removeSource(_ index: Int) {
        if recipe.sources.indices.contains(index) { recipe.sources.remove(at: index) }
    }

    func setAmount(_ index: Int, to amount: Double) {
        if recipe.sources.indices.contains(index) { recipe.sources[index].amount = amount }
    }

    func makeAmountsEqual() {
        var sources = recipe.sources
        for i in sources.indices { sources[i].amount = Source.usual }
        recipe.sources = sources
    }

    func name(of source: Source) -> String {
        sounds.first { $0.path == source.path }?.title ?? source.url.deletingPathExtension().lastPathComponent
    }

    /// "Blend of solo cello, rain and glass": the first words of every sound that is in it, also by way of another blend.
    private var blendTitle: String {
        var names: [String] = []
        for source in recipe.sources where source.amount > 0 {
            let name = name(of: source)
            let parts = name.hasPrefix("Blend of ") ? name.dropFirst(9).replacingOccurrences(of: " and ", with: ", ").components(separatedBy: ", ")
                : [(name.split { ",.;:|".contains($0) }.first ?? "").split(separator: " ").prefix(3).joined(separator: " ")]
            for part in parts where !part.isEmpty && !names.contains(part) { names.append(part) }
        }
        let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + " and " + names.last! : names.first ?? "sounds"
        return String("Blend of \(list)".prefix(90))
    }

    /// Whether the prompt counts for what can be made now: with Generate, or with Redo Part if a part is selected.
    var heedsPrompt: Bool { recipe.usesModel || !parts.isEmpty }

    /// How many sounds Generate makes. Without the model nothing is left to chance, so they would all be the same.
    var howMany: Int { recipe.usesModel || recipe.harmony.isOn ? variations : 1 }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = UTType.sounds
        panel.allowsMultipleSelection = true
        panel.message = recipe.from == .blend ? "Choose up to five sounds to blend" : "Choose up to five sounds to start from"
        panel.prompt = "Add"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func chooseLoras() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "safetensors") ?? .data]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        if panel.runModal() == .OK { addLoras(panel.urls) }
    }

    func addLoras(_ urls: [URL]) {
        let fresh = urls.filter { $0.pathExtension == "safetensors" }.map { Lora(path: $0.path) }
        if fresh.count < urls.count { status.warning = "LoRAs have to be .safetensors files." }
        recipe.loras += fresh.prefix(Studio.mostLoras - recipe.loras.count)
    }

    // MARK: Options

    private func optionsChanged(from old: Options) {
        guard options.rest != old.rest else { return }
        engine.send(["cmd": "rest", "after": options.rest])
        if old.rest == 0 { warm() }
    }

    var libraryName: String { (Engine.library.path as NSString).abbreviatingWithTildeInPath }

    func chooseLibrary() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = Engine.library
        panel.message = "Choose where new sounds are saved. The list shows the sounds in that folder."
        if panel.runModal() == .OK, let url = panel.url { useLibrary(url) }
    }

    func useLibrary(_ url: URL) {
        guard FileManager.default.isWritableFile(atPath: url.path) else {
            status.warning = "Ether isn't allowed to save in “\(url.lastPathComponent)”. Choose another folder."
            return
        }
        Engine.library = url
        (sounds, favorites) = ([], [])
        loadSounds()
        status.warning = "New sounds are saved in \(libraryName)."
    }

    // MARK: Making sounds

    /// Makes new sounds with the current settings, or with `redo`, the selected parts of the open one again.
    func generate(redo: Bool = false) {
        guard phase == .ready, redo || lack == nil else { return }
        status.warning = nil
        guard installed.contains(recipe.model) else {
            status.warning = "\(ModelStore.title(recipe.model)) isn't installed yet. Get it in Models, or choose another one."
            return
        }
        if let riddle = recipe.harmony.riddle, recipe.harmony.isOn {
            status.warning = "“\(riddle)” isn't a chord. Write chords like Dm, F#m7 or D/F#, and - for a moment without one."
            return
        }
        guard (try? FileManager.default.createDirectory(at: Engine.library, withIntermediateDirectories: true)) != nil else {
            status.warning = "The folder for sounds can't be reached: \(libraryName). Connect its disk, or choose another folder in Options."
            return
        }
        var recipe = recipe
        recipe.prompt = script.text
        let isNamed = !recipe.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (redo || recipe.usesModel)
        var title = isNamed ? Tags.title(of: recipe.prompt) : ""
        var job: [String: Any] = ["cmd": "generate", "folder": Engine.library.path]
        redoing = nil
        if redo { recipe.from = .prompt }
        if recipe.from == .prompt { recipe.sources = [] }           // so that a sound only names what it was made from
        if !recipe.harmony.isOn { recipe.harmony = Harmony() }
        if recipe.harmony.kind != .sound { recipe.harmony.sound = nil }
        if redo {
            guard let current, !parts.isEmpty else { return }
            recipe.seconds = current.seconds
            job["region"] = ["path": current.path, "change": partChange, "spans": parts.map { [$0.lowerBound, $0.upperBound] }]
            redoing = parts
            if title.isEmpty { title = current.title }
        } else if title.isEmpty, let first = recipe.sources.first {
            title = recipe.from == .blend ? blendTitle : "From " + first.url.deletingPathExtension().lastPathComponent
        }
        if !keepsSeed { seed = Int.random(in: 0..<1_000_000) }
        let count = redo ? variations : howMany
        job["seeds"] = (0..<count).map { seed + $0 }
        job["title"] = title.isEmpty ? "Untitled" : title
        job["recipe"] = (try? JSONEncoder().encode(recipe)).flatMap { try? JSONSerialization.jsonObject(with: $0) }
        (phase, made, began, resting) = (.working, 0, .now, false)
        queue = []
        status.line = count > 1 ? "Making sound 1 of \(count)" : redo ? "Making the part again" : "Making the sound"
        status.detail = "Getting ready"
        status.progress = 0
        if options.autoplay { player.rouse() }
        engine.send(job)
    }

    func cancel() { engine.send(["cmd": "cancel"]) }

    private func arrived(_ sound: Sound, index: Int) {
        made += 1
        sounds.insert(sound, at: 0)
        if index > 0, !options.autoplay { return }
        if index > 0, player.isPlaying, !player.loops { queue.append(sound); return }
        show(sound, play: options.autoplay)
    }

    // MARK: Sounds

    /// Opens a sound because the user asked for it.
    func open(_ sound: Sound) {
        queue = []
        redoing = nil
        show(sound, play: true)
    }

    private func show(_ sound: Sound, play: Bool) {
        do { try player.load(sound.url) } catch {
            status.warning = "\(sound.title) can't be opened. Its file may have been moved or deleted."
            return
        }
        current = sound
        parts = redoing ?? []
        if let part = parts.first { player.seek(max(part.lowerBound - 1.5, 0)) }     // straight to what is new
        if play { player.play() }
    }

    /// Opens any audio file in the player, to hear it or to select a part of it.
    func open(file url: URL, then: @escaping () -> Void = {}) {
        if let known = sounds.first(where: { $0.path == url.path }) { open(known); then(); return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let seconds = Overview.seconds(of: url), peaks = Overview.peaks(of: url)
            DispatchQueue.main.async {
                guard let seconds, let peaks else {
                    self?.status.warning = "\(url.lastPathComponent) can't be read as audio. Try WAV, AIFF, MP3, M4A or FLAC."
                    return
                }
                self?.open(Sound(file: url, seconds: seconds, peaks: peaks))
                then()
            }
        }
    }

    /// Brings back everything that made a sound, so that Generate would make it again.
    func restore(_ sound: Sound) {
        guard let past = sound.recipe else { return }
        previous = (now, preset)
        let isComplete = apply(Preset(recipe: past, fits: false, seed: sound.seed, keepsSeed: true, variations: 1, partChange: partChange))
        preset = nil
        if let region = sound.region, FileManager.default.fileExists(atPath: region.path) {
            partChange = region.change
            open(file: URL(fileURLWithPath: region.path)) { [weak self] in self?.parts = region.parts }
            status.warning = "Its settings, its seed and the sound it was made from are back. Press Redo Part to make it again."
        } else {
            status.warning = "Its settings and seed are back" + (!isComplete ? ", but some of the files it used are gone."
                : sound.isOlder ? ". Sounds count for more now than when it was made, so it will come out different." : ". Generate makes the same sound.")
        }
    }

    func trash(_ doomed: [Sound]) {
        for sound in doomed {
            if current?.id == sound.id { player.stop(); current = nil; parts = [] }
            let details = sound.url.deletingLastPathComponent()
                .appendingPathComponent(".ether/\(sound.url.deletingPathExtension().lastPathComponent).json")
            NSWorkspace.shared.recycle([sound.url, details]) { [weak self] _, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if error != nil { self.status.warning = "\(sound.title) could not be moved to the Trash."; return }
                    self.sounds.removeAll { $0.id == sound.id }
                    if self.isFavorite(sound) { self.setFavorite([sound], false) }
                    self.recipe.sources.removeAll { $0.path == sound.path }
                    if self.recipe.harmony.sound?.path == sound.path { self.recipe.harmony.sound = nil }
                }
            }
        }
    }

    private func loadSounds() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let library = Engine.library
            let details = library.appendingPathComponent(".ether")
            let files = (try? FileManager.default.contentsOfDirectory(atPath: details.path)) ?? []
            let found = files.filter { $0.hasSuffix(".json") }.compactMap { Studio.read(details.appendingPathComponent($0)) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
                .sorted { $0.created > $1.created }
            DispatchQueue.main.async {
                guard let self, library == Engine.library else { return }
                let made = Set(self.sounds.map(\.id))           // while this was loading
                self.sounds += found.filter { !made.contains($0.id) }
                self.favorites = Studio.readFavorites() ?? []       // only now: one may have been added meanwhile
                if self.current == nil, let latest = self.sounds.first { self.show(latest, play: false) }
            }
        }
    }

    /// A sound from its description. The folder they are in may have been moved since it was made.
    private static func read(_ url: URL) -> Sound? {
        guard var sound = (try? Data(contentsOf: url)).flatMap({ try? JSONDecoder().decode(Sound.self, from: $0) }) else { return nil }
        let beside = url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".wav")
        if FileManager.default.fileExists(atPath: beside.path) { sound.path = beside.path }
        return sound
    }

    // MARK: Engine

    func start() {
        store.root = Engine.findRoot()
        guard let root = store.root else {
            phase = .missing
            status.line = "Where is Stable Audio 3?"
            status.detail = "Choose the stable-audio-3 folder"
            return
        }
        phase = .starting
        status.line = "Starting"
        status.detail = "One moment"
        store.list()
        do { try engine.start(root: root) } catch { engineEnded(error.localizedDescription) }
        // The first launch after a build needs permission to read the models, and waits for it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.phase == .starting { self?.status.warning = "Waiting for macOS. If it asks, let Ether into your Documents folder: the models are there." }
        }
    }

    /// Newly installed models are only seen by a new engine. A sound in the making is finished first.
    private func restart() {
        if phase == .working { stale = true; return }
        stale = false
        engine.stop()
        start()
    }

    private func engineEnded(_ reason: String) {
        phase = .stopped
        player.settle()
        status.progress = nil
        status.line = "The sound engine has stopped"
        status.detail = nil
        status.warning = reason.contains("not permitted")
            ? "macOS keeps Ether out of the folder its models are in. Allow it in System Settings, under Privacy & Security, Files & Folders." : reason
    }

    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose the stable-audio-3 folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard Engine.isRoot(url) else {
            status.warning = "That folder has no Ether engine in it, or optimized/mlx/install.sh hasn't been run there."
            return
        }
        UserDefaults.standard.set(url.path, forKey: "root")
        start()
    }

    /// Has the engine load what the next sound needs, so that it starts at once.
    private func warm() {
        guard phase == .ready, options.rest != 0 else { return }
        resting = false
        engine.send(["cmd": "warm", "model": recipe.model])
    }

    private func count() {
        counted += 1
        engine.send(["cmd": "count", "text": script.text, "key": counted])
    }

    private func receive(_ event: [String: Any]) {
        switch event["event"] as? String {
        case "ready":
            installed = event["models"] as? [String] ?? []
            limits = event["max_seconds"] as? [String: Double] ?? [:]
            phase = .ready
            status.warning = installed.isEmpty ? "No model is installed yet. Open Models to get one." : nil
            settled("Ready")
            if !installed.contains(recipe.model), let first = installed.first { choose(model: first) }
            count()
            engine.send(["cmd": "rest", "after": options.rest])
            warm()
        case "step":
            guard phase == .working, let step = event["i"] as? Int, let steps = event["n"] as? Int, steps > 0,
                  let index = event["index"] as? Int, let total = event["count"] as? Int else { return }
            if total > 1 { status.line = "Making sound \(index + 1) of \(total)" }
            if step > 0 { status.detail = "Step \(step) of \(steps)" }
            status.progress = (Double(index) + Double(step) / Double(steps)) / Double(total)
        case "decoding":
            if phase == .working { status.detail = "Turning it into audio" }
        case "done":
            guard let path = event["record"] as? String, let sound = Studio.read(URL(fileURLWithPath: path)) else {
                status.warning = "The sound was saved in \(libraryName), but its details can't be read."
                return
            }
            arrived(sound, index: event["index"] as? Int ?? 0)
        case "finished":
            let took = String(format: "%.1f s", Date.now.timeIntervalSince(began))
            phase = .ready
            settled(made == 1 ? "Made in \(took)" : "Made \(made) sounds in \(took)")
        case "cancelled":
            phase = .ready
            settled(made == 0 ? "Stopped" : "Stopped after \(made) of \(variations)")
            player.settle()
        case "error":
            phase = .ready
            settled("That didn't work")
            player.settle()
            status.warning = event["message"] as? String
        case "tokens":
            guard event["key"] as? Int == counted else { return }
            script.tokens = event["count"] as? Int
            script.cut = event["cut"] as? Int
        case "resting":
            resting = true
        default:
            break
        }
    }

    private func settled(_ line: String) {
        status.line = line
        status.detail = nil
        status.progress = nil
        if stale { restart() }
    }

    // MARK: Memory

    /// What the app remembers between launches.
    private struct Memory: Codable {
        var now: Preset
        var options: Options
        var preset: String?         // the name of the one that is on
    }

    private func saveMemory() {
        if let data = try? JSONEncoder().encode(Memory(now: now, options: options, preset: preset?.name)) { UserDefaults.standard.set(data, forKey: "studio") }
    }

    private func restoreMemory() {
        presets = Preset.names
        guard let data = UserDefaults.standard.data(forKey: "studio") else { return }
        if let memory = try? JSONDecoder().decode(Memory.self, from: data) {
            var now = memory.now
            // What used to be the usual Change, and wasn't chosen, is the usual one again.
            let isOld = !String(decoding: data, as: UTF8.self).contains(#""from""#)
            if isOld, memory.preset == nil, [0.45, 0.7].map(Recipe.reached).contains(now.recipe.change) { now.recipe.change = Recipe().change }
            options = memory.options
            apply(now)
            if let name = memory.preset, let saved = Preset.read(name) { preset = ActivePreset(name: name, saved: saved) }
        } else if let now = try? JSONDecoder().decode(Preset.self, from: data) {        // as version 2.0 kept it
            apply(now)
        }
    }
}
