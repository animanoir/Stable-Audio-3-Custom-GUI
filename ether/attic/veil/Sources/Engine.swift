import Foundation

/// Runs engine.py and speaks its JSON-lines protocol. Callbacks arrive on the main thread.
final class Engine {
    var onEvent: ([String: Any]) -> Void = { _ in }
    var onExit: (String) -> Void = { _ in }

    private var process: Process?
    private var input: FileHandle?
    private var pending = Data()
    private var log = Data()

    static let library = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Music/Ether", isDirectory: true)

    /// The stable-audio-3 folder: next to the app, chosen by the user, or where it was built.
    static func findRoot() -> URL? {
        let beside = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        let chosen = UserDefaults.standard.string(forKey: "root").map { URL(fileURLWithPath: $0) }
        let built = (Bundle.main.object(forInfoDictionaryKey: "SA3Root") as? String).map { URL(fileURLWithPath: $0) }
        return [beside, chosen, built].compactMap { $0 }.first(where: isRoot)
    }

    static func isRoot(_ url: URL) -> Bool {
        let files = FileManager.default
        return files.fileExists(atPath: url.appendingPathComponent("ether/engine.py").path)
            && files.isExecutableFile(atPath: python(in: url).path)
    }

    private static func python(in root: URL) -> URL {
        root.appendingPathComponent("optimized/mlx/.venv/bin/python")
    }

    func start(root: URL) throws {
        let process = Process(), stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.executableURL = Engine.python(in: root)
        process.arguments = [root.appendingPathComponent("ether/engine.py").path, root.path, Engine.library.path]
        process.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")   // for ffmpeg
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        process.environment = env
        process.qualityOfService = .userInitiated
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr

        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.receive(data) }
        }
        stderr.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.log = (self.log + data).suffix(4000)
            }
        }
        process.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async {
                guard let self, self.process === ended else { return }
                self.process = nil
                self.input = nil
                let lines = String(decoding: self.log, as: UTF8.self).split(separator: "\n")
                self.onExit(lines.last.map(String.init) ?? "")
            }
        }
        pending = Data()
        log = Data()
        try process.run()
        self.process = process
        input = stdin.fileHandleForWriting
    }

    /// The engine ends by itself when its input closes, except while macOS is still holding it back.
    func stop() { process?.terminate() }

    func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        try? input?.write(contentsOf: data + Data("\n".utf8))
    }

    private func receive(_ data: Data) {
        pending.append(data)
        while let newline = pending.firstIndex(of: 10) {
            let line = pending[pending.startIndex..<newline]
            pending = Data(pending[pending.index(after: newline)...])
            if let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { onEvent(event) }
        }
    }
}
