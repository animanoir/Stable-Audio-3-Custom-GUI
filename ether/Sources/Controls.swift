import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// SwiftUI's `@State`. Since the macOS 27 SDK that name is a macro which only full Xcode can
/// expand, and this app builds with the command line tools alone.
typealias Local = SwiftUI.State

struct PushButton: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, prominent: prominent, size: size) }

    private struct Face: View {
        @Environment(\.isEnabled) private var enabled
        let configuration: Configuration
        let prominent: Bool
        let size: CGFloat

        var body: some View {
            Hovering { isHovered in
                configuration.label
                    .typeset(size, side: .center).lineLimit(1)
                    .inked(.button(isMain: prominent, isEnabled: enabled))
                    .padding(.horizontal, size + 2)
                    .frame(height: size * 1.2 + 7)
                    .background { ControlView(.button(isMain: prominent), isPressed: configuration.isPressed, isHovered: isHovered) }
                    .contentShape(Capsule())
            }
        }
    }
}

struct Checkbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        @Environment(\.isEnabled) private var enabled
        @Environment(\.theme) private var theme
        let configuration: Configuration

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                Hovering { isHovered in
                    HStack(spacing: 6) {
                        ControlView(.checkbox, isOn: configuration.isOn, isHovered: isHovered).frame(width: 13, height: 13)
                        configuration.label.typeset().inked(.label)
                    }
                    .opacity(enabled ? 1 : theme.faded(0.4))
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
        }
    }
}

/// A pop-up button. The options are pairs of a value and its name.
struct Popup<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.0) { value, name in
                Toggle(name, isOn: Binding(get: { value == selection }, set: { _ in selection = value }))
            }
        } label: {
            PopupFace(text: options.first { $0.0 == selection }?.1 ?? "\(selection)")
        }
        .popupMenu()
        .accessibilityLabel(label)
        .accessibilityValue(options.first { $0.0 == selection }?.1 ?? "")
    }
}

extension View {
    /// For menus that show a PopupFace.
    func popupMenu() -> some View { menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden) }
}

/// What a pop-up button looks like.
struct PopupFace: View {
    let text: String
    @Environment(\.isEnabled) private var enabled
    @Environment(\.theme) private var theme

    var body: some View {
        Hovering { isHovered in
            Text(text)
                .typeset().lineLimit(1).truncationMode(.middle).inked(.value)
                .padding(.leading, 9).padding(.trailing, 24)
                .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
                .background { ControlView(.popup, isHovered: isHovered) }
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : theme.faded(0.5))
        }
    }
}

/// Follows the mouse from the moment it is pressed until it is let go. It is an AppKit view so that
/// dragging inside it can never move the window instead.
struct MouseArea: NSViewRepresentable {
    enum Phase { case down, moved, up }
    var cursor: NSCursor?
    /// Where the mouse is, and how far it has come since it was pressed.
    let onMouse: (Phase, CGPoint, CGSize) -> Void
    var onDoubleClick: () -> Void = {}

    final class Area: NSView {
        var owner: MouseArea?
        private var start: CGPoint?

        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { if let cursor = owner?.cursor { addCursorRect(bounds, cursor: cursor) } }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                start = nil
                owner?.onDoubleClick()
            } else {
                start = event.locationInWindow
                tell(.down, event)
            }
        }

        override func mouseDragged(with event: NSEvent) { tell(.moved, event) }

        override func mouseUp(with event: NSEvent) {
            tell(.up, event)
            start = nil
        }

        private func tell(_ phase: Phase, _ event: NSEvent) {
            guard let start else { return }
            let now = event.locationInWindow
            owner?.onMouse(phase, convert(now, from: nil), CGSize(width: now.x - start.x, height: start.y - now.y))
        }
    }

    func makeNSView(context: Context) -> Area {
        let area = Area()
        area.setAccessibilityElement(false)
        return area
    }

    func updateNSView(_ area: Area, context: Context) { area.owner = self }
}

/// The sounds in a drag, from wherever it comes. Some programs have no file to give: they promise one, and
/// write it once it is let go. Those go to the folder Dropped, beside the sounds.
enum Dragged {
    static let kinds = [.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    static func hasFiles(_ info: NSDraggingInfo) -> Bool { !files(info).isEmpty || !promises(info).isEmpty }

    /// Hands over the files, now or as soon as they are written.
    static func take(_ info: NSDraggingInfo, _ use: @escaping ([URL]) -> Void) -> Bool {
        let files = files(info), promises = promises(info), folder = Engine.library.appendingPathComponent("Dropped")
        if !files.isEmpty { use(files); return true }
        guard !promises.isEmpty, (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return false }
        for promise in promises {
            promise.receivePromisedFiles(atDestination: folder, operationQueue: queue) { url, _ in DispatchQueue.main.async { use([url]) } }
        }
        return true
    }

    private static let queue = OperationQueue()

    private static func files(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    private static func promises(_ info: NSDraggingInfo) -> [NSFilePromiseReceiver] {
        (info.draggingPasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []).filter { promise in
            promise.fileTypes.compactMap { UTType($0) ?? UTType(filenameExtension: $0) }.contains { type in UTType.sounds.contains { type.conforms(to: $0) } }
        }
    }
}

/// Takes files that are dropped on what it lies over or behind, and leaves clicks to that.
struct DropArea: NSViewRepresentable {
    @Binding var isTarget: Bool             // a file is being held over it
    var refused: NSPasteboard.PasteboardType?       // what comes from its own list
    let onDrop: ([URL]) -> Void

    final class Area: NSView {
        var owner: DropArea?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
            if let own = owner?.refused, info.draggingPasteboard.types?.contains(own) == true { return [] }
            guard Dragged.hasFiles(info) else { return [] }
            owner?.isTarget = true
            return .copy
        }

        override func draggingExited(_ info: NSDraggingInfo?) { owner?.isTarget = false }

        override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
            owner?.isTarget = false
            return owner.map { Dragged.take(info, $0.onDrop) } ?? false
        }
    }

    func makeNSView(context: Context) -> Area {
        let area = Area()
        area.registerForDraggedTypes(Dragged.kinds)
        area.setAccessibilityElement(false)
        return area
    }

    func updateNSView(_ area: Area, context: Context) { area.owner = self }
}

/// A slider. A tick marks the usual value, and a double-click goes back to it.
struct Fader: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: (Double) -> Double = { _ in 0.01 }    // the smallest change, which may depend on the value
    var log = false                                 // equal distances multiply instead of adding
    let usual: Double
    var isInSelection = false                       // lies on a selected row
    @Environment(\.isEnabled) private var enabled
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool
    @Local private var held = false
    @Local private var hovered = false
    @Local private var grip: CGFloat = 0            // from the middle of the knob to where it was taken

    private let knob: CGFloat = 15

    private func place(_ value: Double) -> Double {
        let v = min(max(value, range.lowerBound), range.upperBound)
        return log ? Foundation.log(v / range.lowerBound) / Foundation.log(range.upperBound / range.lowerBound)
                   : (v - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    private func set(_ raw: Double) {
        let size = step(raw)
        value = min(max((raw / size).rounded() * size, range.lowerBound), range.upperBound)
    }

    private func set(place: Double) {
        let p = min(max(place, 0), 1)
        set(log ? range.lowerBound * pow(range.upperBound / range.lowerBound, p) : range.lowerBound + p * (range.upperBound - range.lowerBound))
    }

    var body: some View {
        GeometryReader { space in
            let travel = space.size.width - knob, state = ControlState(isEnabled: enabled, isPressed: held, isFocused: focused, isHovered: hovered, isInSelection: isInSelection)
            ZStack(alignment: .leading) {
                theme.control(.rail, state).frame(height: 6)
                theme.control(.usual, state).frame(width: 1, height: 4)
                    .offset(x: knob / 2 + travel * place(usual) - 0.5, y: 10)
                theme.control(.knob, state).frame(width: knob, height: knob)
                    .offset(x: travel * place(value))
            }
            .frame(maxHeight: .infinity)
            .overlay {
                if enabled {
                    MouseArea { phase, at, _ in
                        if phase == .down {
                            let off = at.x - knob / 2 - travel * place(value)
                            grip = abs(off) <= knob / 2 ? off : 0
                            focused = true
                            if grip != 0 || off == 0 { held = true; return }    // taken by the knob: it stays where it is
                        }
                        held = phase != .up
                        if phase != .up { set(place: (at.x - grip - knob / 2) / travel) }
                    } onDoubleClick: { value = usual }
                }
            }
        }
        .frame(height: 22)
        .onHover { hovered = $0 }
        .opacity(enabled ? 1 : theme.faded(0.45))
        .focusable().focused($focused).focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .right, .up: nudge(1)
            case .left, .down: nudge(-1)
            @unknown default: break
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value.formatted(.number.precision(.fractionLength(0...2))))
        .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
    }

    private func nudge(_ direction: Double) {
        set(value + direction * step(value))
    }
}

/// A line of text that can be edited. The binding follows every key, unless `live` says that what has been
/// typed so far doesn't count yet: then it waits for Return, or for the field to be left. When the text
/// is changed elsewhere, that replaces what was being typed.
struct LineField: View {
    let label: String
    @Binding var text: String
    var alignment = TextAlignment.leading
    var live: (String) -> Bool = { _ in true }
    var placeholder = ""
    var startsFocused = false
    var calls = 0                       // whenever this goes up, the field gets the keyboard
    var onReturn: () -> Void = {}
    @Environment(\.isEnabled) private var enabled
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool
    @Local private var hovered = false
    @Local private var draft = ""
    @Local private var known = ""       // the text as this field last read or left it

    var body: some View {
        TextField(label, text: $draft, prompt: Text(placeholder).foregroundStyle(theme.ink(.placeholder)))
            .textFieldStyle(.plain).font(theme.font(11)).inked(.value).tint(theme.ring).multilineTextAlignment(alignment)
            .labelsHidden()
            .padding(.horizontal, 5).frame(height: 20)
            .background { ControlView(.field, isHovered: hovered) }
            .overlay { if focused { theme.control(.focus, ControlState(isFocused: true)) } }
            .onHover { hovered = $0 }
            .opacity(enabled ? 1 : theme.faded(0.5))
            .focused($focused)
            .onAppear {
                take()
                if startsFocused { DispatchQueue.main.async { focused = true } }
            }
            .onChange(of: calls) { focused = true }
            .onChange(of: text) { if text != known { take() } }
            .onChange(of: draft) {
                guard focused, draft != text, live(draft) else { return }
                text = draft
                known = text                    // as it was understood
            }
            .onChange(of: focused) { if !focused { finish() } }
            .onSubmit {
                finish()
                onReturn()
            }
            .accessibilityLabel(label)
    }

    private func finish() {
        if text == known, draft != text { text = draft }
        take()
    }

    private func take() { (draft, known) = (text, text) }
}

/// A number that can be edited. Understands "1:30" and "0,5".
struct NumberField: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var decimals = 0
    var scale = 1.0                     // what is shown is the value times this
    var width: CGFloat = 48
    var live: (Double) -> Bool = { _ in true }          // whether a number counts while it is being typed

    var body: some View {
        LineField(label: label, text: Binding(get: { NumberField.show(value * scale, decimals) }, set: { if let number = read($0) { value = number } }),
                  alignment: .trailing, live: { read($0).map(live) ?? false })
            .frame(width: width)
    }

    static func show(_ value: Double, _ decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals == 0 ? 0...0 : 0...decimals)).grouping(.never).locale(Locale(identifier: "en_US")))
    }

    private func read(_ text: String) -> Double? {
        let parts = text.replacingOccurrences(of: ",", with: ".").split(separator: ":").map { Double($0.trimmingCharacters(in: CharacterSet(charactersIn: "0123456789.-").inverted)) }
        guard !parts.isEmpty, !parts.contains(nil) else { return nil }
        return min(max(parts.reduce(0) { $0 * 60 + $1! } / scale, range.lowerBound), range.upperBound)
    }
}

/// Tabs as a row of joined buttons.
struct Tabs: View {
    let names: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: -1) {
            ForEach(names.indices, id: \.self) { i in
                let shape = UnevenRoundedRectangle(topLeadingRadius: i == 0 ? 5 : 0, bottomLeadingRadius: i == 0 ? 5 : 0,
                                                   bottomTrailingRadius: i == names.count - 1 ? 5 : 0, topTrailingRadius: i == names.count - 1 ? 5 : 0)
                Button { selection = i } label: {
                    Hovering { isHovered in
                        Text(names[i]).typeset(stressed: i == selection, side: .center).inked(.tab(isSelected: i == selection))
                            .padding(.horizontal, 14).frame(height: 20)
                            .background(ControlView(.tab(i, of: names.count), isOn: i == selection, isHovered: isHovered))
                            .contentShape(shape)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == selection ? .isSelected : [])
            }
        }
    }
}

/// The scroller of the lists and of the prompt.
final class Scroller: NSScroller {
    var theme = Theme.aqua { didSet { if theme.id != oldValue.id { needsDisplay = true } } }

    override class var isCompatibleWithOverlayScrollers: Bool { false }
    override func drawKnobSlot(in slot: NSRect, highlight flag: Bool) { theme.paint(.slot, bounds, ControlState()) }
    override func drawKnob() { theme.paint(.thumb, rect(for: .knob), ControlState()) }

    override func draw(_ dirtyRect: NSRect) {
        drawKnobSlot(in: bounds, highlight: false)
        if knobProportion < 1 { drawKnob() }
    }
}

/// The three buttons of the window, as they used to be.
struct TrafficLights: View {
    @Local private var hovering = false
    @Local private var window: NSWindow?

    var body: some View {
        HStack(spacing: 7) {
            light(.close, "Close") { window?.performClose(nil) }
            light(.minimize, "Minimize") { window?.miniaturize(nil) }
            light(.zoom, "Zoom") { window?.zoom(nil) }
        }
        .onHover { hovering = $0 }
        .background(WindowFinder { found in
            window = found
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { found.standardWindowButton(kind)?.isHidden = true }
        })
    }

    private func light(_ light: Control.Light, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { ControlView(.light(light), isHovered: hovering).frame(width: 13, height: 13) }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

/// Hands over the window a view is in, as soon as it is in one.
struct WindowFinder: NSViewRepresentable {
    let found: (NSWindow) -> Void

    final class Probe: NSView {
        var found: (NSWindow) -> Void = { _ in }
        override func viewDidMoveToWindow() {
            guard let window else { return }
            DispatchQueue.main.async { self.found(window) }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.found = found
        return probe
    }

    func updateNSView(_ view: Probe, context: Context) {}
}

/// Points to the right, for the button that plays.
struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { $0.addLines([CGPoint(x: 0, y: 0), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: 0, y: r.maxY)]); $0.closeSubpath() }
    }
}
