import Foundation

/// Runs engine.py and speaks its JSON-lines protocol. Callbacks arrive on the main thread.
final class Engine {
    var onEvent: ([String: Any]) -> Void = { _ in }
    var onExit: (String) -> Void = { _ in }

    private var process: Process?
    private var input: FileHandle?
    private var pending = Data()
    private var log = Data()

    static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Ether", isDirectory: true)

    /// Where sounds are saved: the folder above, unless another one was chosen in Options.
    static var library: URL {
        get { UserDefaults.standard.string(forKey: "library").map { URL(fileURLWithPath: $0, isDirectory: true) } ?? home }
        set { UserDefaults.standard.set(newValue.path == home.path ? nil : newValue.path, forKey: "library") }
    }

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

    /// One of the scripts in the ether folder, ready to run.
    static func script(_ name: String, _ arguments: [String], root: URL) -> Process {
        let process = Process()
        process.executableURL = python(in: root)
        process.arguments = [root.appendingPathComponent("ether/\(name)").path, root.path] + arguments
        process.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")   // for ffmpeg
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        process.environment = env
        process.qualityOfService = .userInitiated
        return process
    }

    /// For the memory meter.
    var pid: pid_t? { process?.processIdentifier }

    func start(root: URL) throws {
        let process = Engine.script("engine.py", [], root: root)
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr

        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async {
                if let self, self.process === process { self.receive(data) }
            }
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
    /// Stopping it on purpose is not reported to onExit.
    func stop() {
        let ending = process
        process = nil
        input = nil
        ending?.terminate()
    }

    func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        try? input?.write(contentsOf: data + Data("\n".utf8))
    }

    private func receive(_ data: Data) {
        for event in Engine.events(adding: data, to: &pending) { onEvent(event) }
    }

    /// The complete JSON lines so far. What is left of the last one stays in `pending`.
    static func events(adding data: Data, to pending: inout Data) -> [[String: Any]] {
        pending.append(data)
        var events: [[String: Any]] = []
        while let newline = pending.firstIndex(of: 10) {
            let line = pending[pending.startIndex..<newline]
            pending = Data(pending[pending.index(after: newline)...])
            if let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { events.append(event) }
        }
        return events
    }
}
