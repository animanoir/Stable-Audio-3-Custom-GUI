import AppKit
import SwiftUI

/// SwiftUI's `@State`. Since the macOS 27 SDK that name is a macro which only full Xcode can
/// expand, and this app builds with the command line tools alone.
typealias Local = SwiftUI.State

/// The look of a Mac around 2005: brushed metal, gel controls, Lucida Grande. Nothing moves by itself.
enum Aqua {
    static let blue = Color(hex: 0x3875D7)          // selected rows
    static let stripe = Color(hex: 0xEDF3FE)        // every other row
    static let faint = Color.black.opacity(0.55)    // secondary text on metal
    static let screen = Color(hex: 0xE4EBCB)        // displays
    static let segment = Color(hex: 0x2B331C)       // what displays show

    static func font(_ size: CGFloat = 11, bold: Bool = false) -> Font {
        .custom(bold ? "LucidaGrande-Bold" : "LucidaGrande", fixedSize: size)
    }

    static func nsFont(_ size: CGFloat = 11, bold: Bool = false) -> NSFont {
        NSFont(name: bold ? "LucidaGrande-Bold" : "LucidaGrande", size: size) ?? .systemFont(ofSize: size)
    }

    /// Brushed metal as a tile of 512 points that repeats without a seam.
    static let metal: CGImage = {
        let side = 1024, reach = 90
        var random = SystemRandomNumberGenerator(), pixels = [UInt8](repeating: 0, count: side * side)
        for y in 0..<side {
            var row = (0..<side).map { _ in Float.random(in: -1...1, using: &random) }
            for _ in 0..<2 {                        // smear along the brush, around the edge
                var sum = (-reach...reach).reduce(Float(0)) { $0 + row[($1 + side) % side] }
                row = (0..<side).map { x in
                    defer { sum += row[(x + reach + 1) % side] - row[(x - reach + side) % side] }
                    return sum
                }
                let level = max(row.map(abs).max() ?? 1, 0.001)
                for x in 0..<side { row[x] /= level }
            }
            let tone = Float.random(in: -1.6...1.6, using: &random)
            for x in 0..<side { pixels[y * side + x] = UInt8(min(max(200 + tone + row[x] * 5.5, 0), 255)) }
        }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, bitmapInfo: [],
                       provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }()
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension View {
    /// Text cut into metal: a light edge below every letter.
    func etched() -> some View { shadow(color: .white.opacity(0.65), radius: 0, y: 1) }
}

struct Metal: View {
    var body: some View {
        Image(decorative: Aqua.metal, scale: 2).resizable(resizingMode: .tile)
            .overlay(LinearGradient(stops: [.init(color: .white.opacity(0.42), location: 0), .init(color: .white.opacity(0.05), location: 0.35),
                                            .init(color: .black.opacity(0.10), location: 1)], startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea()
    }
}

/// A shallow tray in the metal that holds a group of controls.
struct Tray: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.black.opacity(0.055))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.black.opacity(0.24), lineWidth: 1))
            .background(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.65), lineWidth: 1).offset(y: 1))
    }
}

/// The edge of anything set into the metal: dark above, light below.
struct Inset: View {
    var radius: CGFloat = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        shape.strokeBorder(LinearGradient(colors: [.black.opacity(0.62), .black.opacity(0.30)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.20), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 4).padding(1).clipShape(shape)
            }
            .background(shape.stroke(.white.opacity(0.7), lineWidth: 1).offset(y: 1).mask(Rectangle().padding(.top, 3).padding(-2)))
            .allowsHitTesting(false)
    }
}

/// A pale green display, lit from above, with the reflection of the room on its upper half.
struct Screen: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0xF3F6E6), location: 0), .init(color: Color(hex: 0xE6ECD0), location: 0.49),
                                          .init(color: Color(hex: 0xDBE3BF), location: 0.51), .init(color: Color(hex: 0xEAF0D5), location: 1)],
                                  startPoint: .top, endPoint: .bottom))
            .overlay(Inset(radius: 7))
    }
}

// MARK: Gel

struct Tint {
    let top, middle, lower, bottom, edge: Color

    static let clear = Tint(top: Color(hex: 0xFEFEFE), middle: Color(hex: 0xEFEFEF), lower: Color(hex: 0xE0E0E0), bottom: Color(hex: 0xFCFCFC), edge: Color(hex: 0x6F6F6F))
    static let blue = Tint(top: Color(hex: 0xD3E6FA), middle: Color(hex: 0x8CBDF0), lower: Color(hex: 0x5CA0EA), bottom: Color(hex: 0xB8E8FF), edge: Color(hex: 0x1F3F86))
    static let red = Tint(top: Color(hex: 0xF9B7AE), middle: Color(hex: 0xEA5A4F), lower: Color(hex: 0xD8291F), bottom: Color(hex: 0xFF9C8A), edge: Color(hex: 0x7A1410))
    static let yellow = Tint(top: Color(hex: 0xFFEBB0), middle: Color(hex: 0xF7BE4A), lower: Color(hex: 0xEE9F16), bottom: Color(hex: 0xFFE58A), edge: Color(hex: 0x8A5408))
    static let green = Tint(top: Color(hex: 0xD2F2C0), middle: Color(hex: 0x86CB62), lower: Color(hex: 0x53AC32), bottom: Color(hex: 0xC0F29A), edge: Color(hex: 0x2C6414))
}

/// A shape made of coloured gel: glossy above, lit from inside below.
struct Gel<S: InsettableShape>: View {
    let shape: S
    var tint = Tint.clear
    var pressed = false

    var body: some View {
        shape.fill(LinearGradient(stops: [.init(color: tint.top, location: 0), .init(color: tint.middle, location: 0.48),
                                          .init(color: tint.lower, location: 0.52), .init(color: tint.bottom, location: 1)],
                                  startPoint: .top, endPoint: .bottom))
            .overlay { if pressed { shape.fill(.black.opacity(0.22)) } }
            .overlay(shape.strokeBorder(LinearGradient(colors: [tint.edge, tint.edge.opacity(0.65)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 0.8, y: 0.8)
    }
}

struct AquaButton: ButtonStyle {
    var prominent = false
    var size: CGFloat = 11

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, prominent: prominent, size: size) }

    private struct Face: View {
        @Environment(\.isEnabled) private var enabled
        let configuration: Configuration
        let prominent: Bool
        let size: CGFloat

        var body: some View {
            configuration.label
                .font(Aqua.font(size)).lineLimit(1)
                .foregroundStyle(.black.opacity(enabled ? 1 : 0.38))
                .padding(.horizontal, size + 2)
                .frame(height: size * 1.2 + 7)
                .background { Gel(shape: Capsule(), tint: prominent && enabled ? .blue : .clear, pressed: configuration.isPressed).opacity(enabled ? 1 : 0.6) }
                .contentShape(Capsule())
        }
    }
}

struct AquaCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        @Environment(\.isEnabled) private var enabled
        let configuration: Configuration

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                HStack(spacing: 6) {
                    Gel(shape: RoundedRectangle(cornerRadius: 2.5), tint: configuration.isOn ? .blue : .clear)
                        .frame(width: 13, height: 13)
                        .overlay {
                            if configuration.isOn {
                                Tick().stroke(.black, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                                    .frame(width: 10, height: 11).offset(x: 1.5, y: -2)
                            }
                        }
                    configuration.label.font(Aqua.font()).foregroundStyle(.black)
                }
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
        }
    }

    private struct Tick: Shape {
        func path(in r: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: 0, y: r.height * 0.55)); $0.addLine(to: CGPoint(x: r.width * 0.35, y: r.height)); $0.addLine(to: CGPoint(x: r.width, y: 0)) }
        }
    }
}

/// A pop-up button. The options are pairs of a value and its name.
struct AquaPopup<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.0) { value, name in
                Toggle(name, isOn: Binding(get: { value == selection }, set: { _ in selection = value }))
            }
        } label: {
            AquaPopupFace(text: options.first { $0.0 == selection }?.1 ?? "\(selection)")
        }
        .aquaMenu()
        .accessibilityLabel(label)
        .accessibilityValue(options.first { $0.0 == selection }?.1 ?? "")
    }
}

extension View {
    /// For menus that show an AquaPopupFace.
    func aquaMenu() -> some View { menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden) }
}

/// What a pop-up button looks like.
struct AquaPopupFace: View {
    let text: String
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Text(text)
            .font(Aqua.font()).lineLimit(1).truncationMode(.middle).foregroundStyle(.black)
            .padding(.leading, 9).padding(.trailing, 24)
            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            .background {
                Gel(shape: RoundedRectangle(cornerRadius: 5))
                    .overlay(alignment: .trailing) {
                        Gel(shape: UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5), tint: enabled ? .blue : .clear)
                            .frame(width: 19)
                            .overlay { Arrows().fill(.black.opacity(0.85)).frame(width: 6, height: 11) }
                    }
            }
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.5)
    }

    private struct Arrows: Shape {
        func path(in r: CGRect) -> Path {
            Path { path in
                path.addLines([CGPoint(x: r.midX, y: 0), CGPoint(x: r.maxX, y: r.height * 0.38), CGPoint(x: 0, y: r.height * 0.38)])
                path.closeSubpath()
                path.addLines([CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.maxX, y: r.height * 0.62), CGPoint(x: 0, y: r.height * 0.62)])
                path.closeSubpath()
            }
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

/// A slider with a gel knob. A tick marks the usual value, and a double-click goes back to it.
struct AquaSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: (Double) -> Double = { _ in 0.01 }    // the smallest change, which may depend on the value
    var log = false                                 // equal distances multiply instead of adding
    let usual: Double
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool
    @Local private var held = false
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
            let travel = space.size.width - knob
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: [Color(hex: 0x8E8E8E), Color(hex: 0xDADADA), Color(hex: 0xF4F4F4)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(.black.opacity(0.45), lineWidth: 1))
                    .frame(height: 6)
                Rectangle().fill(.black.opacity(0.55)).frame(width: 1, height: 4)
                    .offset(x: knob / 2 + travel * place(usual) - 0.5, y: 10)
                Gel(shape: Circle(), tint: enabled ? .blue : .clear, pressed: held)
                    .frame(width: knob, height: knob)
                    .overlay { if focused { Circle().stroke(Color(hex: 0x6FA8E8).opacity(0.9), lineWidth: 2.5).padding(-1.5) } }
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
        .opacity(enabled ? 1 : 0.45)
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

/// The white box behind text that can be edited.
struct FieldBox: View {
    var body: some View {
        Rectangle().fill(.white)
            .overlay(Rectangle().strokeBorder(LinearGradient(colors: [Color(hex: 0x7E7E7E), Color(hex: 0xC4C4C4)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.10)).frame(height: 1).padding(.horizontal, 1).offset(y: 1) }
    }
}

/// A line of text in a white box. The binding follows every key, unless `live` says that what has been
/// typed so far doesn't count yet: then it waits for Return, or for the field to be left. When the text
/// is changed elsewhere, that replaces what was being typed.
struct AquaField: View {
    let label: String
    @Binding var text: String
    var alignment = TextAlignment.leading
    var prompt = ""
    var live: (String) -> Bool = { _ in true }
    var startsFocused = false
    var onReturn: () -> Void = {}
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool
    @Local private var draft = ""
    @Local private var known = ""       // the text as this field last read or left it

    var body: some View {
        TextField(label, text: $draft, prompt: Text(prompt).font(Aqua.font()).foregroundColor(.black.opacity(0.35)))
            .textFieldStyle(.plain).font(Aqua.font()).foregroundStyle(.black).multilineTextAlignment(alignment)
            .labelsHidden()
            .padding(.horizontal, 5).frame(height: 20)
            .background(FieldBox())
            .overlay { if focused { Rectangle().stroke(Color(hex: 0x6FA8E8).opacity(0.85), lineWidth: 2.5).padding(-1.5) } }
            .opacity(enabled ? 1 : 0.5)
            .focused($focused)
            .onAppear {
                take()
                if startsFocused { DispatchQueue.main.async { focused = true } }
            }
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

/// A number in a white box. Understands "1:30" and "0,5".
struct NumberField: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var decimals = 0
    var scale = 1.0                     // what is shown is the value times this
    var width: CGFloat = 48
    var live: (Double) -> Bool = { _ in true }          // whether a number counts while it is being typed

    var body: some View {
        AquaField(label: label, text: Binding(get: { NumberField.show(value * scale, decimals) }, set: { if let number = read($0) { value = number } }),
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

/// Tabs as a row of joined gel buttons.
struct AquaTabs: View {
    let names: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: -1) {
            ForEach(names.indices, id: \.self) { i in
                let shape = UnevenRoundedRectangle(topLeadingRadius: i == 0 ? 5 : 0, bottomLeadingRadius: i == 0 ? 5 : 0,
                                                   bottomTrailingRadius: i == names.count - 1 ? 5 : 0, topTrailingRadius: i == names.count - 1 ? 5 : 0)
                Button { selection = i } label: {
                    Text(names[i]).font(Aqua.font()).foregroundStyle(.black).padding(.horizontal, 14).frame(height: 20)
                        .background(Gel(shape: shape, tint: i == selection ? .blue : .clear))
                        .contentShape(shape)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == selection ? .isSelected : [])
            }
        }
    }
}

/// A scroller with a blue gel thumb.
final class AquaScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { false }

    override func drawKnobSlot(in slot: NSRect, highlight flag: Bool) {
        NSGradient(colors: [NSColor(white: 0.78, alpha: 1), NSColor(white: 0.93, alpha: 1), .white])?.draw(in: bounds, angle: 0)
        NSColor(white: 0.62, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
    }

    override func drawKnob() {
        let knob = rect(for: .knob).insetBy(dx: 2, dy: 1.5).offsetBy(dx: 0.5, dy: 0), shape = NSBezierPath(roundedRect: knob, xRadius: knob.width / 2, yRadius: knob.width / 2)
        let colors = [Tint.blue.top, Tint.blue.middle, Tint.blue.lower, Tint.blue.bottom].map(NSColor.init)
        NSGradient(colors: colors, atLocations: [0, 0.42, 0.55, 1], colorSpace: .sRGB)?.draw(in: shape, angle: 0)
        NSColor(Tint.blue.edge).withAlphaComponent(0.75).setStroke()
        shape.lineWidth = 1
        shape.stroke()
    }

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
            light(.red, "Close", "×") { window?.performClose(nil) }
            light(.yellow, "Minimize", "−") { window?.miniaturize(nil) }
            light(.green, "Zoom", "+") { window?.zoom(nil) }
        }
        .onHover { hovering = $0 }
        .background(WindowFinder { found in
            window = found
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { found.standardWindowButton(kind)?.isHidden = true }
        })
    }

    private func light(_ tint: Tint, _ name: String, _ sign: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Gel(shape: Circle(), tint: tint).frame(width: 13, height: 13)
                .overlay { if hovering { Text(sign).font(Aqua.font(11, bold: true)).foregroundStyle(tint.edge).offset(y: -1) } }
        }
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
