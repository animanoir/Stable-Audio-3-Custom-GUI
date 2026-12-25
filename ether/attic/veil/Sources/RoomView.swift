import SwiftUI
import UniformTypeIdentifiers

/// SwiftUI's `@State`. Since the macOS 27 SDK that name is a macro which only full Xcode can
/// expand, and this app builds with the command line tools alone.
typealias Local = SwiftUI.State

enum Ink {
    static let pearl = Color(red: 0.945, green: 0.865, blue: 0.825)
    static let flush = Color(red: 0.800, green: 0.330, blue: 0.375)
    static let wine = Color(red: 0.170, green: 0.045, blue: 0.085)
    static let absinthe = Color(red: 0.690, green: 0.765, blue: 0.560)   // banished words only

    /// Hoefler for anything spoken: whispers, sounds, values. Optima for the instrument itself.
    static func voice(_ size: CGFloat) -> Font { .custom("HoeflerText-Italic", size: size) }
    static func label(_ size: CGFloat) -> Font { .custom("Optima-Regular", size: size) }
}

/// The whole window: the figure in the middle, past sounds to the left, threads to the right.
struct RoomView: View {
    @EnvironmentObject private var seance: Seance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var writing: Bool
    @Local private var receiving = false
    @Local private var keys: Any?

    private let shelf: CGFloat = 216
    private let threads: CGFloat = 300
    private let foot: CGFloat = 196

    var body: some View {
        GeometryReader { room in
            let width = room.size.width - shelf - threads
            let height = room.size.height - foot
            let centre = CGPoint(x: shelf + width / 2, y: height / 2 + 14)
            let veil = CGSize(width: width / 2 / 1.10, height: height / 2 / 1.20)
            let radius = min(veil.height * 0.74, veil.width * 0.56)

            ZStack(alignment: .topLeading) {
                BodyView(state: seance.body, reduceMotion: reduceMotion)
                    .accessibilityHidden(true)

                VeilView(centre: centre, veil: veil, radius: radius)

                ShelfView()
                    .frame(width: shelf, height: height + 40)
                    .offset(y: 30)

                ThreadsView()
                    .frame(width: threads, height: height + 24)
                    .offset(x: room.size.width - threads)

                VStack(spacing: 12) {
                    NoticeView()       // under the figure, clear of the shelf and the threads
                        .padding(.leading, shelf - 32)
                        .padding(.trailing, threads - 32)
                    if seance.current != nil { WaveView().frame(height: 54) } else { Spacer().frame(height: 54) }
                    SpeakView(writing: $writing)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
                .frame(width: room.size.width, height: foot, alignment: .bottom)
                .offset(y: height)

                if receiving {
                    Text("Drop to reshape this sound")
                        .font(Ink.voice(24)).foregroundStyle(Ink.pearl)
                        .position(x: centre.x, y: centre.y + radius * 0.4)
                        .allowsHitTesting(false)
                }
            }
            .onAppear { place(centre, radius, veil) }
            .onChange(of: room.size) { place(centre, radius, veil) }
            .onContinuousHover { hover in
                if case .active(let point) = hover {
                    seance.body.pointer = point
                    seance.body.wake()
                }
            }
        }
        .ignoresSafeArea()
        .background(Color(red: 0.07, green: 0.02, blue: 0.035))
        .onDrop(of: [.fileURL], isTargeted: $receiving) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { seance.reshape(url) } }
            }
            return true
        }
        .onAppear {
            // Space plays and pauses, except while typing or when a control has the keyboard.
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 49, event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
                      !(event.window?.firstResponder is NSText), !NSApp.isFullKeyboardAccessEnabled,
                      seance.current != nil else { return event }
                seance.player.toggle()
                return nil
            }
        }
        .onDisappear { if let keys { NSEvent.removeMonitor(keys) } }
    }

    private func place(_ centre: CGPoint, _ radius: CGFloat, _ veil: CGSize) {
        seance.body.centre = centre
        seance.body.radius = radius
        seance.body.veil = veil
        seance.bend()
    }
}

// MARK: The veil and its whispers

struct VeilView: View {
    @EnvironmentObject private var seance: Seance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let centre: CGPoint
    let veil: CGSize
    let radius: CGFloat
    @Local private var held: UUID?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .fill(.clear)
                .contentShape(Circle())
                .frame(width: radius, height: radius)
                .position(centre)
                .onHover { seance.body.hover = $0; seance.body.wake() }
                .onTapGesture { seance.invoke() }
                .help("Click to invoke. Drop a sound here to reshape it.")
                .accessibilityHidden(true)

            ForEach(Array(zip(seance.omens.indices, Omens.places)), id: \.0) { index, place in
                OmenView(index: index, covered: (seance.source != nil && place.y > 0)
                         || seance.banished.contains { abs($0.x - place.x) < 0.4 && abs($0.y - place.y) < 0.2 })
                    .position(point(place.x, place.y))
            }

            ForEach(seance.whispers) { whisper in
                WhisperView(whisper: whisper, held: held == whisper.id)
                    .position(spot(whisper))
                    .gesture(
                        DragGesture(minimumDistance: 2, coordinateSpace: .named("veil"))
                            .onChanged { drag in
                                held = whisper.id
                                seance.body.held = true
                                seance.move(whisper.id, x: (drag.location.x - centre.x) / veil.width,
                                            y: (drag.location.y - centre.y) / veil.height)
                            }
                            .onEnded { _ in held = nil; seance.body.held = false; seance.settle() }
                    )
                    .transition(.opacity)
            }

            if held != nil {
                Text("Nearer is stronger. Past the line, a word is banished from the sound.")
                    .font(Ink.label(14)).foregroundStyle(Ink.pearl.opacity(0.85))
                    .position(x: centre.x, y: centre.y + veil.height * 1.13)
                    .allowsHitTesting(false)
            }

            if let source = seance.source {
                HStack(spacing: 8) {
                    Text("Reshaping \(source.url.deletingPathExtension().lastPathComponent)")
                        .font(Ink.label(14)).lineLimit(1)
                    RemoveButton(label: "Stop reshaping this sound") { seance.releaseSource() }
                }
                .foregroundStyle(Ink.pearl)
                .frame(maxWidth: 320)
                .position(x: centre.x, y: centre.y + veil.height * 0.94)
            }
        }
        .coordinateSpace(name: "veil")
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5), value: seance.whispers.map(\.id))
    }

    /// Where a word is shown: where it was put, but never so far out that it covers its neighbours.
    private func spot(_ whisper: Whisper) -> CGPoint {
        let room = max(veil.width * 1.10 + 20 - whisper.half.width, 0)
        let at = point(whisper.x, whisper.y)
        return CGPoint(x: min(max(at.x, centre.x - room), centre.x + room), y: at.y)
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: centre.x + x * veil.width, y: centre.y + y * veil.height)
    }
}

struct WhisperView: View {
    @EnvironmentObject private var seance: Seance
    let whisper: Whisper
    let held: Bool
    @Local private var hovering = false

    var body: some View {
        Text(whisper.text)
            .font(Ink.voice(whisper.fontSize))
            .strikethrough(whisper.banished, color: Ink.absinthe)
            .foregroundStyle(whisper.banished ? Ink.absinthe : Ink.pearl)
            .opacity(whisper.banished ? 0.85 : 0.78 + 0.22 * whisper.nearness)
            .multilineTextAlignment(.center)
            .lineLimit(4)
            .frame(maxWidth: 230)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: .black.opacity(0.9), radius: 3)
            .shadow(color: .black.opacity(0.8), radius: 12)
            .shadow(color: held ? Ink.flush : .clear, radius: 14)
            .padding(10)
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                if hovering && !held { RemoveButton(label: "Remove \(whisper.text)") { seance.remove(whisper.id) } }
            }
            .onHover { hovering = $0 }
            .onTapGesture(count: 2) { seance.edit(whisper.id) }
            .help("Drag to weigh it. Double-click to rewrite it.")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(whisper.text)
            .accessibilityValue(whisper.banished ? "Banished" : whisper.weight == .strong ? "Strong" : whisper.weight == .plain ? "Normal" : "Faint")
            .accessibilityAdjustableAction { direction in
                let scale = direction == .increment ? 0.85 : 1.18
                seance.move(whisper.id, x: whisper.x * scale, y: whisper.y * scale)
                seance.settle()
            }
            .accessibilityAction(named: "Remove") { seance.remove(whisper.id) }
    }
}

/// A suggested phrase. Seance swaps one for another now and then.
struct OmenView: View {
    @EnvironmentObject private var seance: Seance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    let covered: Bool           // something else needs this place
    @Local private var hovering = false

    var body: some View {
        Button { seance.call(index) } label: {
            Text(seance.omens[index])
                .font(Ink.voice(15))
                .foregroundStyle(Ink.pearl)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 150)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black, radius: 5)
                .padding(8)
                .contentShape(Rectangle())
                .id(seance.omens[index])
                .transition(.opacity)
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.4), value: seance.omens[index])
        .opacity(covered ? 0 : hovering ? 1 : 0.55)
        .onHover { hovering = $0; seance.heldOmen = $0 ? index : nil }
        .help("Click to call this in")
        .accessibilityHint("Adds this phrase to the prompt")
    }
}

struct RemoveButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Ink.pearl)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Ink.wine.opacity(0.9)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: The foot of the window

/// One line that says what is happening, or shows the prompt exactly as it will be sent.
struct NoticeView: View {
    @EnvironmentObject private var seance: Seance

    var body: some View {
        HStack(spacing: 14) {
            switch seance.phase {
            case .waking:
                line(seance.message ?? "Waking the engine")
            case .working(let stage):
                line(stage)
            case .missing:
                line("Ether can't find the stable-audio-3 folder it plays through.")
                PlainButton("Choose folder") { seance.chooseRoot() }
            case .stopped(let reason):
                line("The engine stopped. \(reason)")
                PlainButton("Restart engine") { seance.wake() }
            case .ready:
                if let message = seance.message {
                    line(message)
                } else if seance.heard.isEmpty {
                    line("Describe a sound below, or call in one of the drifting phrases.")
                } else {
                    Text(seance.prompt).font(Ink.label(14)).foregroundStyle(Ink.pearl.opacity(0.72))
                        .lineLimit(2).textSelection(.enabled).multilineTextAlignment(.center)
                        .help("The prompt, as the model receives it")
                    if !seance.negative.isEmpty {
                        Text("without \(seance.negative)").font(Ink.label(14)).foregroundStyle(Ink.absinthe).lineLimit(2)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36)
    }

    private func line(_ text: String) -> some View {
        Text(text).font(Ink.label(15)).foregroundStyle(Ink.pearl).lineLimit(2)
    }
}

struct SpeakView: View {
    @EnvironmentObject private var seance: Seance
    var writing: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 24) {
            TextField("", text: $seance.draft, prompt: Text("Describe a sound, then press Return")
                .foregroundColor(Ink.pearl.opacity(0.55)))
                .textFieldStyle(.plain)
                .font(Ink.voice(22))
                .foregroundStyle(Ink.pearl)
                .focused(writing)
                .onSubmit { seance.addDraft(); writing.wrappedValue = true }
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Ink.pearl.opacity(writing.wrappedValue ? 0.75 : 0.28)).frame(height: 1)
                }
                .accessibilityLabel("Describe a sound")

            PlainButton("Surprise me") { seance.surprise() }
                .help("Replace the words with a few chosen at random")

            InvokeButton()
        }
    }
}

struct InvokeButton: View {
    @EnvironmentObject private var seance: Seance
    @Local private var hovering = false

    private var title: String {
        if seance.isWorking { return "Stop" }
        if let part = seance.selection { return "Invoke \(clock(part.lowerBound)) to \(clock(part.upperBound))" }
        return "Invoke"
    }

    var body: some View {
        let able = seance.phase == .ready || seance.isWorking
        Button { seance.isWorking ? seance.stopWorking() : seance.invoke() } label: {
            Text(title)
                .font(Ink.voice(25))
                .foregroundStyle(Ink.wine)
                .padding(.horizontal, 38)
                .frame(height: 58)
                .background {
                    Ellipse().fill(RadialGradient(colors: [.white, Ink.pearl, Color(red: 0.80, green: 0.56, blue: 0.56)],
                                                  center: UnitPoint(x: 0.36, y: 0.24), startRadius: 2, endRadius: 130))
                        .shadow(color: Ink.flush.opacity(hovering ? 0.9 : 0.45), radius: hovering ? 26 : 14)
                }
                .overlay {
                    if seance.isWorking {
                        Ellipse().trim(from: 0, to: seance.progress)
                            .stroke(Ink.flush, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .animation(.easeOut(duration: 0.3), value: seance.progress)
                    }
                }
                .contentShape(Ellipse())
        }
        .buttonStyle(.plain)
        .disabled(!able)
        .opacity(able ? 1 : 0.4)
        .onHover { hovering = $0; seance.body.hover = $0; seance.body.wake() }
        .animation(.easeOut(duration: 0.25), value: hovering)
        .help(seance.isWorking ? "Stop (⌘.)" : "Make this sound (⌘Return)")
    }
}

struct PlainButton: View {
    let title: String
    let action: () -> Void
    @Local private var hovering = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(Ink.label(15))
                .foregroundStyle(Ink.pearl.opacity(hovering ? 1 : 0.82))
                .underline(true, color: Ink.pearl.opacity(hovering ? 0.8 : 0.3))
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

func clock(_ seconds: Double) -> String {
    let whole = Int(seconds)
    return seconds < 60 ? String(format: "%.1f s", seconds) : String(format: "%d:%02d", whole / 60, whole % 60)
}
