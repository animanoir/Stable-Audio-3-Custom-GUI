import AppKit
import SwiftUI

extension Theme {
    /// Clinical and cold, after the electronic graphics of around 2000: flat shapes, thin lines and a single colour.
    /// That colour is only for what is selected, has the keyboard or is running.
    static let metalheart = Theme(
        id: "metalheart", name: "Metalheart",
        regular: "HelveticaNeue", bold: "HelveticaNeue-Medium", code: "Monaco", stresses: true,
        ink: Metalheart.ink, etch: .clear,
        field: Metalheart.field, stripe: Metalheart.shade, paper: Metalheart.field, hairline: Metalheart.line,
        part: Metalheart.accent.opacity(0.16), partEdge: Metalheart.accent.opacity(0.55), playhead: Metalheart.accent,
        bars: Metalheart.soft, ring: Metalheart.accent, fade: 0.25,
        surface: { AnyView(Metalheart.surface($0)) }, control: { AnyView(Metalheart.control($0, $1)) }, paint: Metalheart.paint)
}

private enum Metalheart {
    static let base = Color(hex: 0xE6EAEA), field = Color(hex: 0xF7F9F9), shade = Color(hex: 0xEDF1F1), line = Color(hex: 0xB4BCBE)
    static let strong = Color(hex: 0x1F2629), soft = Color(hex: 0x4D585C), light = Color(hex: 0xF3F5F5), accent = Color(hex: 0xC2410C)
    static let pane = 0.82          // how solid it is. With less, `soft` couldn't be read over something black

    /// Two tones for all that has to be read, both with a contrast of more than 4.5. Whatever needs less of it is
    /// said in another way as well.
    static func ink(_ ink: Ink) -> Color {
        switch ink {
        case .heading, .alert, .tooLong: strong
        case .label, .value, .faint: soft
        case .placeholder, .ignored: soft.opacity(0.88)
        case .text(let strength), .tag(let strength): strength > 0.8 ? strong : strength > 0.4 ? soft : soft.opacity(0.6)
        case .selected: .white
        case .display(let strength): strong.opacity(strength)
        case .button(let isMain, let isEnabled): !isEnabled ? soft.opacity(0.6) : isMain ? light : strong
        case .tab(let isSelected): isSelected ? strong : soft
        }
    }

    @ViewBuilder static func surface(_ surface: Surface) -> some View {
        switch surface {
        case .window: base
        case .band(let isWide): Pane().clipShape(UnevenRoundedRectangle(topTrailingRadius: isWide ? 0 : 10, style: .circular))
        case .tray: Pane().overlay(Rectangle().strokeBorder(line, lineWidth: 1))
        case .display, .tag: field.overlay(Rectangle().strokeBorder(line, lineWidth: 1))
        case .list: field
        case .box(let isRaised): Rectangle().fill(field).shadow(color: strong.opacity(isRaised ? 0.35 : 0), radius: 14, y: 7)
        case .edge: Rectangle().strokeBorder(line, lineWidth: 1).allowsHitTesting(false)
        case .footer: shade.overlay(alignment: .top) { Rectangle().fill(line).frame(height: 1) }
        }
    }

    @ViewBuilder static func control(_ control: Control, _ state: ControlState) -> some View {
        let mark = state.isInSelection ? Color.white : soft
        switch control {
        case .button(let isMain):
            Flat(shape: Cut(), state: state, isInked: isMain)
        case .popup:
            Flat(shape: Rectangle(), state: state)
                .overlay(alignment: .trailing) { Chevrons().stroke(strong, lineWidth: 1.2).frame(width: 7, height: 10).padding(.trailing, 7) }
        case .checkbox:
            Flat(shape: Rectangle(), state: state, isInked: state.isOn, edge: soft)
                .overlay { if state.isOn { Tick().stroke(state.isEnabled ? light : soft, lineWidth: 1.6).padding(3) } }
        case .tab(let i, let count):
            let shape = Cut(start: i == 0, end: i == count - 1)
            Flat(shape: shape, state: state, fill: state.isOn ? field : shade, ring: 2.5)      // inside: the next one would cover it
                .overlay(alignment: .bottom) { if state.isOn { Rectangle().fill(accent).frame(height: 3) } }
                .clipShape(shape)
        case .field:
            Flat(shape: Rectangle(), state: state, ring: nil)           // it has .focus
        case .favorites:
            Flat(shape: Cut(), state: state, isInked: state.isOn)
                .overlay {
                    Star().fill(state.isOn ? light : .clear).overlay(Star().stroke(state.isOn ? light : soft, lineWidth: 1)).frame(width: 11, height: 11)
                }
        case .focus:
            Rectangle().strokeBorder(accent, lineWidth: 2)
        case .rail:
            Rectangle().fill(mark).mask { Line().stroke(style: StrokeStyle(lineWidth: 1, dash: state.isEnabled ? [] : [3, 2])) }.frame(height: 1)
        case .usual:
            Rectangle().fill(mark)
        case .knob:
            let isHeld = state.isEnabled && (state.isHovered || state.isPressed)
            Rectangle().fill(!state.isEnabled ? field : state.isInSelection ? .white : strong)
                .overlay { if !state.isEnabled { Rectangle().strokeBorder(soft, lineWidth: 1) } }
                .frame(width: isHeld ? 7 : 5)
                .overlay { if state.isFocused { Rectangle().stroke(state.isInSelection ? .white : accent, lineWidth: 1.5).padding(-2.5) } }
        case .play:
            Flat(shape: Cut(), state: state, fill: state.isOn ? accent : field)
                .overlay {
                    if state.isOn {
                        HStack(spacing: 4) { Rectangle().frame(width: 5, height: 15); Rectangle().frame(width: 5, height: 15) }.foregroundStyle(light)
                    } else {
                        Triangle().fill(state.isEnabled ? strong : soft.opacity(0.6)).frame(width: 14, height: 16).offset(x: 2)
                    }
                }
        case .light(let light):
            Flat(shape: Cut(), state: ControlState(isFocused: state.isFocused), isInked: state.isHovered, edge: soft)
                .overlay {
                    Sign(light: light).stroke(state.isHovered ? Metalheart.light : soft, lineWidth: 1.2).frame(width: 6, height: 6)
                }
        case .grip:
            Path { path in
                for i in 0..<3 {
                    let d = CGFloat(i) * 4 + 3
                    path.move(to: CGPoint(x: 13, y: 13 - d))
                    path.addLine(to: CGPoint(x: 13 - d, y: 13))
                }
            }
            .stroke(soft, lineWidth: 1)
        case .gauge(let value), .progress(let value):
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Rectangle().fill(field).overlay(Rectangle().strokeBorder(soft, lineWidth: 1))
                    Rectangle().fill(accent).padding(2).frame(width: max(space.size.width * value, 4), alignment: .leading)
                }
            }
        }
    }

    static func paint(_ drawing: Drawing, in rect: NSRect, _ state: ControlState) {
        switch drawing {
        case .selection:
            NSColor(state.isOn ? accent : Color(hex: 0xD5DCDD)).setFill()
            rect.fill()
            NSColor(accent).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: 3, height: rect.height).fill()
        case .tile, .graph, .cells:
            box(rect)
            NSColor(Color(hex: 0xDFE5E5)).setFill()
            if case .graph = drawing { for line in 1..<4 { NSRect(x: rect.minX + 2, y: rect.minY + CGFloat(line) * 6, width: rect.width - 4, height: 0.5).fill() } }
            if case .cells(let cells) = drawing { for cell in cells { cell.fill() } }
        case .slot:
            NSColor(field).setFill()
            rect.fill()
            NSColor(line).setFill()
            NSRect(x: 0, y: 0, width: 1, height: rect.height).fill()
        case .thumb:
            NSColor(soft).setFill()
            rect.insetBy(dx: 4, dy: 2).offsetBy(dx: 0.5, dy: 0).fill()
        case .help:
            let shape = NSBezierPath(cgPath: Cut(inset: 0.5).path(in: rect).cgPath)
            NSColor(state.isHovered ? strong : field).setFill()
            shape.fill()
            NSColor(state.isFocused ? accent : state.isHovered ? strong : line).setStroke()
            shape.lineWidth = state.isFocused ? 2 : 1
            shape.stroke()
            let sign = NSAttributedString(string: "?", attributes: [.font: Theme.metalheart.nsFont(10, bold: true), .foregroundColor: NSColor(state.isHovered ? light : soft)])
            sign.draw(at: NSPoint(x: rect.midX - sign.size().width / 2, y: rect.midY - sign.size().height / 2))
        case .remove:
            box(rect.insetBy(dx: 0.5, dy: 0.5), edge: state.isHovered ? strong : line, state.isHovered ? strong : field)
            let sign = NSBezierPath(cgPath: Sign(light: .close).path(in: rect.insetBy(dx: 4.5, dy: 4.5)).cgPath)
            NSColor(state.isHovered ? light : soft).setStroke()
            sign.lineWidth = 1.2
            sign.stroke()
        case .favorite:
            let star = NSBezierPath(cgPath: Star().path(in: rect.insetBy(dx: 1, dy: 1)).cgPath)
            NSColor(state.isInSelection ? light : state.isOn || state.isHovered ? strong : soft.opacity(0.55)).set()
            if state.isOn { star.fill() }
            star.stroke()
        }
    }

    private static func box(_ rect: NSRect, edge: Color = line, _ fill: Color = field) {
        NSColor(edge).setFill()
        rect.fill()
        NSColor(fill).setFill()
        rect.insetBy(dx: 1, dy: 1).fill()
    }
}

/// Behind words and controls: light enough to read them on any picture, which can still be made out through it.
/// It is solid if macOS is set to less transparency.
private struct Pane: View {
    @Environment(\.accessibilityReduceTransparency) private var isSolid
    var body: some View { Metalheart.field.opacity(isSolid ? 1 : Metalheart.pane) }
}

/// A flat shape with a line around it, and what every state does to it. None of them is told by its colour alone:
/// under the pointer the line gets heavier, or a second one appears inside, a press fills the shape, what can't be
/// used has a broken line, and the keyboard draws another one around it.
private struct Flat<S: InsettableShape>: View {
    let shape: S, state: ControlState
    var fill = Metalheart.field
    var isInked = false                     // filled with the colour of the text, as the main button is
    var edge = Metalheart.line
    var ring: CGFloat? = -3                 // how far inside the shape the one of the keyboard is

    var body: some View {
        let isTouched = state.isHovered || state.isPressed
        if !state.isEnabled {
            shape.fill(fill.opacity(Metalheart.pane)).overlay(shape.strokeBorder(edge, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        } else {
            shape.fill(isInked ? state.isPressed ? Metalheart.soft : Metalheart.strong : state.isPressed ? Metalheart.line : fill)
                .overlay {
                    if !isInked { shape.strokeBorder(isTouched ? Metalheart.strong : edge, lineWidth: isTouched ? 1.5 : 1) }
                    else if isTouched { shape.inset(by: 2).strokeBorder(Metalheart.light, lineWidth: 1) }
                }
                .overlay { if state.isFocused, let ring { shape.inset(by: ring).strokeBorder(Metalheart.accent, lineWidth: 1.5) } }
        }
    }
}

/// A rectangle with two opposite corners rounded, as far as its height allows: the upper one at its end and the
/// lower one at its start. In a row of joined ones, only the first and the last have theirs.
private struct Cut: InsettableShape {
    var start = true, end = true
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let radius = max(min(rect.height * 0.4, 12) - inset, 0)
        return UnevenRoundedRectangle(bottomLeadingRadius: start ? radius : 0, topTrailingRadius: end ? radius : 0, style: .circular)
            .path(in: rect.insetBy(dx: inset, dy: inset))
    }

    func inset(by amount: CGFloat) -> Cut { Cut(start: start, end: end, inset: inset + amount) }
}

private struct Line: Shape {
    func path(in r: CGRect) -> Path { Path { $0.addLines([CGPoint(x: 0, y: r.midY), CGPoint(x: r.maxX, y: r.midY)]) } }
}

private struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        Path { $0.addLines([CGPoint(x: 0, y: r.height * 0.55), CGPoint(x: r.width * 0.38, y: r.height * 0.9), CGPoint(x: r.width, y: r.height * 0.1)]) }
    }
}

private struct Chevrons: Shape {
    func path(in r: CGRect) -> Path {
        Path { path in
            path.addLines([CGPoint(x: 0, y: r.height * 0.34), CGPoint(x: r.midX, y: 0), CGPoint(x: r.maxX, y: r.height * 0.34)])
            path.addLines([CGPoint(x: 0, y: r.height * 0.66), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.maxX, y: r.height * 0.66)])
        }
    }
}

/// What the buttons of a window do: close, minimize or zoom.
private struct Sign: Shape {
    let light: Control.Light

    func path(in r: CGRect) -> Path {
        Path { path in
            if light == .close {
                path.addLines([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)])
                path.addLines([CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.minY)])
            } else {
                path.addLines([CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.maxX, y: r.midY)])
                if light == .zoom { path.addLines([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.midX, y: r.maxY)]) }
            }
        }
    }
}
