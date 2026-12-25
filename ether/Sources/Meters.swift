import AppKit
import IOKit
import SwiftUI

/// How busy the machine is: all processor cores, the graphics chip, and the memory Ether uses.
struct Meters: NSViewRepresentable {
    let studio: Studio
    let rate: Int                       // measurements a second

    func makeNSView(context: Context) -> MeterView { MeterView(studio) }
    func updateNSView(_ view: MeterView, context: Context) { (view.theme, view.rate) = (context.environment.theme, rate) }
    func sizeThatFits(_ size: ProposedViewSize, nsView: MeterView, context: Context) -> CGSize? { MeterView.size }
}

/// The frames and names are drawn once. A measurement only changes a few small layers, so that even
/// sixty of them a second take little work.
final class MeterView: NSView {
    static let size = CGSize(width: 566, height: 30)
    private let studio: Studio
    private var processor: [Double] = [], graphics: [Double] = [], memory = 0.0
    private var ticks: (busy: Double, all: Double)?
    private var timer: Timer?
    private let bars = 56, cells = 28
    private let processorBars = CAShapeLayer(), graphicsBars = CAShapeLayer(), memoryCells = CAShapeLayer()
    private let processorText = CATextLayer(), graphicsText = CATextLayer(), memoryText = CATextLayer()
    var rate = 0 { didSet { if rate != oldValue { begin() } } }
    var theme = Theme.aqua { didSet { if theme.id != oldValue.id { dress() } } }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { MeterView.size }

    init(_ studio: Studio) {
        self.studio = studio
        super.init(frame: NSRect(origin: .zero, size: MeterView.size))
        wantsLayer = true
        for (shape, box) in [(processorBars, box(0)), (graphicsBars, box(1)), (memoryCells, box(2))] {
            shape.frame = box
            layer?.addSublayer(shape)
        }
        for (text, x) in [(processorText, 0), (graphicsText, 196), (memoryText, 392)] {
            text.frame = CGRect(x: x, y: 15, width: 56, height: 14)
            text.fontSize = 10
            text.shadowRadius = 0
            text.shadowOffset = CGSize(width: 0, height: 1)
            text.actions = ["contents": NSNull()]           // new text replaces the old at once, without a fade
            layer?.addSublayer(text)
        }
        dress()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Load of this Mac")
    }

    required init?(coder: NSCoder) { nil }

    private func dress() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for shape in [processorBars, graphicsBars, memoryCells] { shape.fillColor = theme.bars.cg }
        let etch = NSColor(theme.etch)
        for text in [processorText, graphicsText, memoryText] {
            text.font = theme.nsFont(10, bold: true)
            text.foregroundColor = theme.ink(.label).cg
            text.shadowColor = etch.withAlphaComponent(1).cgColor
            text.shadowOpacity = Float(etch.alphaComponent)
        }
        CATransaction.commit()
        needsDisplay = true
    }

    /// Where the graphs are: processor, graphics, memory.
    private func box(_ i: Int) -> NSRect {
        i < 2 ? NSRect(x: CGFloat(i) * 196 + 36, y: 3, width: CGFloat(bars) * 2.5 + 4, height: 24) : NSRect(x: 450, y: 3, width: CGFloat(cells) * 4 + 4, height: 24)
    }

    override func viewDidMoveToWindow() { begin() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for layer in [processorText, graphicsText, memoryText, processorBars, graphicsBars, memoryCells] { layer.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    /// Starts over: bars that stand for different times don't belong in one graph.
    private func begin() {
        timer?.invalidate()
        (processor, graphics, ticks) = ([], [], nil)
        guard window != nil, rate > 0 else { return }
        measure()
        let timer = Timer(timeInterval: 1 / Double(rate), repeats: true) { [weak self] _ in
            guard let self, self.window?.occlusionState.contains(.visible) == true else { return }
            self.measure()
        }
        timer.tolerance = 0.1 / Double(rate)
        RunLoop.main.add(timer, forMode: .common)           // also while a menu is open
        self.timer = timer
    }

    private func measure() {
        if let now = MeterView.processorTicks() {
            if let last = ticks, now.all > last.all { processor.append((now.busy - last.busy) / (now.all - last.all)) }
            ticks = now
        }
        graphics.append(MeterView.graphicsLoad() ?? 0)
        processor = processor.suffix(max(bars, rate))
        graphics = graphics.suffix(max(bars, rate))
        memory = MeterView.footprint(getpid()) + (studio.enginePID.map(MeterView.footprint) ?? 0)
        processorBars.path = history(processor)
        graphicsBars.path = history(graphics)
        show(percent(processor), in: processorText)
        show(percent(graphics), in: graphicsText)
        if show(gigabytes(memory), in: memoryText) { memoryCells.path = share(memory / Double(ProcessInfo.processInfo.physicalMemory)) }
    }

    @discardableResult private func show(_ string: String, in text: CATextLayer) -> Bool {
        guard text.string as? String != string else { return false }
        text.string = string
        return true
    }

    override func accessibilityValue() -> Any? { "Processor \(percent(processor)), graphics \(percent(graphics)), memory \(gigabytes(memory))" }

    /// The mean of the last second, so that it can be read however often it is measured.
    private func percent(_ values: [Double]) -> String {
        let last = values.suffix(rate)
        return "\(Int((last.reduce(0, +) / Double(max(last.count, 1)) * 100).rounded()))%"
    }

    private func gigabytes(_ bytes: Double) -> String { String(format: "%.1f GB", bytes / 1_073_741_824) }

    /// A bar for every measurement, the last one on the right.
    private func history(_ values: [Double]) -> CGPath {
        let path = CGMutablePath(), area = CGRect(origin: .zero, size: box(0).size).insetBy(dx: 2, dy: 2)
        for (i, value) in values.suffix(bars).reversed().enumerated() {
            let height = max(CGFloat(min(value, 1)) * area.height, 0.5)
            path.addRect(CGRect(x: area.maxX - CGFloat(i + 1) * 2.5, y: area.maxY - height, width: 2, height: height))
        }
        return path
    }

    private func share(_ part: Double) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<min(Int((part * Double(cells)).rounded(.up)), cells) { path.addRect(cell(i)) }
        return path
    }

    private func cell(_ i: Int) -> CGRect { CGRect(x: 3 + CGFloat(i) * 4, y: 4, width: 3, height: 16) }

    /// What never changes.
    override func draw(_ dirtyRect: NSRect) {
        let glow = NSShadow()
        glow.shadowColor = NSColor(theme.etch)
        glow.shadowOffset = NSSize(width: 0, height: -1)
        for (name, x) in [("CPU", 0.0), ("GPU", 196), ("Memory", 392)] {
            NSAttributedString(string: name, attributes: [.font: theme.nsFont(10), .foregroundColor: NSColor(theme.ink(.label)), .shadow: glow]).draw(at: NSPoint(x: x, y: 1))
        }
        for i in 0..<2 { theme.paint(.graph, box(i), ControlState()) }
        theme.paint(.cells((0..<cells).map { cell($0).offsetBy(dx: box(2).minX, dy: box(2).minY) }), box(2), ControlState())
    }

    // MARK: Measuring

    /// Core by core. The total that host_statistics gives is only renewed a few times a second.
    private static func processorTicks() -> (busy: Double, all: Double)? {
        var cores: natural_t = 0, info: processor_info_array_t?, count: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) == KERN_SUCCESS, let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(count) * MemoryLayout<integer_t>.stride)) }
        var busy = 0.0, idle = 0.0
        for core in 0..<Int(cores) {
            func ticks(_ state: Int32) -> Double { Double(UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)])) }
            busy += ticks(CPU_STATE_USER) + ticks(CPU_STATE_SYSTEM) + ticks(CPU_STATE_NICE)
            idle += ticks(CPU_STATE_IDLE)
        }
        return (busy, busy + idle)
    }

    private static let host = mach_host_self()

    private static let chips: [io_object_t] = {
        var found: io_iterator_t = 0, chips: [io_object_t] = []
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &found) == KERN_SUCCESS else { return [] }
        while case let chip = IOIteratorNext(found), chip != 0 { chips.append(chip) }
        IOObjectRelease(found)
        return chips
    }()

    private static func graphicsLoad() -> Double? {
        chips.compactMap { chip in
            let numbers = IORegistryEntryCreateCFProperty(chip, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSDictionary
            return (numbers?["Device Utilization %"] as? Double).map { $0 / 100 }
        }.max()
    }

    private static func footprint(_ pid: pid_t) -> Double {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? Double(usage.ri_phys_footprint) : 0
    }
}
