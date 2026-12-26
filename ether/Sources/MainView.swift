import SwiftUI

/// The whole window. From top to bottom: what to make, what to make it from and how, and what came out.
struct MainView: View {
    @EnvironmentObject private var studio: Studio
    @Environment(\.openWindow) private var openWindow
    @Local private var keys: Any?
    var tab = 0                         // the settings to begin with

    static let margin: CGFloat = 16
    private let margin = MainView.margin, bar: CGFloat = 28, header: CGFloat = 26, box: CGFloat = 112, side: CGFloat = 300, list: CGFloat = 264

    var body: some View {
        GeometryReader { space in
            let place = CGSize(width: space.size.width - margin * 3 - side, height: box), top = bar + header
            ZStack(alignment: .topLeading) {
                SurfaceView(.window).ignoresSafeArea()
                VStack(spacing: 0) {
                    TitleBar(title: "Ether").padding(.horizontal, -margin).banded(below: header)
                    HStack(alignment: .top, spacing: margin) {
                        VStack(alignment: .leading, spacing: 0) {
                            PromptHeader().frame(width: place.width, height: header, alignment: .top)
                            Color.clear.frame(width: place.width, height: place.height)     // PromptBox goes here
                        }
                        CommandView().frame(width: side, height: box + header)
                    }
                    VStack(spacing: 10) { TagBar().disabled(!studio.heedsPrompt); HarmonyBar() }.banded(above: 5, below: 5).padding(.top, 10)
                    HStack(alignment: .top, spacing: margin) {
                        SoundsView().frame(width: list)
                        SourcesView().frame(maxWidth: .infinity)
                        SettingsView(tab: tab).frame(maxWidth: .infinity)
                    }
                    .padding(.top, 14).padding(.bottom, 12)
                    DeckView().frame(height: 132)
                    HStack {
                        if studio.options.meterRate > 0 { Meters(studio: studio, rate: studio.options.meterRate).banded(isWide: false, above: 4, below: 12, after: 8) }
                        Spacer()
                        Button("Options…") { openWindow(id: "options") }.buttonStyle(PushButton())
                        Button("Models…") { openWindow(id: "models") }.buttonStyle(PushButton())
                    }
                    .padding(.top, 10).padding(.bottom, 12)
                }
                .padding(.horizontal, margin)
                PromptBox(place: place, limit: CGSize(width: space.size.width - margin * 2, height: space.size.height - top - margin))
                    .offset(x: margin, y: top)
            }
        }
        .ignoresSafeArea()
        .onAppear(perform: listenForSpace)
    }

    /// Space plays and pauses, unless something is being written. Where Tab goes to every control
    /// (a system setting), Space keeps pressing the one that has been reached.
    private func listenForSpace() {
        guard keys == nil else { return }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [studio] event in
            guard event.keyCode == 49, event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
                  let window = event.window, !["models", "options"].contains(where: { window.identifier?.rawValue.contains($0) == true }),
                  (window.firstResponder as? NSText)?.isEditable != true, !(window.firstResponder is HintDot) else { return event }
            let onList = window.firstResponder is NSTableView || window.firstResponder is WaveSurface || window.firstResponder === window
            if NSApp.isFullKeyboardAccessEnabled, !onList { return event }
            studio.player.toggle()
            return nil
        }
    }
}

extension View {
    /// For words that stand on the main window itself, without a list or a tray behind them.
    func banded(isWide: Bool = true, above: CGFloat = 0, below: CGFloat = 0, after: CGFloat = 0) -> some View {
        background {
            SurfaceView(.band(isWide: isWide))
                .padding(EdgeInsets(top: -above, leading: -MainView.margin, bottom: -below, trailing: isWide ? -MainView.margin : -after))
        }
    }
}

struct Heading: View {
    let text: String
    let hint: String?
    init(_ text: String, hint: String? = nil) { (self.text, self.hint) = (text, hint) }

    var body: some View {
        HStack(spacing: 6) {
            Text(text).typeset(12, bold: true).inked(.heading).etched()
            if let hint { HintButton(hint) }
        }
    }
}

/// The display that says what is happening, and the button that makes it happen.
struct CommandView: View {
    @EnvironmentObject private var studio: Studio
    @EnvironmentObject private var status: Status
    @Environment(\.theme) private var theme

    var body: some View {
        let lack = studio.phase == .ready && status.warning == nil ? studio.lack : nil
        VStack(spacing: 9) {
            ZStack {
                SurfaceView(.display)
                VStack(spacing: 5) {
                    Text(lack?.what ?? status.line).typeset(12, bold: true, side: .center).lineLimit(1)
                    if let progress = status.progress { gauge(progress) }
                    if let warning = status.warning, status.progress == nil {
                        Text(warning).typeset(10, side: .center).lineSpacing(1.5).lineLimit(4).multilineTextAlignment(.center).minimumScaleFactor(0.85)
                    } else {
                        Text(status.detail ?? lack?.remedy ?? summary).typeset(10, side: .center).lineLimit(2).multilineTextAlignment(.center)
                    }
                }
                .inked(.display(1))
                .padding(.horizontal, 12).padding(.vertical, 6)
            }
            .accessibilityElement(children: .combine)
            button
        }
    }

    private func gauge(_ progress: Double) -> some View {
        theme.control(.gauge(min(progress, 1)), ControlState())
            .frame(width: 230, height: 10)
            .accessibilityLabel("Progress")
            .accessibilityValue("\(Int(progress * 100))%")
    }

    @ViewBuilder private var button: some View {
        switch studio.phase {
        case .working: wide("Stop", prominent: false) { studio.cancel() }.help("Stop (⌘.)")
        case .missing: wide("Choose Folder…") { studio.chooseRoot() }
        case .stopped: wide("Start Again") { studio.start() }
        case .starting, .ready: wide("Generate") { studio.generate() }.disabled(studio.phase != .ready || studio.lack != nil).help("Generate (⌘↩)")
        }
    }

    private func wide(_ name: String, prominent: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(name).frame(maxWidth: .infinity) }.buttonStyle(PushButton(prominent: prominent, size: 15))
    }

    /// What Generate will do.
    private var summary: String {
        let recipe = studio.recipe, count = recipe.used.filter { recipe.from != .blend || $0.amount > 0 }.count
        var text = "\(ModelStore.title(recipe.model)), \(NumberField.show(recipe.seconds, 2)) s, \(recipe.steps == 1 ? "1 step" : "\(recipe.steps) steps")"
        text += recipe.from == .prompt ? ", from the prompt alone" : (recipe.from == .blend ? ", a blend of " : ", from ") + (count == 1 ? "one sound" : "\(count) sounds")
        if recipe.harmony.isOn, recipe.harmony.riddle == nil { text += ", leaning on \(recipe.harmony.name)" }
        if studio.howMany > 1 { text += ", \(studio.howMany) variations" }
        return text
    }
}

struct SoundsView: View {
    @EnvironmentObject private var studio: Studio
    @Local private var sieve = Sieve()

    var body: some View {
        let count = studio.sounds.count, shown = studio.sounds.filter { sieve.keeps($0, isFavorite: studio.isFavorite($0)) }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Heading("Sounds", hint: "sounds")
                LineField(label: "Find a sound", text: $sieve.text, placeholder: "Find in \(count == 1 ? "1 sound" : "\(count) sounds")", calls: studio.seeking)
                    .onExitCommand { sieve.text = "" }
                    .padding(.leading, 2)
                FavoritesButton(isOn: $sieve.onlyFavorites)
            }
            .frame(height: 20)
            .banded(isWide: false, above: 3, below: 6, after: 8)
            SoundList(sounds: shown, current: studio.current?.id, favorites: studio.favorites, isNarrowed: !sieve.isOpen, studio: studio)
                .overlay {
                    if shown.isEmpty {
                        Text(count == 0 ? "Your sounds appear here and are saved in \(studio.libraryName)." : sieve.nothing)
                            .typeset(side: .center).inked(.text(0.5)).multilineTextAlignment(.center).padding(24)
                    }
                }
                .padding(1).background(SurfaceView(.list)).overlay(SurfaceView(.edge))
        }
    }
}

/// Five places for sounds, and what becomes of them: nothing, they are lined up, or they are melted into one.
struct SourcesView: View {
    @EnvironmentObject private var studio: Studio
    @Environment(\.theme) private var theme
    @Local private var isTarget = false         // a file is being held over the section, beside the list

    var body: some View {
        let recipe = studio.recipe
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Tabs(names: ["Prompt Only", "Sources", "Blend"], selection: Binding(get: { Origin.allCases.firstIndex(of: recipe.from)! },
                                                                                    set: { studio.recipe.from = Origin.allCases[$0] }))
                HintButton(recipe.from == .prompt ? "alone" : recipe.from.rawValue).id(recipe.from)
                Spacer()
            }
            .frame(height: 20)
            GeometryReader { space in
                SourceList(sources: recipe.sources, from: recipe.from,
                           rowHeight: ((space.size.height - 2) / CGFloat(Studio.mostSources)).rounded(.down), studio: studio)
                    .padding(1).background(SurfaceView(.list)).overlay(SurfaceView(.edge))
                    .overlay { if isTarget { theme.control(.focus, ControlState(isFocused: true)) } }
            }
            .frame(minHeight: 162)
            VStack(spacing: 3) {
                switch recipe.from {
                case .prompt: unused
                case .sources: combining
                case .blend: blending
                }
            }
            .frame(height: 113, alignment: .top)                // the same in all three, so that nothing jumps
            .padding(10)
            .background(SurfaceView(.tray))
            .padding(.top, 2)
        }
        .background { DropArea(isTarget: $isTarget, refused: SourceList.Coordinator.kind) { studio.add($0) } }
    }

    private var unused: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Only the prompt makes the sound.").typeset().inked(.label).etched()
            Text(studio.recipe.sources.isEmpty ? "To start from sounds, drop them here or open a file. That turns Sources on."
                 : "The sounds above stay where they are, but they aren't used. To use them, choose Sources or Blend.")
                .typeset().inked(.faint).etched().lineSpacing(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(4)
    }

    @ViewBuilder private var combining: some View {
        let recipe = studio.recipe, connects = recipe.method == .connect
        Setting(name: "Combine", hint: "method", width: 74) {
            Popup(label: "Combine", selection: $studio.recipe.method, options: [(.sequence, "One after another"), (.connect, "Keep and connect")])
        }
        Setting(name: "Change", hint: "change", width: 74) {
            Dial(label: "Change", value: $studio.recipe.change, range: 0.01...1, usual: 0.7, scale: 100, unit: "%")
        }
        .disabled(recipe.sources.isEmpty || connects)
        Setting(name: "Crossfade", hint: "crossfade", width: 74) {
            Dial(label: "Crossfade", value: $studio.recipe.crossfade, range: 0...10, step: { _ in 0.05 }, usual: 0.5, decimals: 2, unit: "s")
        }
        .disabled(recipe.sources.count < 2 || connects)
        Setting(name: "Gap", hint: "gap", width: 74) {
            Dial(label: "Gap", value: $studio.recipe.gap, range: 0.1...30, step: { _ in 0.1 }, usual: 2, decimals: 1, unit: "s")
        }
        .disabled(recipe.sources.isEmpty || !connects)
    }

    @ViewBuilder private var blending: some View {
        let amounts = Set(studio.recipe.sources.map(\.amount))
        Setting(name: "Melt", hint: "melt", width: 74) {
            Dial(label: "Melt", value: $studio.recipe.melt, range: 0...1, usual: 0.9, scale: 100, unit: "%")
        }
        .disabled(amounts.isEmpty)
        HStack {
            Text("each sound").typeset(10)
            Spacer()
            Text("one new sound").typeset(10, side: .trailing)
        }
        .inked(.faint).etched()
        .padding(.leading, 82).padding(.trailing, 95)           // under the slider
        Setting(name: "Amounts", hint: "amounts", width: 74) {
            Button("Make Equal") { studio.makeAmountsEqual() }.buttonStyle(PushButton()).disabled(amounts.count < 2)
        }
        .padding(.top, 8)
    }
}
