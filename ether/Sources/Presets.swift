import AppKit
import SwiftUI

/// The prompt and everything it is used with. A preset is one of these in a file, and the app keeps
/// one between launches.
struct Preset: Codable, Equatable {
    var recipe: Recipe          // a preset without a prompt leaves the one in the window alone
    var anySources = false      // so does one that was saved without its sources
    var fits = true             // Length follows the sources
    var seed = 0
    var keepsSeed = false
    var variations = 1
    var partChange = 1.0

    /// This, without what `preset` doesn't hold either.
    func limited(to preset: Preset) -> Preset {
        var copy = self
        if preset.recipe.prompt.isEmpty { copy.recipe.prompt = "" }
        if preset.anySources { (copy.recipe.sources, copy.anySources) = ([], true) }
        return copy
    }

    /// Whether anything was changed since `preset` was put on.
    func differs(from preset: Preset) -> Bool {
        var copy = limited(to: preset)
        if !keepsSeed, !preset.keepsSeed { copy.seed = preset.seed }            // new for every sound
        if fits, preset.fits, !recipe.used.isEmpty { copy.recipe.seconds = preset.recipe.seconds }
        return copy != preset
    }
}

extension Preset {
    /// Missing values fall back to the defaults, so older files keep working. Numbers that would be too
    /// much for the controls are brought into their range: the file may come from anywhere.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(recipe: try values.decode(Recipe.self, forKey: .recipe))
        func read<T: Decodable>(_ key: CodingKeys, into value: inout T) {
            if let found = try? values.decode(T.self, forKey: key) { value = found }
        }
        read(.anySources, into: &anySources); read(.fits, into: &fits); read(.seed, into: &seed)
        read(.keepsSeed, into: &keepsSeed); read(.variations, into: &variations); read(.partChange, into: &partChange)
        recipe.steps = min(max(recipe.steps, 1), 100)
        recipe.seconds = min(max(recipe.seconds, 0.5), 380)
        recipe.sources = Array(recipe.sources.prefix(Studio.mostSources))
        recipe.loras = Array(recipe.loras.prefix(Studio.mostLoras))
        seed = min(max(seed, 0), 4_294_967_000)
        variations = min(max(variations, 1), 20)
        partChange = min(max(partChange, 0.05), 1)
    }

    // MARK: Files. The name of the file is the name of the preset.

    static let folder = Engine.home.appendingPathComponent("Presets", isDirectory: true)
    static func file(_ name: String) -> URL { folder.appendingPathComponent(name + ".json") }

    static var names: [String] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
            .filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// What was typed, as a file can be called.
    static func cleaned(_ name: String) -> String {
        let plain = name.components(separatedBy: CharacterSet(charactersIn: "/:").union(.newlines)).joined(separator: "-")
        return String(plain.drop { $0 == "." || $0.isWhitespace }.prefix(60)).trimmingCharacters(in: .whitespaces)
    }

    static func read(_ name: String) -> Preset? {
        guard let data = try? Data(contentsOf: file(name)), let preset = try? JSONDecoder().decode(Preset.self, from: data) else { return nil }
        return preset.withPaths { ($0 as NSString).expandingTildeInPath }
    }

    func write(as name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: Preset.folder, withIntermediateDirectories: true)
        // "~" instead of the home folder, so that a preset can be given away without the name of its owner.
        try encoder.encode(withPaths { ($0 as NSString).abbreviatingWithTildeInPath }).write(to: Preset.file(name), options: .atomic)
    }

    private func withPaths(_ change: (String) -> String) -> Preset {
        var copy = self
        for i in copy.recipe.sources.indices { copy.recipe.sources[i].path = change(copy.recipe.sources[i].path) }
        for i in copy.recipe.loras.indices { copy.recipe.loras[i].path = change(copy.recipe.loras[i].path) }
        if let lender = copy.recipe.harmony.sound { copy.recipe.harmony.sound!.path = change(lender.path) }
        return copy
    }
}

/// The preset that is on, as its file has it.
struct ActivePreset: Equatable {
    var name: String
    var saved: Preset
}

enum Naming { case saving, renaming }

extension Studio {
    var presetIsChanged: Bool { preset.map { now.differs(from: $0.saved) } ?? false }

    /// Looks at the files again, which may have been changed in Finder.
    func findPresets() {
        let names = Preset.names
        if names != presets { presets = names }
        let active = preset.flatMap { old in names.contains(old.name) ? Preset.read(old.name).map { ActivePreset(name: old.name, saved: $0) } : nil }
        if active != preset { preset = active }
    }

    /// Puts a preset on, and remembers what it replaces.
    func recall(_ name: String) {
        guard let saved = Preset.read(name) else {
            status.warning = "“\(name)” can't be read. Its file may have been moved, deleted or damaged."
            findPresets()
            return
        }
        let old = now
        var wanted = saved
        if saved.recipe.prompt.isEmpty { wanted.recipe.prompt = old.recipe.prompt }
        if saved.anySources { wanted.recipe.sources = old.recipe.sources }
        previous = (old, preset)
        let isComplete = apply(wanted)
        preset = ActivePreset(name: name, saved: saved)
        let model = saved.recipe.model, sources = saved.recipe.sources.count
        status.warning = "“\(name)” is on" + (!isComplete ? ", but some of the files it used are gone."
            : !installed.isEmpty && !installed.contains(model) ? ". It needs \(ModelStore.title(model)), which isn't installed yet: get it in Models."
            : sources > 0 ? sources == 1 ? ", with its source." : ", with its \(sources) sources."
            : !saved.anySources && !old.recipe.sources.isEmpty ? ". It has no sources, so the list is empty now."
            : saved.recipe.prompt.isEmpty && !old.recipe.prompt.isEmpty ? ". It has no prompt, so yours stays." : ".")
    }

    /// What was here before the last preset, or before the settings of a sound came back. Used twice, it
    /// goes there and back again.
    func bringBackPrevious() {
        guard let back = previous else { return }
        previous = (now, preset)
        apply(back.state)
        preset = back.preset
        findPresets()
        status.warning = "The previous prompt and settings are back."
    }

    /// Saves over the preset that is on, or asks for a name if there is none.
    func savePreset() {
        if let preset { save(now.limited(to: preset.saved), as: preset.name) } else { naming = .saving }
    }

    func savePreset(as name: String, withPrompt: Bool, withSources: Bool) {
        var wanted = now
        if !withPrompt { wanted.recipe.prompt = "" }
        if !withSources { (wanted.recipe.sources, wanted.anySources) = ([], true) }
        save(wanted, as: name)
    }

    private func save(_ wanted: Preset, as name: String) {
        do {
            // On most disks "dub" and "Dub" are one file, which would keep its old name.
            if let old = presetNamed(name), old != name { try move(old, to: name) }
            try wanted.write(as: name)
            preset = ActivePreset(name: name, saved: wanted)
            findPresets()
            let left = [("the prompt", wanted.recipe.prompt.isEmpty && !script.text.isEmpty), ("the sources", wanted.anySources && !recipe.sources.isEmpty)]
                .filter(\.1).map(\.0).joined(separator: " and ")
            status.warning = "“\(name)” is saved" + (left.isEmpty ? "." : ", without \(left).")
        } catch {
            status.warning = "“\(name)” could not be saved. \(error.localizedDescription)"
        }
    }

    func renamePreset(to name: String) {
        guard let old = preset?.name, old != name else { return }
        do {
            if let other = presetNamed(name), other != old { throw POSIXError(.EEXIST) }
            try move(old, to: name)
            preset?.name = name
            findPresets()
        } catch {
            status.warning = "“\(old)” could not be renamed. \(error.localizedDescription)"
        }
    }

    /// Never takes the place of another preset. Unlike with FileManager, nothing but the capitals can change.
    private func move(_ old: String, to new: String) throws {
        let isSame = old.caseInsensitiveCompare(new) == .orderedSame
        guard renamex_np(Preset.file(old).path, Preset.file(new).path, isSame ? 0 : UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    func trashPreset() {
        guard let name = preset?.name else { return }
        NSWorkspace.shared.recycle([Preset.file(name)]) { [weak self] _, error in
            DispatchQueue.main.async {
                self?.status.warning = error == nil ? "“\(name)” is in the Trash. The settings stay as they are." : "“\(name)” could not be moved to the Trash."
                self?.findPresets()
            }
        }
    }

    /// The preset with this name, however its capitals are written.
    func presetNamed(_ name: String) -> String? { presets.first { $0.caseInsensitiveCompare(name) == .orderedSame } }

    /// A name for a new preset that is still free: its own with the next number, or the first words of the prompt.
    var suggestedName: String {
        var name = preset?.name ?? ""
        if name.isEmpty, !script.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            for word in Tags.title(of: script.text).split(separator: " ") {
                guard name.isEmpty || name.count + word.count < 36 else { break }
                name += (name.isEmpty ? "" : " ") + word
            }
            name = Preset.cleaned(name.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:")))
        }
        guard !name.isEmpty, presetNamed(name) != nil else { return name }
        let number = name.range(of: #" \d{1,3}$"#, options: .regularExpression)
        let stem = number.map { String(name[..<$0.lowerBound]) } ?? name, last = number.flatMap { Int(name[$0].dropFirst()) } ?? 1
        return ((last + 1)...).lazy.map { "\(stem) \($0)" }.first { self.presetNamed($0) == nil } ?? name
    }
}

/// The line above the prompt: the button that empties it, and the presets.
struct PromptHeader: View {
    @EnvironmentObject private var studio: Studio
    @EnvironmentObject private var script: Script

    var body: some View {
        HStack(spacing: 8) {
            Heading("Prompt", hint: "prompt")
            Button("Clear") {
                script.text = ""
                script.focus()
            }
            .buttonStyle(PushButton()).disabled(script.text.isEmpty || !studio.heedsPrompt).padding(.leading, 6)
            .help("Empty the prompt. ⌘Z brings it back.")
            .accessibilityLabel("Clear the prompt")
            Spacer(minLength: 0)
            if let naming = studio.naming { NamingBar(naming: naming).id(naming) } else { menu }
        }
        .frame(height: 20)
    }

    @ViewBuilder private var menu: some View {
        let isChanged = studio.presetIsChanged
        Text("Preset:").typeset().inked(.label).etched()
        Menu {
            ForEach(studio.presets, id: \.self) { name in
                Toggle(name, isOn: Binding(get: { name == studio.preset?.name }, set: { _ in studio.recall(name) }))
            }
            if !studio.presets.isEmpty { Divider() }
            if let name = studio.preset?.name {
                Button("Save “\(name)”") { studio.savePreset() }.disabled(!isChanged)
                Button("Save As…") { studio.naming = .saving }
                Button("Rename “\(name)”…") { studio.naming = .renaming }
                Button("Move “\(name)” to Trash") { studio.trashPreset() }
            } else {
                Button("Save as Preset…") { studio.naming = .saving }
            }
            Divider()
            if studio.previous != nil { Button("Bring Back Previous Prompt and Settings") { studio.bringBackPrevious() } }
            Button("Show Presets in Finder") {
                try? FileManager.default.createDirectory(at: Preset.folder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(Preset.folder)
            }
        } label: {
            PopupFace(text: studio.preset.map { isChanged ? "\($0.name) (changed)" : $0.name } ?? "None")
        }
        .popupMenu()
        .frame(width: 230)
        .accessibilityLabel("Preset")
        .accessibilityValue(studio.preset.map { isChanged ? "\($0.name), changed" : $0.name } ?? "None")
        HintButton("presets")
    }
}

/// Where a preset gets its name, in place of the menu.
struct NamingBar: View {
    @EnvironmentObject private var studio: Studio
    let naming: Naming
    @Local private var typed = ""
    @Local private var withPrompt = true
    @Local private var withSources = true
    @Local private var wasWriting = false

    private var name: String { Preset.cleaned(typed) }

    /// Another preset has this name. When renaming, changing only its capitals is fine.
    private var isTaken: Bool { studio.presetNamed(name).map { naming == .saving || $0 != studio.preset?.name } ?? false }
    private var canFinish: Bool { !name.isEmpty && !(naming == .renaming && isTaken) }

    var body: some View {
        let sources = studio.recipe.sources.count
        Text(naming == .renaming ? "New name:" : "Save as:").typeset().inked(.label).etched().fixedSize()
        LineField(label: "Name of the preset", text: $typed, startsFocused: true, onReturn: confirm)
            .frame(minWidth: 110, maxWidth: 200).layoutPriority(1)
        if naming == .saving {
            if !studio.script.text.isEmpty { Toggle("With prompt", isOn: $withPrompt).toggleStyle(Checkbox()).fixedSize() }
            if sources > 0 { Toggle(sources == 1 ? "With source" : "With \(sources) sources", isOn: $withSources).toggleStyle(Checkbox()).fixedSize() }
        }
        Button("Cancel", action: close).buttonStyle(PushButton()).keyboardShortcut(.cancelAction).fixedSize()
        Button(naming == .renaming ? isTaken ? "Name Taken" : "Rename" : isTaken ? "Replace" : "Save", action: finish)
            .buttonStyle(PushButton(prominent: true)).disabled(!canFinish).fixedSize()
            .onAppear {
                wasWriting = NSApp.keyWindow?.firstResponder is PromptText.TextView
                studio.findPresets()
                typed = naming == .renaming ? studio.preset?.name ?? "" : studio.suggestedName
            }
    }

    /// Return never takes the place of another preset: that needs a click on Replace.
    private func confirm() {
        guard isTaken, let other = studio.presetNamed(name) else { return finish() }
        studio.status.warning = "There is already a preset called “\(other)”. " + (naming == .saving ? "Press Replace to save over it." : "Choose another name.")
    }

    private func finish() {
        guard canFinish else { return }
        if naming == .renaming { studio.renamePreset(to: name) } else { studio.savePreset(as: name, withPrompt: withPrompt, withSources: withSources) }
        close()
    }

    private func close() {
        studio.naming = nil
        if wasWriting { studio.script.focus() }
    }
}
