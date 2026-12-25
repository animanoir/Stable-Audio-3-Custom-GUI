import MetalKit
import SwiftUI

/// What the figure is feeling. Written by the interface, read by the renderer every frame,
/// so none of it goes through SwiftUI's update cycle. Call `wake` after changing anything.
final class BodyState {
    var centre = CGPoint.zero                       // points, origin top left
    var radius: CGFloat = 200                       // points
    var veil = CGSize(width: 1, height: 1)          // points, half its width and height
    var pointer = CGPoint.zero                      // points
    var hover = false
    var held = false                                // a word is being dragged
    var forming = false
    var noise: Float = 0
    var field = [Float](repeating: 0.5, count: 64)  // loudness through the sound
    var figure = Figure(seed: 0, words: "")
    var words: [Word] = []
    var length: Float = 0.5                         // 0 for the shortest sound, 1 for the longest
    var steps: Float = 8
    var bands: () -> SIMD3<Float> = { .zero }
    var playhead: () -> Float? = { nil }            // 0 to 1, nil unless a sound is playing

    fileprivate(set) var touched = CACurrentMediaTime()
    fileprivate var resume: () -> Void = {}

    func wake() {
        touched = CACurrentMediaTime()
        resume()
    }
}

struct BodyView: NSViewRepresentable {
    let state: BodyState
    let reduceMotion: Bool

    func makeCoordinator() -> Renderer { Renderer(state: state) }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.painter?.device)
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.autoResizeDrawable = false
        context.coordinator.attach(view)
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        context.coordinator.reduceMotion = reduceMotion
    }

    /// Eases the figure towards its state, and stops drawing altogether once nothing moves.
    final class Renderer: NSObject, MTKViewDelegate {
        let painter: Painter?
        var reduceMotion = false
        private let state: BodyState
        private var now = Uniforms()
        private var field = [Float](repeating: 0.5, count: 64)
        private var words: [Word] = []
        private var facing = SIMD2<Float>.zero
        private var last = CACurrentMediaTime()
        private var pace: Float = 1         // how fast its time runs: 0 when it rests
        private var stillness = 0           // frames drawn since it came to rest
        private var begun = false
        private var watch: Any?

        init(state: BodyState) {
            self.state = state
            do {
                guard let url = Bundle.main.url(forResource: "Body", withExtension: "metal") else { throw CocoaError(.fileNoSuchFile) }
                painter = try Painter(source: String(contentsOf: url, encoding: .utf8))
            } catch {
                painter = nil
                NSLog("Ether: the figure could not be drawn: \(error)")
            }
        }

        deinit { if let watch { NotificationCenter.default.removeObserver(watch) } }

        func attach(_ view: MTKView) {
            state.resume = { [weak view] in if view?.isPaused == true { view?.isPaused = false } }
            watch = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                           object: nil, queue: .main) { [weak self, weak view] note in
                if note.object as? NSWindow === view?.window { self?.state.wake() }
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let painter, view.window?.occlusionState.contains(.visible) == true else {
                view.isPaused = true        // hidden: the window's return wakes it
                return
            }
            let time = CACurrentMediaTime(), dt = Float(min(time - last, 0.1))
            last = time
            func ease(_ value: inout Float, to target: Float, _ speed: Float) { value += (target - value) * (1 - exp(-speed * dt)) }
            func ease(_ value: inout SIMD4<Float>, to target: SIMD4<Float>, _ speed: Float) { value += (target - value) * (1 - exp(-speed * dt)) }

            let playhead = state.playhead(), quiet = time - state.touched
            let awake = state.forming || playhead != nil || state.held || quiet < (NSApp.isActive ? 20 : 4)
            ease(&pace, to: awake ? 1 : 0, awake ? 4 : 1.1)
            stillness = awake || pace > 0.012 ? 0 : stillness + 1
            if stillness > 40 {
                view.isPaused = true
                return
            }
            // While a sound forms the GPU belongs to the model.
            let rate = state.forming ? 30 : playhead != nil || quiet < 1.5 ? 60 : 30
            if view.preferredFramesPerSecond != rate { view.preferredFramesPerSecond = rate }

            let area = view.bounds.width * view.bounds.height
            guard area > 1 else { return }
            let detail = min(view.window?.backingScaleFactor ?? 2, (7_000_000 / area).squareRoot())
            let size = CGSize(width: (view.bounds.width * detail).rounded(), height: (view.bounds.height * detail).rounded())
            if view.drawableSize != size { view.drawableSize = size }

            // A new sound's figure grows out of the last one.
            let figure = state.figure, morph: Float = begun ? (state.forming ? 2.6 : 1.5) : 1e6
            ease(&now.shape, to: figure.shape, morph)
            ease(&now.sweep, to: figure.sweep, morph)
            ease(&now.bend, to: figure.bend, morph)
            facing += (figure.facing - facing) * (1 - exp(-min(morph, 60) * dt))
            ease(&now.depth, to: 0.34 + 1.16 * state.length, begun ? 5 : 1e6)
            ease(&now.grain, to: 0.0012 + 0.032 * exp(-(state.steps - 2) / 3.2), begun ? 5 : 1e6)
            for i in field.indices { ease(&field[i], to: state.field[i], begun ? 4 : 1e6) }
            begun = true

            let loud = playhead == nil ? .zero : state.bands(), calm: Float = reduceMotion ? 0.3 : 1
            ease(&now.bands.x, to: loud.x * calm, loud.x > now.bands.x ? 24 : 6)
            ease(&now.bands.y, to: loud.y * calm, loud.y > now.bands.y ? 24 : 7)
            ease(&now.bands.z, to: loud.z * calm * calm, loud.z > now.bands.z ? 30 : 9)
            ease(&now.forming, to: state.forming ? 1 : 0, state.forming ? 7 : 1.6)
            ease(&now.noise, to: state.noise, 5)
            ease(&now.hover, to: state.hover ? 1 : 0, 6)
            ease(&now.held, to: state.held ? 1 : 0, 8)
            ease(&now.playing, to: playhead == nil ? 0 : 1, 5)
            if let playhead { now.playhead = playhead }

            // Words glide to where they are put, and new ones start without any pull.
            if words.count != state.words.count { words = state.words.map { Word(place: $0.place, half: $0.half) } }
            let glide = 1 - exp(-9 * dt)
            for i in words.indices {
                let aim = state.words[i]
                words[i].place += (aim.place - words[i].place) * glide
                words[i].half += (aim.half - words[i].half) * glide
                words[i].stream += (aim.stream - words[i].stream) * glide * 0.5
                words[i].pull += (aim.pull - words[i].pull) * glide * 0.5
            }

            now.time += dt * pace * (reduceMotion ? 0.1 : 1)
            let t = now.time
            let yaw = facing.x + 0.26 * sin(t * 0.13), pitch = facing.y + 0.13 * sin(t * 0.097 + 1)
            now.turn = SIMD4(cos(yaw), sin(yaw), cos(pitch), sin(pitch))
            let moment = Figure.spine(now.playhead, depth: now.depth, bend: now.bend)
            let near = now.turn.w * moment.y + now.turn.z * (now.turn.x * moment.z - now.turn.y * moment.x)
            now.focus = near * now.playing * 1.12 / (0.58 + 0.56 * now.depth)

            let radius = Float(max(state.radius, 1)), scale = Float(detail)
            now.size = SIMD2(Float(size.width), Float(size.height))
            now.centre = SIMD2(Float(state.centre.x), Float(state.centre.y)) * scale
            now.radius = radius * scale
            now.edge = SIMD2(Float(state.veil.width), Float(state.veil.height)) / radius
            let pointer = SIMD2(Float(state.pointer.x - state.centre.x), Float(state.centre.y - state.pointer.y)) / radius
            let moved = simd_length(pointer - now.pointer)
            now.pointer += (pointer - now.pointer) * (1 - exp(-7 * dt))
            ease(&now.touch, to: reduceMotion ? 0 : min(moved * 5, 1), moved * 5 > now.touch ? 7 : 1.8)

            // Average fewer frames while it moves with the sound, and more and more as it comes to rest.
            let blur: Float = playhead != nil ? 0.10 : 0.24
            now.keep = stillness > 0 ? 1 - 1 / Float(stillness + 10) : exp(-dt / blur)
            now.linger = exp(-dt / 2.2)

            // Built last, so that waiting for a drawable holds nothing up.
            guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
            var moving = now
            let wander = SIMD4(sin(t * 0.11), sin(t * 0.083 + 2), sin(t * 0.071 + 4), sin(t * 0.097 + 1))
            moving.shape += 0.045 * wander
            painter.paint(moving, field: field, words: words, pass: pass) { $0.present(drawable) }
        }
    }
}
