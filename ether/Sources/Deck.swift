import AppKit
import SwiftUI

/// The player: the open sound as a wave, and what can be done with a part of it.
struct DeckView: View {
    @EnvironmentObject private var studio: Studio
    @EnvironmentObject private var player: Player

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    player.toggle()
                    NSApp.keyWindow?.makeFirstResponder(nil)        // from here on, Space plays and pauses
                } label: {
                    Gel(shape: Circle()).frame(width: 42, height: 42)
                        .overlay {
                            if player.isPlaying {
                                HStack(spacing: 4) { Rectangle().frame(width: 5, height: 15); Rectangle().frame(width: 5, height: 15) }.foregroundStyle(.black.opacity(0.8))
                            } else {
                                Triangle().fill(.black.opacity(0.8)).frame(width: 15, height: 17).offset(x: 2)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                .help(player.isPlaying ? "Pause (Space)" : "Play (Space)")
                .disabled(studio.current == nil)

                ZStack {
                    Screen()
                    Wave(sound: studio.current, parts: studio.parts, turns: player.turns, playing: player.isPlaying, studio: studio)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                }
            }
            HStack(spacing: 8) {
                Toggle("Loop", isOn: $player.loops).toggleStyle(AquaCheckbox()).frame(width: 54, alignment: .leading)
                Text("Part:").font(Aqua.font()).foregroundStyle(.black).etched()
                if studio.parts.count > 1 {
                    Text("\(studio.parts.count) selected").font(Aqua.font()).foregroundStyle(.black).etched().frame(width: 150, alignment: .leading)
                } else {
                    NumberField(label: "Part starts at", value: edge(\.lowerBound), range: 0...length, decimals: 2, width: 54,
                                live: { $0 < studio.parts.first?.upperBound ?? 0 })
                    Text("to").font(Aqua.font()).foregroundStyle(.black).etched()
                    NumberField(label: "Part ends at", value: edge(\.upperBound), range: 0...length, decimals: 2, width: 54,
                                live: { $0 > studio.parts.first?.lowerBound ?? .infinity })
                    Text("s").font(Aqua.font()).foregroundStyle(.black).etched()
                }
                HintButton("region")
                Text("Change:").font(Aqua.font()).foregroundStyle(.black).etched().padding(.leading, 14)
                AquaSlider(label: "Change in the part", value: $studio.partChange, range: 0.05...1, usual: 1).frame(width: 110)
                NumberField(label: "Change in the part", value: $studio.partChange, range: 0.05...1, scale: 100, width: 38)
                Text("%").font(Aqua.font()).foregroundStyle(.black).etched()
                HintButton("regionchange")
                Button(studio.parts.count > 1 ? "Redo Parts" : "Redo Part") { studio.generate(redo: true) }
                    .buttonStyle(AquaButton(prominent: true)).padding(.leading, 8)
                    .disabled(studio.parts.isEmpty || studio.phase != .ready)
                Button("Deselect") { studio.parts = [] }.buttonStyle(AquaButton()).disabled(studio.parts.isEmpty)
                Spacer(minLength: 0)
                Button(studio.parts.isEmpty ? "Use as Source" : studio.parts.count == 1 ? "Use Part as Source" : "Use Parts as Sources") { studio.useCurrentAsSource() }
                    .buttonStyle(AquaButton()).disabled(studio.current == nil)
            }
            .frame(height: 24)
        }
    }

    private var length: Double { studio.current?.seconds ?? 0 }

    /// One end of the selection. Typing the first number with nothing selected starts a part of a second.
    /// An end that passes the other one pushes it along, so such a number has to be finished first.
    private func edge(_ end: KeyPath<ClosedRange<Double>, Double>) -> Binding<Double> {
        Binding(get: { studio.parts.first?[keyPath: end] ?? 0 }, set: { value in
            guard studio.current != nil, studio.parts.first.map({ $0[keyPath: end] != value }) ?? (value > 0) else { return }
            let old = studio.parts.first ?? max(value - (end == \.lowerBound ? 0 : 1), 0)...min(value + (end == \.lowerBound ? 1 : 0), length)
            let ends = end == \.lowerBound ? (value, max(old.upperBound, min(value + 0.1, length))) : (min(old.lowerBound, max(value - 0.1, 0)), value)
            if ends.0 < ends.1 { studio.parts = [ends.0...ends.1] }
        })
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { $0.addLines([CGPoint(x: 0, y: 0), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: 0, y: r.maxY)]); $0.closeSubpath() }
    }
}

struct Wave: NSViewRepresentable {
    let sound: Sound?
    let parts: [ClosedRange<Double>]
    let turns: Int                      // changes whenever the player starts, stops or jumps
    let playing: Bool
    let studio: Studio

    func makeNSView(context: Context) -> WaveSurface { WaveSurface(studio) }
    func updateNSView(_ view: WaveSurface, context: Context) { view.show(sound, parts: parts, playing: playing) }
}

/// Click to jump, drag to select a part, hold Shift to add another one, drag an edge to adjust it.
/// Core Animation moves the playhead by itself, so following the sound costs next to nothing.
final class WaveSurface: NSView {
    private let studio: Studio
    private let title = CATextLayer(), readout = CATextLayer(), wave = CAShapeLayer(), heard = CAShapeLayer()
    private let cover = CALayer(), marks = CALayer(), head = CALayer(), ticks = CAShapeLayer(), figures = CALayer()
    private var sound: Sound?
    private var parts: [ClosedRange<Double>] = []
    private var playing = false
    private var clockwork: Timer?
    private var drag: (from: Double, kept: [ClosedRange<Double>], moved: Bool)?

    private let header: CGFloat = 17, footer: CGFloat = 14, most = Studio.mostParts
    override var isFlipped: Bool { true }

    init(_ studio: Studio) {
        self.studio = studio
        super.init(frame: .zero)
        wantsLayer = true
        for text in [title, readout] {
            text.font = Aqua.nsFont(11, bold: text === title)
            text.fontSize = 11
            text.foregroundColor = NSColor(Aqua.segment).cgColor
            text.truncationMode = .end
            text.actions = ["contents": NSNull()]           // new text replaces the old at once, without a fade
        }
        readout.alignmentMode = .right
        wave.fillColor = NSColor(Aqua.segment).withAlphaComponent(0.42).cgColor
        heard.fillColor = NSColor(Aqua.segment).cgColor
        cover.backgroundColor = .black
        heard.mask = cover
        head.backgroundColor = NSColor(Color(hex: 0xB01010)).cgColor
        ticks.strokeColor = NSColor(Aqua.segment).withAlphaComponent(0.55).cgColor
        ticks.lineWidth = 1
        for layer in [marks, wave, heard, ticks, figures, head, title, readout] { self.layer?.addSublayer(layer) }
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel("Position in the sound")
    }

    required init?(coder: NSCoder) { nil }

    func show(_ sound: Sound?, parts: [ClosedRange<Double>], playing: Bool) {
        let fresh = sound?.id != self.sound?.id
        (self.sound, self.parts, self.playing) = (sound, parts, playing)
        arrange(everything: fresh)
        clockwork?.invalidate()
        clockwork = nil
        if playing {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tell() }
            timer.tolerance = 0.03
            RunLoop.main.add(timer, forMode: .common)
            clockwork = timer
        }
    }

    override func viewWillMove(toWindow window: NSWindow?) { if window == nil { clockwork?.invalidate() } }

    override func layout() {
        super.layout()
        if head.superlayer != nil, wave.frame.width != bounds.width { arrange(everything: true) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for layer in [title, readout] { layer.contentsScale = window?.backingScaleFactor ?? 2 }
        arrange(everything: true)
    }

    private var field: NSRect { NSRect(x: 0, y: header, width: bounds.width, height: max(bounds.height - header - footer, 1)) }
    private func x(_ time: Double) -> CGFloat { bounds.width * time / max(sound?.seconds ?? 1, 0.01) }
    private func time(_ x: CGFloat) -> Double { min(max(x / max(bounds.width, 1), 0), 1) * (sound?.seconds ?? 0) }

    private func tell() {
        guard let sound else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        readout.string = "\(WaveSurface.exact(studio.player.position)) of \(WaveSurface.exact(sound.seconds))"
        CATransaction.commit()
        setAccessibilityValue(readout.string)
    }

    private static func exact(_ seconds: Double) -> String {
        let tenths = Int((seconds * 10).rounded(.down))
        return String(format: "%d:%02d.%d", tenths / 600, tenths / 10 % 60, tenths % 10)
    }

    private func arrange(everything: Bool) {
        guard bounds.width > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        title.frame = NSRect(x: 0, y: 0, width: bounds.width - 130, height: 15)
        readout.frame = NSRect(x: bounds.width - 130, y: 0, width: 130, height: 15)
        title.string = sound?.title ?? "Sounds you make play here. You can also drop a file."
        guard let sound else {
            readout.string = ""
            for layer in [wave, heard, ticks] { layer.path = nil }
            for layer in [marks, figures] { layer.sublayers = nil }
            head.isHidden = true
            cover.removeAllAnimations()
            return
        }
        head.isHidden = false
        if everything { drawWave(sound) }
        marks.sublayers = parts.map { part in
            let mark = CALayer()
            mark.frame = CGRect(x: x(part.lowerBound), y: field.minY, width: max(x(part.upperBound) - x(part.lowerBound), 1), height: field.height)
            mark.backgroundColor = NSColor(Aqua.blue).withAlphaComponent(0.34).cgColor
            mark.borderColor = NSColor(Aqua.blue).cgColor
            mark.borderWidth = 1
            return mark
        }
        let position = studio.player.position
        cover.bounds = CGRect(origin: .zero, size: field.size)
        cover.anchorPoint = CGPoint(x: 1, y: 0)
        cover.position = CGPoint(x: x(position), y: 0)
        head.bounds = CGRect(x: 0, y: 0, width: 1, height: field.height)
        head.anchorPoint = CGPoint(x: 0.5, y: 0)
        head.position = CGPoint(x: x(position), y: field.minY)
        for layer in [cover, head] {
            layer.removeAllAnimations()
            guard playing else { continue }
            let run = CABasicAnimation(keyPath: "position.x")
            run.fromValue = 0
            run.toValue = bounds.width
            run.duration = sound.seconds
            run.timeOffset = position
            run.repeatCount = .infinity         // looping, or until the player says it has finished
            layer.add(run, forKey: "run")
        }
        tell()
    }

    private func drawWave(_ sound: Sound) {
        let size = field.size, middle = size.height / 2, path = CGMutablePath(), columns = Int(size.width), peaks = sound.peaks
        if !peaks.isEmpty {
            for i in 0..<columns {              // one bar per point, as high as the loudest moment in it
                let from = i * peaks.count / columns, to = max((i + 1) * peaks.count / columns, from + 1)
                let height = max(CGFloat(peaks[from..<min(to, peaks.count)].max() ?? 0) * (size.height - 4), 1)
                path.addRect(CGRect(x: CGFloat(i), y: middle - height / 2, width: 1, height: height))
            }
        }
        for layer in [wave, heard] {
            layer.frame = field
            layer.path = path
        }
        // A ruler with a readable distance between its numbers.
        let step = [0.1, 0.25, 0.5, 1, 2, 5, 10, 20, 30, 60].first { x($0) >= 56 } ?? 60, lines = CGMutablePath()
        ticks.frame = CGRect(x: 0, y: field.maxY, width: bounds.width, height: footer)
        figures.sublayers = stride(from: 0, through: sound.seconds, by: step).map { time in
            let at = x(time).rounded() + 0.5
            lines.move(to: CGPoint(x: at, y: 0))
            lines.addLine(to: CGPoint(x: at, y: 4))
            let text = CATextLayer()
            text.string = step < 1 ? time.formatted(.number.precision(.fractionLength(0...2))) : clock(time)
            text.font = Aqua.nsFont(9)
            text.fontSize = 9
            text.foregroundColor = NSColor(Aqua.segment).withAlphaComponent(0.8).cgColor
            text.contentsScale = window?.backingScaleFactor ?? 2
            text.frame = CGRect(x: at + 3, y: field.maxY + 2, width: 40, height: 12)
            text.isHidden = at + 26 > bounds.width
            return text
        }
        for part in 1..<max(Int(sound.seconds / step * 5) + 1, 2) {
            let at = x(Double(part) * step / 5).rounded() + 0.5
            lines.move(to: CGPoint(x: at, y: 0))
            lines.addLine(to: CGPoint(x: at, y: 2))
        }
        ticks.path = lines
    }

    // MARK: Selecting

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(field, cursor: .iBeam) }

    /// The edge under the pointer, as the other end of its part.
    private func opposite(edgeAt place: CGFloat) -> (part: Int, anchor: Double)? {
        for (i, part) in parts.enumerated() {
            if abs(x(part.lowerBound) - place) < 5 { return (i, part.upperBound) }
            if abs(x(part.upperBound) - place) < 5 { return (i, part.lowerBound) }
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard sound != nil else { return }
        let place = convert(event.locationInWindow, from: nil).x, adds = event.modifierFlags.contains(.shift)
        if let edge = opposite(edgeAt: place) {
            var others = parts
            others.remove(at: edge.part)
            drag = (edge.anchor, others, false)
        } else {
            drag = (time(place), adds ? parts : [], false)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = drag else { return }
        let place = convert(event.locationInWindow, from: nil).x
        guard start.moved || abs(x(start.from) - place) > 3 else { return }
        drag?.moved = true
        let now = time(place), ends = min(start.from, now)...max(start.from, now)
        guard ends.upperBound - ends.lowerBound > 0.02 else { return }
        studio.parts = WaveSurface.joined(start.kept.prefix(most - 1) + [ends])
    }

    override func mouseUp(with event: NSEvent) {
        if let drag, !drag.moved { studio.player.seek(time(convert(event.locationInWindow, from: nil).x)) }
        drag = nil
    }

    /// In order, with overlapping parts made one.
    static func joined(_ parts: some Sequence<ClosedRange<Double>>) -> [ClosedRange<Double>] {
        parts.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { result, part in
            if let last = result.last, part.lowerBound <= last.upperBound { result[result.count - 1] = last.lowerBound...max(last.upperBound, part.upperBound) }
            else { result.append(part) }
        }
    }

    override func accessibilityPerformIncrement() -> Bool { studio.player.seek(studio.player.position + 1); return true }
    override func accessibilityPerformDecrement() -> Bool { studio.player.seek(studio.player.position - 1); return true }

    // MARK: Dropping a file

    private func file(_ info: NSDraggingInfo) -> URL? {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first
    }

    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation { file(info) == nil ? [] : .copy }

    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        guard let url = file(info) else { return false }
        studio.open(file: url)
        return true
    }
}
