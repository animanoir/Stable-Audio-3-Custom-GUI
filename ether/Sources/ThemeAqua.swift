import AppKit
import SwiftUI

extension Theme {
    /// A Mac around 2005: brushed metal, gel controls, Lucida Grande. Nothing moves by itself.
    static let aqua = Theme(
        id: "aqua", name: "Aqua",
        regular: "LucidaGrande", bold: "LucidaGrande-Bold", code: "Monaco",
        ink: Aqua.ink, etch: .white.opacity(0.65),
        field: .white, stripe: Color(hex: 0xEDF3FE), paper: Color(hex: 0xFFFFCC), hairline: .black.opacity(0.18),
        part: Aqua.blue.opacity(0.34), partEdge: Aqua.blue, playhead: Color(hex: 0xB01010),
        bars: Color(nsColor: NSColor(cgColor: CGColor(red: 0.10, green: 0.85, blue: 0.16, alpha: 1))!),
        surface: { AnyView(Aqua.surface($0)) }, control: { AnyView(Aqua.control($0, $1)) }, paint: Aqua.paint)
}

private enum Aqua {
    static let blue = Color(hex: 0x3875D7), glow = Color(hex: 0x6FA8E8)
    static let segment = Color(hex: 0x2B331C)       // what displays show

    static func ink(_ ink: Ink) -> Color {
        switch ink {
        case .heading, .label, .value, .tab: .black
        case .faint: .black.opacity(0.55)
        case .alert: Color(hex: 0x8A1010)
        case .tooLong: Color(hex: 0xA31515)
        case .placeholder: Color(nsColor: NSColor(white: 0.55, alpha: 1))
        case .ignored: Color(nsColor: NSColor(white: 0.66, alpha: 1))
        case .text(let strength), .tag(let strength): .black.opacity(strength)
        case .selected(let strength): .white.opacity(strength)
        case .display(let strength): segment.opacity(strength)
        case .button(_, let isEnabled): .black.opacity(isEnabled ? 1 : 0.38)
        }
    }

    @ViewBuilder static func surface(_ surface: Surface) -> some View {
        switch surface {
        case .window: Metal()
        case .band: EmptyView()
        case .tray: Tray()
        case .display: Screen()
        case .list: Color.white
        case .box(let isRaised): Rectangle().fill(.white).shadow(color: .black.opacity(isRaised ? 0.45 : 0), radius: 14, y: 7)
        case .edge: Inset()
        case .footer:
            LinearGradient(colors: [Color(hex: 0xF7F7F7), Color(hex: 0xDFDFDF)], startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.18)).frame(height: 1) }
        case .tag:
            Theme.aqua.paper.overlay(Rectangle().strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
        }
    }

    @ViewBuilder static func control(_ control: Control, _ state: ControlState) -> some View {
        let blueIfOn = state.isEnabled ? Tint.blue : .clear
        switch control {
        case .button(let isMain):
            Gel(shape: Capsule(), tint: isMain ? blueIfOn : .clear, pressed: state.isPressed).opacity(state.isEnabled ? 1 : 0.6)
        case .popup:
            Gel(shape: RoundedRectangle(cornerRadius: 5))
                .overlay(alignment: .trailing) {
                    Gel(shape: UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5), tint: blueIfOn)
                        .frame(width: 19)
                        .overlay { Arrows().fill(.black.opacity(0.85)).frame(width: 6, height: 11) }
                }
        case .checkbox:
            Gel(shape: RoundedRectangle(cornerRadius: 2.5), tint: state.isOn ? .blue : .clear)
                .overlay {
                    if state.isOn {
                        Tick().stroke(.black, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .frame(width: 10, height: 11).offset(x: 1.5, y: -2)
                    }
                }
        case .tab(let i, let count):
            Gel(shape: UnevenRoundedRectangle(topLeadingRadius: i == 0 ? 5 : 0, bottomLeadingRadius: i == 0 ? 5 : 0,
                                              bottomTrailingRadius: i == count - 1 ? 5 : 0, topTrailingRadius: i == count - 1 ? 5 : 0),
                tint: state.isOn ? .blue : .clear)
        case .field:
            Rectangle().fill(.white)
                .overlay(Rectangle().strokeBorder(LinearGradient(colors: [Color(hex: 0x7E7E7E), Color(hex: 0xC4C4C4)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.10)).frame(height: 1).padding(.horizontal, 1).offset(y: 1) }
        case .favorites:
            Gel(shape: RoundedRectangle(cornerRadius: 5), tint: state.isOn ? .blue : .clear)
                .overlay {
                    Star().fill(.black.opacity(state.isOn ? 0.85 : 0)).overlay(Star().stroke(.black.opacity(0.75), lineWidth: 1)).frame(width: 12, height: 12)
                }
        case .rail:
            Capsule().fill(LinearGradient(colors: [Color(hex: 0x8E8E8E), Color(hex: 0xDADADA), Color(hex: 0xF4F4F4)], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(.black.opacity(0.45), lineWidth: 1))
        case .usual:
            Rectangle().fill(.black.opacity(0.55))
        case .knob:
            Gel(shape: Circle(), tint: blueIfOn, pressed: state.isPressed)
                .overlay { if state.isFocused { Circle().stroke(glow.opacity(0.9), lineWidth: 2.5).padding(-1.5) } }
        case .focus:
            Rectangle().stroke(glow.opacity(0.85), lineWidth: 2.5).padding(-1.5)
        case .play:
            Gel(shape: Circle())
                .overlay {
                    if state.isOn {
                        HStack(spacing: 4) { Rectangle().frame(width: 5, height: 15); Rectangle().frame(width: 5, height: 15) }.foregroundStyle(.black.opacity(0.8))
                    } else {
                        Triangle().fill(.black.opacity(0.8)).frame(width: 15, height: 17).offset(x: 2)
                    }
                }
        case .light(let light):
            let (tint, sign) = light == .close ? (Tint.red, "×") : light == .minimize ? (.yellow, "−") : (.green, "+")
            Gel(shape: Circle(), tint: tint)
                .overlay { if state.isHovered { Text(sign).font(Theme.aqua.font(11, bold: true)).foregroundStyle(tint.edge).offset(y: -1) } }
        case .grip:
            Path { path in
                for i in 0..<3 {
                    let d = CGFloat(i) * 4 + 3
                    path.move(to: CGPoint(x: 13, y: 13 - d))
                    path.addLine(to: CGPoint(x: 13 - d, y: 13))
                }
            }
            .stroke(.black.opacity(0.5), lineWidth: 1)
        case .gauge(let value):
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Rectangle().strokeBorder(segment.opacity(0.8), lineWidth: 1)
                    Rectangle().fill(segment.opacity(0.85)).padding(2)
                        .frame(width: max(space.size.width * value, 4), alignment: .leading)
                }
            }
        case .progress(let value):
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Rectangle().fill(LinearGradient(colors: [Color(hex: 0xD5D5D5), .white], startPoint: .top, endPoint: .bottom))
                    Rectangle().fill(LinearGradient(stops: Tint.blue.stops, startPoint: .top, endPoint: .bottom)).frame(width: space.size.width * value)
                    Rectangle().strokeBorder(.black.opacity(0.45), lineWidth: 1)
                }
            }
        }
    }

    static func paint(_ drawing: Drawing, in rect: NSRect, _ state: ControlState) {
        switch drawing {
        case .selection:
            let colors = state.isOn ? [NSColor(Color(hex: 0x6CA0E6)), NSColor(Color(hex: 0x2F68CC))] : [NSColor(white: 0.80, alpha: 1), NSColor(white: 0.70, alpha: 1)]
            NSGradient(colors: colors)?.draw(in: rect, angle: 90)
        case .tile:
            let frame = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
            NSGradient(colors: [NSColor(Color(hex: 0xEDF2DC)), NSColor(Color(hex: 0xD5DEB8))])?.draw(in: frame, angle: 90)
            NSColor(white: 0, alpha: 0.5).setStroke()
            frame.lineWidth = 1
            frame.stroke()
        case .slot:
            NSGradient(colors: [NSColor(white: 0.78, alpha: 1), NSColor(white: 0.93, alpha: 1), .white])?.draw(in: rect, angle: 0)
            NSColor(white: 0.62, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 1, height: rect.height).fill()
        case .thumb:
            let knob = rect.insetBy(dx: 2, dy: 1.5).offsetBy(dx: 0.5, dy: 0), shape = NSBezierPath(roundedRect: knob, xRadius: knob.width / 2, yRadius: knob.width / 2)
            NSGradient(colors: Tint.blue.colors, atLocations: [0, 0.42, 0.55, 1], colorSpace: .sRGB)?.draw(in: shape, angle: 0)
            NSColor(Tint.blue.edge).withAlphaComponent(0.75).setStroke()
            shape.lineWidth = 1
            shape.stroke()
        case .help:
            let shape = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            NSGradient(colors: Tint.clear.colors, atLocations: [0, 0.48, 0.52, 1], colorSpace: .sRGB)?.draw(in: shape, angle: -90)
            NSColor(Tint.clear.edge).setStroke()
            shape.stroke()
            let sign = NSAttributedString(string: "?", attributes: [.font: Theme.aqua.nsFont(10, bold: true), .foregroundColor: NSColor(white: 0.2, alpha: 1)])
            sign.draw(at: NSPoint(x: rect.midX - sign.size().width / 2, y: rect.midY - sign.size().height / 2 + 0.5))
        case .remove:
            NSColor(white: 0.55, alpha: 1).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            let lines = NSBezierPath()
            for (from, to) in [(NSPoint(x: 4.5, y: 4.5), NSPoint(x: 9.5, y: 9.5)), (NSPoint(x: 4.5, y: 9.5), NSPoint(x: 9.5, y: 4.5))] { lines.move(to: from); lines.line(to: to) }
            NSColor.white.setStroke()
            lines.lineWidth = 1.6
            lines.stroke()
        case .favorite:
            let star = NSBezierPath(cgPath: Star().path(in: rect.insetBy(dx: 1, dy: 1)).cgPath)
            let ink = state.isInSelection ? NSColor.white : NSColor(white: 0, alpha: state.isOn || state.isHovered ? 0.75 : 0.34)     // also on a gray row
            ink.set()
            if state.isOn { star.fill() }
            star.stroke()
        case .graph:                // like the monitor in Utilities
            box(rect)
            NSColor(red: 0.02, green: 0.26, blue: 0.045, alpha: 1).setFill()
            for line in 1..<4 { NSRect(x: rect.minX + 2, y: rect.minY + CGFloat(line) * 6, width: rect.width - 4, height: 0.5).fill() }
        case .cells(let cells):
            box(rect)
            NSColor(red: 0.02, green: 0.22, blue: 0.045, alpha: 1).setFill()
            for cell in cells { cell.fill() }
        }
    }

    private static func box(_ rect: NSRect) {
        NSColor(white: 1, alpha: 0.6).setFill()
        rect.offsetBy(dx: 0, dy: 1).fill()
        NSColor.black.setFill()
        rect.fill()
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

private struct Metal: View {
    var body: some View {
        Image(decorative: Aqua.metal, scale: 2).resizable(resizingMode: .tile)
            .overlay(LinearGradient(stops: [.init(color: .white.opacity(0.42), location: 0), .init(color: .white.opacity(0.05), location: 0.35),
                                            .init(color: .black.opacity(0.10), location: 1)], startPoint: .top, endPoint: .bottom))
    }
}

/// A shallow tray in the metal.
private struct Tray: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.black.opacity(0.055))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.black.opacity(0.24), lineWidth: 1))
            .background(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.65), lineWidth: 1).offset(y: 1))
    }
}

/// The edge of anything set into the metal: dark above, light below.
private struct Inset: View {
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
private struct Screen: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0xF3F6E6), location: 0), .init(color: Color(hex: 0xE6ECD0), location: 0.49),
                                          .init(color: Color(hex: 0xDBE3BF), location: 0.51), .init(color: Color(hex: 0xEAF0D5), location: 1)],
                                  startPoint: .top, endPoint: .bottom))
            .overlay(Inset(radius: 7))
    }
}

private struct Tint {
    let top, middle, lower, bottom, edge: Color

    static let clear = Tint(top: Color(hex: 0xFEFEFE), middle: Color(hex: 0xEFEFEF), lower: Color(hex: 0xE0E0E0), bottom: Color(hex: 0xFCFCFC), edge: Color(hex: 0x6F6F6F))
    static let blue = Tint(top: Color(hex: 0xD3E6FA), middle: Color(hex: 0x8CBDF0), lower: Color(hex: 0x5CA0EA), bottom: Color(hex: 0xB8E8FF), edge: Color(hex: 0x1F3F86))
    static let red = Tint(top: Color(hex: 0xF9B7AE), middle: Color(hex: 0xEA5A4F), lower: Color(hex: 0xD8291F), bottom: Color(hex: 0xFF9C8A), edge: Color(hex: 0x7A1410))
    static let yellow = Tint(top: Color(hex: 0xFFEBB0), middle: Color(hex: 0xF7BE4A), lower: Color(hex: 0xEE9F16), bottom: Color(hex: 0xFFE58A), edge: Color(hex: 0x8A5408))
    static let green = Tint(top: Color(hex: 0xD2F2C0), middle: Color(hex: 0x86CB62), lower: Color(hex: 0x53AC32), bottom: Color(hex: 0xC0F29A), edge: Color(hex: 0x2C6414))

    var stops: [Gradient.Stop] { [.init(color: top, location: 0), .init(color: middle, location: 0.48), .init(color: lower, location: 0.52), .init(color: bottom, location: 1)] }
    var colors: [NSColor] { [top, middle, lower, bottom].map(NSColor.init) }
}

/// A shape made of coloured gel: glossy above, lit from inside below.
private struct Gel<S: InsettableShape>: View {
    let shape: S
    var tint = Tint.clear
    var pressed = false

    var body: some View {
        shape.fill(LinearGradient(stops: tint.stops, startPoint: .top, endPoint: .bottom))
            .overlay { if pressed { shape.fill(.black.opacity(0.22)) } }
            .overlay(shape.strokeBorder(LinearGradient(colors: [tint.edge, tint.edge.opacity(0.65)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 0.8, y: 0.8)
    }
}

private struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: 0, y: r.height * 0.55)); $0.addLine(to: CGPoint(x: r.width * 0.35, y: r.height)); $0.addLine(to: CGPoint(x: r.width, y: 0)) }
    }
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
