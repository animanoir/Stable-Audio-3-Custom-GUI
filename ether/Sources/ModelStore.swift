import Foundation

/// Which models are installed, and getting new ones. The work is done by downloads.py.
final class ModelStore: ObservableObject {
    struct Item: Identifiable {
        let name: String
        let installed: Bool
        let missing, outdated, size: Double     // bytes: to install, to update, in all
        let published: Date?
        var id: String { name }
    }

    enum Work: Equatable { case checking, fetching(String) }

    @Published private(set) var items: [Item] = []
    @Published private(set) var checked: Date?
    @Published private(set) var work: Work?
    @Published private(set) var done = 0.0
    @Published private(set) var total = 0.0
    @Published private(set) var speed = 0.0     // bytes per second
    @Published private(set) var problem: String?
    var root: URL?
    var onInstall: () -> Void = {}

    private var process: Process?
    private var pending = Data()
    private var clocked: (time: Date, done: Double)?

    private static let titles = [
        "medium": "Medium", "sm-music": "Small Music", "sm-sfx": "Small SFX",
        "medium-base": "Medium Base", "sm-music-base": "Small Music Base", "sm-sfx-base": "Small SFX Base",
    ]
    static let names = ["medium", "sm-music", "sm-sfx", "medium-base", "sm-music-base", "sm-sfx-base"]
    static func title(_ name: String) -> String { titles[name] ?? name }

    func list() { run(["list"], as: nil) }
    func check() { run(["check"], as: .checking) }
    func fetch(_ name: String) { run(["fetch", name], as: .fetching(name)) }

    /// What has arrived of a download is kept, and the next one carries on from there.
    func cancel() {
        let ending = process
        process = nil
        work = nil
        ending?.terminate()
    }

    private func run(_ arguments: [String], as kind: Work?) {
        guard let root, work == nil else { return }
        let process = Engine.script("downloads.py", arguments, root: root), output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async {
                guard let self, self.process === process else { return }
                if data.isEmpty { self.ended() } else { self.receive(data) }
            }
        }
        (work, problem, pending, done, total, speed, clocked) = (kind, nil, Data(), 0, 0, 0, nil)
        self.process = process
        do { try process.run() } catch {
            problem = error.localizedDescription
            ended()
        }
    }

    private func ended() {
        process = nil
        work = nil
    }

    private func receive(_ data: Data) {
        for event in Engine.events(adding: data, to: &pending) {
            switch event["event"] as? String {
            case "models":
                items = (event["models"] as? [[String: Any]] ?? []).map { item in
                    func number(_ key: String) -> Double { (item[key] as? NSNumber)?.doubleValue ?? 0 }
                    return Item(name: item["name"] as? String ?? "", installed: item["installed"] as? Bool ?? false,
                                missing: number("missing"), outdated: number("outdated"), size: number("size"),
                                published: (item["date"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
                }
                if let time = event["checked"] as? Double { checked = Date(timeIntervalSince1970: time) }
            case "progress":
                done = (event["done"] as? NSNumber)?.doubleValue ?? 0
                total = (event["total"] as? NSNumber)?.doubleValue ?? 0
                measure()
            case "fetched":
                onInstall()
            case "error":
                problem = event["message"] as? String
            default:
                break
            }
        }
    }

    private func measure() {
        guard let last = clocked else { clocked = (.now, done); return }
        let time = Date.now.timeIntervalSince(last.time)
        guard time > 1 else { return }
        let now = (done - last.done) / time
        speed = speed == 0 ? now : speed * 0.7 + now * 0.3
        clocked = (.now, done)
    }
}
