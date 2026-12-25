import AppKit
import SwiftUI

/// What a control does, and things to try with it. The texts are in Resources/Hints.md.
struct Hint {
    let title, flag, text: String
    let ideas: [String]
}

enum Hints {
    static let all: [String: Hint] = {
        guard let file = Bundle.main.url(forResource: "Hints", withExtension: "md"),
              let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
        return parse(text)
    }()

    static func parse(_ text: String) -> [String: Hint] {
        var hints: [String: Hint] = [:]
        for section in ("\n" + text).components(separatedBy: "\n## ").dropFirst() {
            let lines = section.components(separatedBy: "\n")
            func field(_ name: String) -> String { lines.first { $0.hasPrefix(name + ": ") }.map { String($0.dropFirst(name.count + 2)) } ?? "" }
            let body = lines.dropFirst().filter { !$0.isEmpty && !$0.hasPrefix("- ") && !$0.hasPrefix("key: ") && !$0.hasPrefix("flag: ") }
            hints[field("key")] = Hint(title: lines[0], flag: field("flag"), text: body.joined(separator: " "),
                                       ideas: lines.filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) })
        }
        return hints
    }

    /// The number of the next idea. It goes on where it was the last time, so none repeats before all were seen.
    static func next(_ key: String) -> Int {
        guard let count = all[key]?.ideas.count, count > 0 else { return 0 }
        var turns = UserDefaults.standard.dictionary(forKey: "hints") as? [String: Int] ?? [:]
        let turn = (turns[key] ?? Int.random(in: 0..<count)) % count
        turns[key] = turn + 1
        UserDefaults.standard.set(turns, forKey: "hints")
        return turn
    }
}

/// A round "?" that opens a help tag. Every time the pointer comes back, and with every click, it has another idea.
struct HintButton: NSViewRepresentable {
    let key: String
    init(_ key: String) { self.key = key }

    func makeNSView(context: Context) -> HintDot { HintDot(key: key) }
    func updateNSView(_ view: HintDot, context: Context) {}
    func sizeThatFits(_ size: ProposedViewSize, nsView: HintDot, context: Context) -> CGSize? { HintDot.size }
}

final class HintDot: NSView {
    static let size = CGSize(width: 15, height: 16)
    private let key: String
    private var opening: DispatchWorkItem?

    init(key: String) {
        self.key = key
        super.init(frame: NSRect(origin: .zero, size: HintDot.size))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Help for \(Hints.all[key]?.title ?? key)")
        setAccessibilityHelp(Hints.all[key]?.text)
    }

    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize { HintDot.size }
    override var acceptsFirstResponder: Bool { NSApp.isFullKeyboardAccessEnabled }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(ovalIn: circle).fill() }

    private var circle: NSRect { NSRect(x: 0.5, y: 1.5, width: 14, height: 14) }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(ovalIn: circle.insetBy(dx: 0.5, dy: 0.5)), tint = Tint.clear
        NSGradient(colors: [tint.top, tint.middle, tint.lower, tint.bottom].map(NSColor.init), atLocations: [0, 0.48, 0.52, 1], colorSpace: .sRGB)?.draw(in: shape, angle: -90)
        NSColor(tint.edge).setStroke()
        shape.stroke()
        let sign = NSAttributedString(string: "?", attributes: [.font: Aqua.nsFont(10, bold: true), .foregroundColor: NSColor(white: 0.2, alpha: 1)])
        sign.draw(at: NSPoint(x: circle.midX - sign.size().width / 2, y: circle.midY - sign.size().height / 2 + 0.5))
    }

    override func mouseEntered(with event: NSEvent) {
        let work = DispatchWorkItem { [weak self] in self?.show() }     // not when it only passes over
        opening = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    override func mouseExited(with event: NSEvent) {
        opening?.cancel()
        HintTag.shared.hide()
    }

    override func mouseDown(with event: NSEvent) { show() }
    override func accessibilityPerformPress() -> Bool { show(); return true }
    override func resignFirstResponder() -> Bool { HintTag.shared.hide(); return true }

    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case " ", "\r": show()
        case "\u{1b}": HintTag.shared.hide()
        default: super.keyDown(with: event)
        }
    }

    override func viewWillMove(toWindow window: NSWindow?) {
        if window == nil { opening?.cancel(); HintTag.shared.hide() }
    }

    private func show() {
        opening?.cancel()
        guard window != nil, let hint = Hints.all[key] else { return }
        let turn = Hints.next(key)
        HintTag.shared.show(hint, turn: turn, beside: self)
        setAccessibilityValue(hint.ideas.indices.contains(turn) ? "Try: \(hint.ideas[turn])" : nil)
    }
}

/// The yellow tag itself: a small window of its own, so that it is never cut off.
final class HintTag {
    static let shared = HintTag()
    private(set) var panel: NSPanel?

    func show(_ hint: Hint, turn: Int, beside view: NSView) {
        guard let parent = view.window else { return }
        hide()
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let content = NSHostingView(rootView: Face(hint: hint, turn: turn))
        panel.contentView = content
        panel.setContentSize(content.fittingSize)
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.hasShadow = true
        panel.backgroundColor = NSColor(Face.paper)
        panel.appearance = NSAppearance(named: .aqua)
        panel.animationBehavior = .none

        let dot = parent.convertToScreen(view.convert(view.bounds, to: nil)), size = panel.frame.size
        let room = parent.screen?.visibleFrame ?? dot.insetBy(dx: -600, dy: -600)
        var origin = NSPoint(x: dot.minX - 24, y: dot.minY - size.height - 6)
        if origin.y < room.minY { origin.y = dot.maxY + 6 }
        origin.x = min(max(origin.x, room.minX + 6), room.maxX - size.width - 6)
        panel.setFrameOrigin(origin)
        parent.addChildWindow(panel, ordered: .above)
        self.panel = panel
    }

    func hide() {
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel = nil
    }

    struct Face: View {
        static let paper = Color(hex: 0xFFFFCC)
        let hint: Hint
        let turn: Int

        var body: some View {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(hint.title).font(Aqua.font(11, bold: true))
                    Spacer(minLength: 12)
                    Text(hint.flag).font(.custom("Monaco", fixedSize: 9)).foregroundStyle(.black.opacity(0.6))
                }
                Text(hint.text).lineSpacing(2)
                if hint.ideas.indices.contains(turn) {
                    Rectangle().fill(.black.opacity(0.18)).frame(height: 1)
                    Text("Try this").font(Aqua.font(11, bold: true))
                    Text(hint.ideas[turn]).lineSpacing(2)
                    Text("Idea \(turn + 1) of \(hint.ideas.count). Click for the next one.").font(Aqua.font(9)).foregroundStyle(.black.opacity(0.55))
                }
            }
            .font(Aqua.font(11)).foregroundStyle(.black)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10).frame(width: 318, alignment: .leading)
            .background(Face.paper)
            .overlay(Rectangle().strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
        }
    }
}
