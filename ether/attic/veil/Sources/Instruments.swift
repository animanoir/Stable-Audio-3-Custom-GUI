import AppKit
import SwiftUI

// MARK: Threads

/// Settings as pearls on hanging threads. Pull one down for more.
struct ThreadsView: View {
    @EnvironmentObject private var seance: Seance

    var body: some View {
        VStack(spacing: 0) {
            ModelPicker().frame(height: 74, alignment: .bottom)

            HStack(alignment: .top, spacing: 0) {
                PearlThread(name: "Length", value: $seance.seconds, range: 1...seance.longest, step: 1, curve: .log,
                            standard: 20, help: "How long the sound lasts",
                            describe: { $0 < 60 ? "\(Int($0)) s" : String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) })
                PearlThread(name: "Guidance", value: $seance.guidance, range: 1...8, step: 0.1, curve: .even,
                            standard: 1, help: "How strictly the sound follows the words. 1 is natural, and higher takes longer.",
                            describe: { String(format: "%.1f", $0) })
                PearlThread(name: "Steps", value: $seance.steps, range: 2...32, step: 1, curve: .even,
                            standard: 8, help: "How many passes shape the sound. The model is tuned for 8.",
                            describe: { "\(Int($0))" })
                if seance.source != nil {
                    PearlThread(name: "Change", value: $seance.change, range: 0.05...1, step: 0.01, curve: .even,
                                standard: 0.7, help: "How far to move from the sound you are reshaping",
                                describe: { "\(Int(($0 * 100).rounded()))%" })
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.6), value: seance.source)

            SeedView().frame(height: 60)
        }
        .padding(.trailing, 24)
    }
}

struct ModelPicker: View {
    @EnvironmentObject private var seance: Seance

    private static let names = [
        "medium": "Full model, any sound",
        "sm-music": "Small model, music",
        "sm-sfx": "Small model, effects",
    ]

    var body: some View {
        Menu {
            ForEach(seance.models, id: \.self) { model in
                Button { seance.model = model } label: {
                    if model == seance.model { Image(systemName: "checkmark") }
                    Text(ModelPicker.names[model] ?? model)
                }
            }
        } label: {
            HStack(spacing: 7) {
                Text(ModelPicker.names[seance.model] ?? seance.model).font(Ink.label(15))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(Ink.pearl)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(seance.models.isEmpty || seance.isWorking)
        .accessibilityLabel("Model")
    }
}

struct PearlThread: View {
    enum Curve { case even, log }

    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let curve: Curve
    let standard: Double
    let help: String
    let describe: (Double) -> String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @Local private var hovering = false
    @Local private var held = false
    @Local private var grab: CGFloat = 0
    @Local private var pull: CGFloat = 0        // sideways displacement while held
    @Local private var released = Date.distantPast
    @Local private var swinging = false

    private var fraction: Double {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        switch curve {
        case .even: return (clamped - range.lowerBound) / (range.upperBound - range.lowerBound)
        case .log: return log(clamped / range.lowerBound) / log(range.upperBound / range.lowerBound)
        }
    }

    private func set(fraction: Double) {
        let f = min(max(fraction, 0), 1)
        let raw = curve == .even ? range.lowerBound + f * (range.upperBound - range.lowerBound)
                                 : range.lowerBound * pow(range.upperBound / range.lowerBound, f)
        set(raw)
    }

    private func set(_ raw: Double) {
        value = min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { space in
                let top: CGFloat = 16, travel = space.size.height - 44, middle = space.size.width / 2
                TimelineView(.animation(paused: !swinging)) { clock in
                    let y = top + travel * fraction
                    let x = middle + sway(at: clock.date)
                    ZStack(alignment: .topLeading) {
                        Path { path in
                            path.move(to: CGPoint(x: middle, y: 0))
                            path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: middle + (x - middle) * 0.2, y: y * 0.5))
                            path.addQuadCurve(to: CGPoint(x: middle, y: space.size.height),
                                              control: CGPoint(x: x + (x - middle) * 0.3, y: (y + space.size.height) / 2))
                        }
                        .stroke(LinearGradient(colors: [Ink.pearl.opacity(0.05), Ink.pearl.opacity(0.55), Ink.pearl.opacity(0.10)],
                                               startPoint: .top, endPoint: .bottom), lineWidth: 1)
                        // Where the model was tuned to sit.
                        Capsule().fill(Ink.pearl.opacity(0.5)).frame(width: 9, height: 1)
                            .position(x: middle, y: top + travel * mark)
                        pearl.position(x: x, y: y)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let y = top + travel * fraction
                            if !held {
                                held = true
                                // Taking the pearl keeps it under the finger. Clicking the thread moves it there.
                                grab = abs(drag.startLocation.y - y) < 22 ? drag.startLocation.y - y : 0
                            }
                            pull = min(max(drag.location.x - middle, -16), 16)
                            set(fraction: (drag.location.y - grab - top) / travel)
                        }
                        .onEnded { _ in held = false; swing() }
                )
                .simultaneousGesture(TapGesture(count: 2).onEnded { set(standard) })
            }
            Text(describe(value)).font(Ink.voice(21)).monospacedDigit().foregroundStyle(Ink.pearl)
            Text(name).font(Ink.label(13)).foregroundStyle(Ink.pearl.opacity(focused ? 1 : 0.75))
                .overlay(alignment: .bottom) {
                    if focused { Rectangle().fill(Ink.pearl).frame(height: 1).offset(y: 3) }
                }
        }
        .frame(maxWidth: .infinity)
        .onHover { hovering = $0 }
        .help(help + " Double-click to reset.")
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .down, .right: nudge(1)
            case .up, .left: nudge(-1)
            @unknown default: break
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(describe(value))
        .accessibilityHint(help)
        .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
    }

    private var mark: Double {
        switch curve {
        case .even: return (standard - range.lowerBound) / (range.upperBound - range.lowerBound)
        case .log: return log(standard / range.lowerBound) / log(range.upperBound / range.lowerBound)
        }
    }

    private var pearl: some View {
        let size: CGFloat = held ? 27 : hovering || focused ? 25 : 22
        return Circle()
            .fill(RadialGradient(colors: [.white, Ink.pearl, Color(red: 0.62, green: 0.42, blue: 0.45), Color(red: 0.24, green: 0.30, blue: 0.33)],
                                 center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: size * 0.82))
            .frame(width: size, height: size)
            .shadow(color: Ink.flush.opacity(held ? 0.95 : hovering || focused ? 0.7 : 0.3), radius: held ? 16 : 9)
            .animation(.easeOut(duration: 0.2), value: size)
    }

    private func nudge(_ direction: Double) {
        set(value + direction * max(step, curve == .log && value >= 30 ? 5 : step))
        pull = 5
        swing()
    }

    private func swing() {
        guard !reduceMotion else { return }
        released = .now
        swinging = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.1) {
            if Date.now.timeIntervalSince(released) > 3 { swinging = false }
        }
    }

    /// The thread follows the hand sideways, and swings when let go.
    private func sway(at date: Date) -> CGFloat {
        if held { return pull }
        let since = date.timeIntervalSince(released)
        return swinging && since < 3 ? pull * exp(-1.9 * max(since, 0)) * cos(8.5 * since) : 0
    }
}

struct SeedView: View {
    @EnvironmentObject private var seance: Seance

    var body: some View {
        HStack(spacing: 8) {
            Text("Seed").font(Ink.label(13)).foregroundStyle(Ink.pearl.opacity(0.75))
            TextField("Seed", value: $seance.seed, format: .number.grouping(.never))
                .textFieldStyle(.plain).font(Ink.voice(18)).foregroundStyle(Ink.pearl)
                .frame(width: 76)
                .onSubmit { seance.keepSeed = true }
                .help("The same seed and settings always give the same sound")
            Toggle("Keep", isOn: $seance.keepSeed)
                .toggleStyle(.checkbox).font(Ink.label(13)).foregroundStyle(Ink.pearl).tint(Ink.flush)
                .help("Use this seed again instead of a new one each time")
        }
    }
}

// MARK: The playing sound

/// The current sound as a thread. Click to jump, drag to choose a part to invoke again.
struct WaveView: View {
    @EnvironmentObject private var seance: Seance

    var body: some View {
        if let sound = seance.current {
            HStack(spacing: 20) {
                PlayButton()
                wave(sound)
                PositionLabel(seconds: sound.seconds).frame(width: 104, alignment: .leading)
                LoopToggle()
                Label("Drag out", systemImage: "arrow.up.right.square")
                    .font(Ink.label(13)).foregroundStyle(Ink.pearl)
                    .padding(.vertical, 10).contentShape(Rectangle())
                    .onDrag { NSItemProvider(contentsOf: sound.url) ?? NSItemProvider() }
                    .help("Drag into Ableton, Finder or anywhere that takes audio")
            }
        }
    }

    private func wave(_ sound: Sound) -> some View {
        GeometryReader { space in
            let width = space.size.width, shape = WaveShape(peaks: sound.peaks)
            ZStack(alignment: .leading) {
                shape.fill(Ink.pearl.opacity(0.30))
                Played(shape: shape, seconds: sound.seconds)
                if let part = seance.selection {
                    let start = width * part.lowerBound / sound.seconds, end = width * part.upperBound / sound.seconds
                    ZStack(alignment: .leading) {
                        Ink.flush.opacity(0.30)
                        shape.fill(Ink.flush).frame(width: width).offset(x: -start)
                    }
                    .frame(width: max(end - start, 0), alignment: .leading)
                    .clipped()
                    .offset(x: start)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard abs(drag.translation.width) > 5 else { return }
                        let times = [drag.startLocation.x, drag.location.x].map { min(max($0 / width, 0), 1) * sound.seconds }
                        seance.selection = times.min()!...times.max()!
                    }
                    .onEnded { drag in
                        if abs(drag.translation.width) <= 5 {
                            seance.selection = nil
                            seance.player.seek(min(max(drag.location.x / width, 0), 1) * sound.seconds)
                        } else if let part = seance.selection, part.upperBound - part.lowerBound < 0.3 {
                            seance.selection = nil
                        }
                    }
            )
            .help("Click to jump. Drag across a part to invoke only that part again.")
        }
    }
}

struct WaveShape: Shape {
    let peaks: [Float]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard peaks.count > 1 else { return path }
        func point(_ i: Int, _ side: Double) -> CGPoint {
            CGPoint(x: rect.width * Double(i) / Double(peaks.count - 1),
                    y: rect.midY + side * max(0.6, Double(peaks[i]) * rect.height * 0.47))
        }
        path.addLines(peaks.indices.map { point($0, -1) } + peaks.indices.reversed().map { point($0, 1) })
        path.closeSubpath()
        return path
    }
}

/// The part already heard, and the playhead.
private struct Played: View {
    @EnvironmentObject private var player: Player
    let shape: WaveShape
    let seconds: Double

    var body: some View {
        Uncovered(shape: shape, seconds: seconds, position: player.position, playing: player.isPlaying, turns: player.turns)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Position")
            .accessibilityValue(clock(player.position))
            .accessibilityAdjustableAction { direction in
                player.seek(min(max(player.position + (direction == .increment ? 2 : -2), 0), seconds))
            }
    }

    /// Core Animation moves the edge by itself, so following playback costs the app nothing.
    private struct Uncovered: NSViewRepresentable {
        let shape: WaveShape
        let seconds, position: Double
        let playing: Bool
        let turns: Int

        func makeNSView(context: Context) -> Surface { Surface() }

        func updateNSView(_ view: Surface, context: Context) {
            view.show(shape, seconds: seconds, position: position, playing: playing)
        }

        final class Surface: NSView {
            private let wave = CAShapeLayer(), cover = CALayer(), head = CALayer()
            private var shape = WaveShape(peaks: [])
            private var seconds = 1.0, position = 0.0, playing = false
            private var since = CACurrentMediaTime()

            override var isFlipped: Bool { true }

            override init(frame: NSRect) {
                super.init(frame: frame)
                wantsLayer = true
                wave.fillColor = NSColor(Ink.pearl.opacity(0.95)).cgColor
                cover.backgroundColor = .black
                head.backgroundColor = NSColor(Ink.pearl).cgColor
                wave.mask = cover
                layer?.addSublayer(wave)
                layer?.addSublayer(head)
            }

            required init?(coder: NSCoder) { nil }

            func show(_ shape: WaveShape, seconds: Double, position: Double, playing: Bool) {
                (self.shape, self.seconds, self.position, self.playing) = (shape, max(seconds, 0.01), position, playing)
                since = CACurrentMediaTime()
                arrange()
            }

            override func layout() {
                super.layout()
                if wave.frame != bounds { arrange() }
            }

            private func arrange() {
                let width = bounds.width, height = bounds.height
                guard width > 1 else { return }
                let now = playing ? (position + CACurrentMediaTime() - since).truncatingRemainder(dividingBy: seconds) : position
                let heard = width * min(now / seconds, 1)
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                wave.frame = bounds
                wave.path = shape.path(in: bounds).cgPath
                cover.bounds = bounds
                cover.anchorPoint = CGPoint(x: 1, y: 0)
                cover.position = CGPoint(x: heard, y: 0)
                head.bounds = CGRect(x: 0, y: 0, width: 1.5, height: height)
                head.anchorPoint = CGPoint(x: 0.5, y: 0)
                head.position = CGPoint(x: heard, y: 0)
                for layer in [cover, head] {
                    layer.removeAllAnimations()
                    guard playing else { continue }
                    let run = CABasicAnimation(keyPath: "position.x")
                    run.fromValue = 0
                    run.toValue = width
                    run.duration = seconds
                    run.timeOffset = now
                    run.repeatCount = .infinity     // looping, or until the player says it has finished
                    layer.add(run, forKey: "run")
                }
                CATransaction.commit()
            }
        }
    }
}

private struct PlayButton: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        Button { player.toggle() } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 19)).foregroundStyle(Ink.pearl)
                .frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(player.isPlaying ? "Pause (Space)" : "Play (Space)")
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }
}

/// Counts whole seconds while it plays: every change here costs a layout of the window.
private struct PositionLabel: View {
    @EnvironmentObject private var player: Player
    let seconds: Double

    var body: some View {
        Group {
            if player.isPlaying {
                let start = Date.now.addingTimeInterval(-player.position.truncatingRemainder(dividingBy: 1))
                TimelineView(.periodic(from: start, by: 1)) { _ in
                    let at = Int(player.position + 0.05)
                    Text("\(at < 60 ? "\(at) s" : clock(Double(at))) of \(clock(seconds))")
                }
            } else {
                Text("\(clock(player.position)) of \(clock(seconds))")
            }
        }
        .font(Ink.label(13)).monospacedDigit().foregroundStyle(Ink.pearl.opacity(0.8))
    }
}

private struct LoopToggle: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        Toggle("Loop", isOn: $player.loops)
            .toggleStyle(.checkbox).font(Ink.label(13)).foregroundStyle(Ink.pearl).tint(Ink.flush)
    }
}

// MARK: Past sounds

struct ShelfView: View {
    @EnvironmentObject private var seance: Seance

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if seance.sounds.isEmpty {
                Text("Sounds you invoke gather here, and are saved in Music/Ether.")
                    .font(Ink.label(14)).foregroundStyle(Ink.pearl.opacity(0.65))
                    .padding(.top, 26)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(seance.sounds) { ShelfRow(sound: $0) }
                    }
                    .padding(.vertical, 20)
                }
                .scrollIndicators(.never)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.05),
                                             .init(color: .black, location: 0.90), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ShelfRow: View {
    @EnvironmentObject private var seance: Seance
    let sound: Sound
    @Local private var hovering = false

    var body: some View {
        let open = seance.current?.id == sound.id
        Button { seance.open(sound) } label: {
            HStack(spacing: 10) {
                SigilView(sound: sound).foregroundStyle(open ? Ink.flush : Ink.pearl)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sound.name).font(Ink.voice(15)).lineLimit(2).multilineTextAlignment(.leading)
                        .foregroundStyle(Ink.pearl)
                    Text(clock(sound.seconds)).font(Ink.label(12)).foregroundStyle(Ink.pearl.opacity(0.7))
                }
            }
            .opacity(open || hovering ? 1 : 0.66)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .onDrag { NSItemProvider(contentsOf: sound.url) ?? NSItemProvider() }
        .help("Click to play. Drag into Ableton or Finder. Right-click for more.")
        .contextMenu {
            Button("Reshape this sound") { seance.reshape(sound.url) }
            Button("Bring back its words and settings") { seance.recall(sound) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([sound.url]) }
            Divider()
            Button("Move to Trash") { seance.trash(sound) }
        }
    }
}

/// A sound's own figure, small. Drawn once, off the main thread, and only for rows on screen.
struct SigilView: View {
    let sound: Sound
    @Local private var image: CGImage?
    private static let side: CGFloat = 50
    private static let drawn = NSCache<NSString, CGImage>()

    var body: some View {
        ZStack {
            if let image { Image(decorative: image, scale: 2).renderingMode(.template) }
        }
        .frame(width: SigilView.side, height: SigilView.side)
        .task(id: sound.id) {
            let key = sound.id as NSString
            if let ready = SigilView.drawn.object(forKey: key) { image = ready; return }
            let sound = sound, side = Int(SigilView.side * 2)
            image = await Task.detached(priority: .utility) {
                Figure(seed: sound.seed, words: sound.prompt).sigil(side: side, field: Seance.outline(sound.peaks))
            }.value
            if let image { SigilView.drawn.setObject(image, forKey: key) }
        }
    }
}
