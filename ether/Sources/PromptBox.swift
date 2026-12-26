import AppKit
import SwiftUI

/// The text of the prompt. Its lower right corner can be dragged, and then it grows over the rest of the window.
/// While the prompt has no effect it is switched off, and the line below says why.
struct PromptBox: View {
    @EnvironmentObject private var studio: Studio
    @EnvironmentObject private var script: Script
    @Environment(\.theme) private var theme
    let place: CGSize               // the size it has in the window
    let limit: CGSize               // the largest it can be drawn out to
    @Local private var wanted: CGSize?
    @Local private var grabbed: CGSize?

    private var size: CGSize {
        guard let wanted else { return place }
        return CGSize(width: min(max(wanted.width, place.width), limit.width), height: min(max(wanted.height, place.height), limit.height))
    }

    var body: some View {
        let isUsed = studio.heedsPrompt, isTooLong = isUsed && (script.tokens ?? 0) > 256
        VStack(spacing: 0) {
            PromptText(script: script, isUsed: isUsed, invitation: studio.recipe.from == .prompt ? "Describe a sound" : "Describe a sound, or leave this empty",
                       isLarge: wanted != nil) { wanted = nil }
            HStack(spacing: 0) {
                Text(note).typeset(9, stressed: isTooLong).inked(isTooLong ? .tooLong : .text(0.6)).lineLimit(1)
                Spacer(minLength: 0)
                grip
            }
            .padding(.leading, 8).frame(height: 16)
            .background { if isUsed { SurfaceView(.footer) } }
        }
        .padding(1)
        .background {
            if isUsed || size != place { SurfaceView(.box(isRaised: size != place)) } else { ControlView(.field).disabled(true).opacity(theme.faded(0.5)) }
        }
        .overlay { if isUsed { SurfaceView(.edge) } }
        .frame(width: size.width, height: size.height)
    }

    /// How much of the prompt the model reads, and what its say depends on.
    private var note: String {
        let recipe = studio.recipe, melt = "Melt \(Int((recipe.melt * 100).rounded()))%"
        if !studio.heedsPrompt {
            return recipe.from == .blend ? "Not used. At \(melt) the sounds are only pressed together." : "Not used. At Change 1% the sounds stay as they are."
        }
        guard let tokens = script.tokens else { return "" }
        if tokens > 256 { return "\(tokens) tokens. The model reads 256, so the grey part is ignored." }
        let count = "\(tokens) of 256 tokens"
        if !recipe.usesModel { return count + ". Only Redo Part uses it now." }
        switch recipe.from {
        case .prompt: return count
        case .sources: return count + (recipe.method == .connect ? ". It fills the gaps." : ". The higher Change is, the more it counts.")
        case .blend: return count + ". The higher Melt is, the more it counts."
        }
    }

    private var grip: some View {
        theme.control(.grip, ControlState())
            .frame(width: 15, height: 15)
            .overlay {
                MouseArea(cursor: corner) { phase, _, moved in
                    if phase == .down { grabbed = size }
                    guard let grabbed, moved != .zero else { return }
                    wanted = CGSize(width: grabbed.width + moved.width, height: grabbed.height + moved.height)
                    if phase == .up { wanted = size.width < place.width + 12 && size.height < place.height + 12 ? nil : size }
                } onDoubleClick: { toggle() }
                .frame(width: 22, height: 18)
            }
            .help("Drag to make the box larger. Double-click for the size of before.")
            .accessibilityElement()
            .accessibilityLabel("Resize the prompt box")
            .accessibilityHint("Makes the prompt box larger or gives it back its size")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggle() }
    }

    private var corner: NSCursor {
        if #available(macOS 15, *) { NSCursor.frameResize(position: .bottomRight, directions: .all) } else { .crosshair }
    }

    private func toggle() {
        wanted = wanted == nil ? CGSize(width: place.width, height: max(place.height * 3, limit.height * 0.6)) : nil
    }
}

/// The text view inside. It never changes what is typed: no smart quotes, no corrections.
struct PromptText: NSViewRepresentable {
    @ObservedObject var script: Script
    let isUsed: Bool
    let invitation: String          // stands there while it is empty
    let isLarge: Bool
    let shrink: () -> Void

    final class TextView: NSTextView {
        var onEscape: (() -> Void)?
        var invitation = "" { didSet { if invitation != oldValue { needsDisplay = true } } }
        var theme = Theme.aqua { didSet { if theme.id != oldValue.id { dress() } } }
        private static let selection = NSTextView().selectedTextAttributes      // as macOS has it

        /// None of this is a change of the text: there is nothing to undo, and the cursor stays where it is.
        func dress() {
            font = theme.nsFont(13)
            textColor = NSColor(theme.ink(.text(1)))
            insertionPointColor = NSColor(theme.ring ?? theme.ink(.text(1)))
            selectedTextAttributes = theme.ring.map { [.backgroundColor: NSColor($0.opacity(0.24))] } ?? TextView.selection
            typingAttributes = style
            (enclosingScrollView?.verticalScroller as? Scroller)?.theme = theme
            needsDisplay = true
        }

        var style: [NSAttributedString.Key: Any] { [.font: theme.nsFont(13), .foregroundColor: NSColor(theme.ink(.text(1)))] }

        /// Escape gives the box its size back. It never completes words, which it would do by default.
        override func cancelOperation(_ sender: Any?) { onEscape?() }
        override func complete(_ sender: Any?) { onEscape?() }

        /// Text can be dropped here, files can't: their paths would end up in the prompt.
        override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation { hasFiles(info) ? [] : super.draggingEntered(info) }
        override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation { hasFiles(info) ? [] : super.draggingUpdated(info) }
        override func performDragOperation(_ info: NSDraggingInfo) -> Bool { hasFiles(info) ? false : super.performDragOperation(info) }
        private func hasFiles(_ info: NSDraggingInfo) -> Bool { info.draggingPasteboard.types?.contains(.fileURL) == true }

        /// Ready to be written in as soon as the window opens.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.initialFirstResponder = self
            DispatchQueue.main.async { [weak self] in _ = self.map { $0.window?.makeFirstResponder($0) } }
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard string.isEmpty, isEditable else { return }
            let text = NSAttributedString(string: invitation, attributes: [.font: theme.nsFont(13), .foregroundColor: NSColor(theme.ink(.placeholder))])
            text.draw(at: NSPoint(x: textContainerInset.width + 5, y: textContainerInset.height))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let script: Script
        init(_ script: Script) { self.script = script }

        func textDidChange(_ note: Notification) {
            guard let view = note.object as? NSTextView, view.string != script.text else { return }
            script.text = view.string
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(script) }

    func makeNSView(context: Context) -> NSScrollView {
        let storage = NSTextStorage(), layout = NSLayoutManager(), container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        container.widthTracksTextView = true
        let view = TextView(frame: NSRect(x: 0, y: 0, width: 100, height: 100), textContainer: container)
        view.delegate = context.coordinator
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 4, height: 7)
        view.autoresizingMask = .width
        view.isVerticallyResizable = true
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.isContinuousSpellCheckingEnabled = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        if #available(macOS 14, *) { view.inlinePredictionType = .no }
        view.setAccessibilityLabel("Prompt")
        script.focus = { [weak view] in _ = view.map { $0.window?.makeFirstResponder($0) } }

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .legacy
        scroll.verticalScroller = Scroller()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = view
        view.dress()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? TextView else { return }
        view.onEscape = isLarge ? shrink : nil
        view.theme = context.environment.theme
        view.invitation = invitation
        if view.string != script.text {
            view.isEditable = true              // or it would refuse this as well
            replace(view, with: script.text)
        }
        if view.isEditable != isUsed {
            view.isEditable = isUsed
            view.needsDisplay = true
        }
        let all = NSRange(location: 0, length: (view.string as NSString).length)
        view.layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
        if let cut = isUsed ? script.cut : 0, cut < all.length {
            view.layoutManager?.addTemporaryAttribute(.foregroundColor, value: NSColor(view.theme.ink(.ignored)), forCharacterRange: NSRange(location: cut, length: all.length - cut))
        }
    }

    /// Changes only what differs, as if it had been typed, so that it can be undone.
    private func replace(_ view: TextView, with text: String) {
        let old = view.string as NSString, new = text as NSString
        var head = 0, tail = 0
        while head < min(old.length, new.length), old.character(at: head) == new.character(at: head) { head += 1 }
        while tail < min(old.length, new.length) - head, old.character(at: old.length - 1 - tail) == new.character(at: new.length - 1 - tail) { tail += 1 }
        let range = NSRange(location: head, length: old.length - head - tail), piece = new.substring(with: NSRange(location: head, length: new.length - head - tail))
        view.breakUndoCoalescing()
        if view.shouldChangeText(in: range, replacementString: piece) {
            view.textStorage?.replaceCharacters(in: range, with: NSAttributedString(string: piece, attributes: view.style))
            view.didChangeText()
        }
    }
}

/// The descriptors the model knows, as controls. They write into the prompt, where they can be seen and edited.
struct TagBar: View {
    @EnvironmentObject private var script: Script

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            column("Track type", "type") {
                Popup(label: "Track type", selection: tag(.type), options: [("", "Not set"), ("Music", "Music"), ("Instrument", "Instrument"), ("SFX", "Sound effect")])
            }
            .frame(width: 112)
            column("Voices", "vocals") {
                Toggle("Instrumental", isOn: Binding(get: { tag(.vocals).wrappedValue.lowercased() == "instrumental" },
                                                     set: { tag(.vocals).wrappedValue = $0 ? "Instrumental" : "" }))
                    .toggleStyle(Checkbox()).frame(height: 20)
            }
            .frame(width: 96)
            column("Format", "format") {
                Popup(label: "Format", selection: tag(.format),
                      options: [("", "Not set")] + ["Solo", "Duo", "Trio", "Band", "Choir", "Orchestra"].map { ($0, $0) })
            }
            .frame(width: 98)
            column("Genre", "genre") { LineField(label: "Genre", text: tag(.genre)) }
            column("Instruments", "instruments") { LineField(label: "Instruments", text: tag(.instruments)) }
            column("Moods", "moods") { LineField(label: "Moods", text: tag(.moods)) }
            column("BPM", "tempo") { LineField(label: "Beats per minute", text: tempo, alignment: .trailing) }.frame(width: 52)
        }
    }

    private func tag(_ tag: Tag) -> Binding<String> {
        Binding(get: { Tags.value(tag, in: script.text) }, set: { script.text = Tags.setting(tag, to: $0, in: script.text) })
    }

    /// Only a number makes a tempo.
    private var tempo: Binding<String> {
        Binding(get: { tag(.tempo).wrappedValue }, set: { text in
            let number = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
            if number.isEmpty || (Double(number) ?? 0) >= 1 && number.count <= 5 && !number.hasSuffix(".") { tag(.tempo).wrappedValue = number }
        })
    }

    private func column(_ name: String, _ hint: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(name).typeset(10).inked(.label).etched().fixedSize()
                HintButton(hint)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
