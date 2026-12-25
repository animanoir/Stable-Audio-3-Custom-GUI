import CoreGraphics
import Foundation
import simd

/// The shape a sound takes: a strange attractor whose four numbers are drawn from the sound's
/// words and seed. The same sound always has the same figure, and no two are alike.
struct Figure: Equatable {
    var shape = SIMD4<Float>(-1.7, 1.8, -1.9, -0.4)
    var sweep = SIMD4<Float>(0.30, -0.25, 0.35, 0.45)
    var bend = SIMD4<Float>(0, 0.8, 0.30, 0.20)
    var facing = SIMD2<Float>(0.95, 0.18)      // yaw and pitch it is first seen from

    init(seed: Int, words: String) {
        var chance = Chance(state: 0xcbf2_9ce4_8422_2325)
        for byte in "\(seed)|\(words)".utf8 { chance.state = (chance.state ^ UInt64(byte)) &* 0x100_0000_01b3 }
        func pick(_ low: Float, _ high: Float) -> Float { low + (high - low) * Float(chance.next() >> 40) / Float(1 << 24) }
        func side() -> Float { chance.next() & 1 == 0 ? 1 : -1 }

        bend = SIMD4(pick(-1.6, 1.6), pick(-3.1, 3.1), pick(0.16, 0.46), pick(0.12, 0.40))
        facing = SIMD2(side() * pick(0.72, 1.18), pick(-0.30, 0.42))

        // Most numbers give a handful of dots or an even fog. Keep drawing until one gives folds.
        for _ in 0..<160 {
            let shape = SIMD4(side() * pick(1.25, 2.15), side() * pick(1.25, 2.15), side() * pick(0.35, 1.9), side() * pick(0.35, 1.9))
            let sweep = SIMD4(side() * pick(0.10, 0.34), side() * pick(0.10, 0.34), side() * pick(0.15, 0.55), side() * pick(0.15, 0.55))
            if [Float(-0.8), 0, 0.8].allSatisfy({ Figure.folds(shape + sweep * $0) }) {
                self.shape = shape
                self.sweep = sweep
                return
            }
        }
    }

    static func step(_ g: SIMD2<Float>, _ q: SIMD4<Float>) -> SIMD2<Float> {
        SIMD2(sin(q.x * g.y) + q.z * cos(q.x * g.x), sin(q.y * g.x) + q.w * cos(q.y * g.y))
    }

    /// True if the grains spread into sheets: neither a few points nor a filled square.
    private static func folds(_ q: SIMD4<Float>) -> Bool {
        var g = SIMD2<Float>(0.1, 0.2), touched = Set<Int>()
        for i in 0..<1400 {
            g = step(g, q)
            if i < 60 { continue }
            let cell = (g / (1 + abs(SIMD2(q.z, q.w))) + 1) * 15.99
            touched.insert(Int(cell.y) * 32 + Int(cell.x))
        }
        return touched.count > 210 && touched.count < 640
    }

    /// The line the slices hang on, `s` from 0 to 1. Must match `spine` in Body.metal.
    static func spine(_ s: Float, depth: Float, bend: SIMD4<Float>) -> SIMD3<Float> {
        let a = (s - 0.5) * 2
        return depth * SIMD3(bend.z * sin(a * 1.9 + bend.x), bend.w * sin(a * 2.7 + bend.y), a)
    }

    // MARK: Sigils

    /// The figure drawn small, as a stencil, for the shelf of past sounds. The same steps as
    /// the `dust` kernel, for a sound of middling length seen from the front.
    func sigil(side: Int, field: [Float]) -> CGImage? {
        let grains = side * side * 9, scale = Float(side) * 0.36, depth: Float = 0.8
        let yaw = SIMD2(cos(facing.x), sin(facing.x)), pitch = SIMD2(cos(facing.y), sin(facing.y))
        var light = [Float](repeating: 0, count: side * side)
        var g = SIMD2<Float>(0.1, 0.2)
        for i in 0..<grains {
            let s = Float(i) / Float(grains), q = shape + sweep * (s * 2 - 1) * 0.87
            g = Figure.step(g, q)
            let ends = min(s / 0.16, (1 - s) / 0.14, 1), loud = field.isEmpty ? 0.5 : field[Int(s * Float(field.count))]
            var p = SIMD3(g / (1 + abs(SIMD2(q.z, q.w))) * (0.60 + 0.44 * loud) * (0.45 + 0.55 * ends), 0)
            p += Figure.spine(s, depth: depth, bend: bend)
            p = SIMD3(yaw.x * p.x + yaw.y * p.z, p.y, yaw.x * p.z - yaw.y * p.x)
            p = SIMD3(p.x, pitch.x * p.y - pitch.y * p.z, pitch.y * p.y + pitch.x * p.z)
            let near = scale * 3.4 / (3.4 - p.z)
            let x = Int(Float(side) / 2 + p.x * near), y = Int(Float(side) / 2 - p.y * near)
            if x >= 0, x < side, y >= 0, y < side { light[y * side + x] += ends }
        }
        var pixels = light.flatMap { light -> [UInt8] in
            let alpha = UInt8(pow(1 - exp(-0.052 * light), 1.15) * 255)
            return [alpha, alpha, alpha, alpha]
        }
        return pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }

    private struct Chance {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return z ^ (z >> 31)
        }
    }
}
