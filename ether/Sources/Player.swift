import AVFoundation
import UniformTypeIdentifiers

/// Plays the current sound. It only announces changes of course: starting, stopping and jumping.
/// Whatever follows the position in between asks for it, or animates on its own.
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    @Published private(set) var turns = 0       // goes up whenever the position jumps
    @Published var loops = UserDefaults.standard.bool(forKey: "loops") {
        didSet { audio?.numberOfLoops = loops ? -1 : 0; UserDefaults.standard.set(loops, forKey: "loops") }
    }
    var onEnd: () -> Void = {}
    private var audio: AVAudioPlayer?

    // An audio interface that has gone to sleep takes about half a second to start, and whoever
    // starts it has to wait. So silence is played first, on this queue.
    private let hardware = DispatchQueue(label: "ether.audio", qos: .userInteractive)
    private var silence: AVAudioEngine?         // only touched on that queue

    var position: Double { audio?.currentTime ?? 0 }

    func load(_ url: URL) throws {
        stop()
        audio = try AVAudioPlayer(contentsOf: url)
        audio?.delegate = self
        audio?.numberOfLoops = loops ? -1 : 0
        audio?.prepareToPlay()
        turns += 1
    }

    /// Wakes the audio hardware ahead of a sound that is on its way.
    func rouse() {
        hardware.async { [self] in
            if silence?.isRunning == true { return }
            let engine = AVAudioEngine()
            _ = engine.mainMixerNode            // connects it to the output
            try? engine.start()
            silence = engine
        }
    }

    /// Lets the hardware sleep again.
    func settle() {
        hardware.async { [self] in
            silence?.stop()
            silence = nil
        }
    }

    func play() {
        guard let audio else { return }
        rouse()
        hardware.async {
            DispatchQueue.main.async { [self] in
                guard self.audio === audio else { return }
                if audio.play() {
                    isPlaying = true
                    turns += 1
                }
                settle()
            }
        }
    }

    func pause() {
        audio?.pause()
        isPlaying = false
        turns += 1
    }

    func toggle() { isPlaying ? pause() : play() }

    func seek(_ time: Double) {
        guard let audio else { return }
        audio.currentTime = min(max(time, 0), max(audio.duration - 0.01, 0))
        turns += 1
    }

    func stop() {
        pause()
        audio = nil
    }

    func audioPlayerDidFinishPlaying(_ finished: AVAudioPlayer, successfully flag: Bool) {
        guard finished === audio else { return }
        finished.currentTime = 0
        pause()
        onEnd()
    }
}

/// Length and outline of audio files that weren't made here.
extension UTType {
    /// What can be opened as a sound. Of a film, only what can be heard is used.
    static let sounds = [UTType.audio] + ["mp4", "m4v", "mov", "3gp"].compactMap { UTType(filenameExtension: $0) }
}

enum Overview {
    /// nil if macOS can't read the file as audio.
    static func seconds(of url: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return nil }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    /// The loudest sample in each of `count` equal parts, with the highest at 1. Reads the whole file.
    static func peaks(of url: URL, count: Int = 1200) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65536) else { return nil }
        let total = Int(file.length), count = min(count, total)
        var peaks = [Float](repeating: 0, count: count), at = 0
        while at < total {
            guard (try? file.read(into: buffer)) != nil, buffer.frameLength > 0, let data = buffer.floatChannelData else { break }
            for channel in 0..<Int(buffer.format.channelCount) {
                for i in 0..<Int(buffer.frameLength) {
                    let bin = min((at + i) * count / total, count - 1)
                    peaks[bin] = max(peaks[bin], abs(data[channel][i]))
                }
            }
            at += Int(buffer.frameLength)
        }
        let top = max(peaks.max() ?? 0, 1e-6)
        return peaks.map { $0 / top }
    }
}
