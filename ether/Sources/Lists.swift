import AppKit
import SwiftUI

/// A table with the striped background of the time, also below its last row.
class StripedTable: NSTableView {
    var onDelete: () -> Void = {}
    var onOpen: () -> Void = {}
    var stripesBelow = true
    var theme = Theme.aqua { didSet { if theme.id != oldValue.id { dress() } } }
    private(set) var pressedOn = -1         // the row that was selected before the mouse was pressed

    /// The rows that are there already. The ones that are made later ask the table.
    private func dress() {
        backgroundColor = NSColor(theme.field)
        (enclosingScrollView?.verticalScroller as? Scroller)?.theme = theme
        enumerateAvailableRowViews { row, _ in
            (row as? StripedRow)?.theme = self.theme
            (row.view(atColumn: 0) as? SoundCell)?.theme = self.theme
        }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        pressedOn = selectedRowIndexes.count == 1 ? selectedRow : -1
        super.mouseDown(with: event)
    }

    static func make(_ kind: StripedTable = StripedTable(), rowHeight: CGFloat) -> (NSScrollView, StripedTable) {
        let column = NSTableColumn(identifier: .init("main"))
        column.resizingMask = .autoresizingMask
        kind.addTableColumn(column)
        kind.headerView = nil
        kind.style = .plain
        kind.rowHeight = rowHeight
        kind.intercellSpacing = .zero
        kind.backgroundColor = .white
        kind.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        kind.focusRingType = .none
        kind.allowsColumnReordering = false
        kind.setDraggingSourceOperationMask(.copy, forLocal: false)
        let scroll = NSScrollView()
        scroll.documentView = kind
        scroll.scrollerStyle = .legacy
        scroll.verticalScroller = Scroller()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        return (scroll, kind)
    }

    override func drawBackground(inClipRect clip: NSRect) {
        NSColor(theme.field).setFill()
        clip.fill()
        guard stripesBelow else { return }
        NSColor(theme.stripe).setFill()
        for row in Int(clip.minY / rowHeight)...Int(clip.maxY / rowHeight) where row % 2 == 1 {
            NSRect(x: clip.minX, y: CGFloat(row) * rowHeight, width: clip.width, height: rowHeight).intersection(clip).fill()
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 51, 117: onDelete()
        case 36, 76: onOpen()
        default: super.keyDown(with: event)
        }
    }
}

final class StripedRow: NSTableRowView {
    var theme: Theme { didSet { needsDisplay = true } }
    private let tinted: Bool

    init(_ row: Int, in table: NSTableView) {
        tinted = row % 2 == 1
        theme = (table as? StripedTable)?.theme ?? .aqua
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func drawBackground(in dirtyRect: NSRect) {
        NSColor(tinted ? theme.stripe : theme.field).setFill()
        dirtyRect.fill()
    }

    override func drawSelection(in dirtyRect: NSRect) { theme.paint(.selection, bounds, ControlState(isOn: isEmphasized)) }

    override var interiorBackgroundStyle: NSView.BackgroundStyle { isSelected && isEmphasized ? .emphasized : .normal }
}

/// One line of a list: an optional number, a small picture of the wave, a name and a detail.
class SoundCell: NSTableCellView {
    var number: String? { didSet { needsDisplay = true } }
    var name = "" { didSet { needsDisplay = true } }
    var detail = "" { didSet { needsDisplay = true } }
    var peaks: [Float]? { didSet { needsDisplay = true } }
    var isEmptySlot = false { didSet { needsDisplay = true } }
    var trailing: CGFloat = 8               // room kept free on the right
    var detailTrailing: CGFloat = 8         // the same for the second line, if it needs more
    var theme = Theme.aqua { didSet { if theme.id != oldValue.id { needsDisplay = true } } }
    override var isFlipped: Bool { true }
    override var backgroundStyle: NSView.BackgroundStyle { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let isSelected = backgroundStyle == .emphasized
        func ink(_ strength: Double) -> Ink { isSelected ? .selected(strength) : .text(strength) }
        var x: CGFloat = 8
        if let number {
            draw(number, 12, bold: true, ink(isEmptySlot ? 0.28 : 0.75), at: x, y: bounds.midY - 8, width: 16)
            x += 18
        }
        if isEmptySlot {
            draw(name, 11, ink(0.6), at: x, y: bounds.midY - 15, width: bounds.width - x - trailing)
            draw(detail, 10, ink(0.45), at: x, y: bounds.midY + 1, width: bounds.width - x - trailing)
            return
        }
        let height = min(bounds.height - 12, 30).rounded(), tile = NSRect(x: x, y: (bounds.midY - height / 2).rounded(), width: 46, height: height)
        picture(peaks ?? [], in: tile)
        x = tile.maxX + 8
        let width = bounds.width - x - trailing
        draw(name, 11, ink(1), at: x, y: bounds.midY - 15, width: width)
        draw(detail, 10, ink(isSelected ? 0.85 : 0.6), at: x, y: bounds.midY + 1, width: min(width, bounds.width - x - detailTrailing))
    }

    private func draw(_ text: String, _ size: CGFloat, bold: Bool = false, _ ink: Ink, at x: CGFloat, y: CGFloat, width: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: text, attributes: [.font: theme.nsFont(size, bold: bold), .foregroundColor: NSColor(theme.ink(ink)), .paragraphStyle: style])
            .draw(with: NSRect(x: x, y: y, width: max(width, 1), height: 15), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    /// The wave on a small display.
    private func picture(_ peaks: [Float], in tile: NSRect) {
        theme.paint(.tile, tile, ControlState())
        guard !peaks.isEmpty else { return }
        NSColor(theme.ink(.display(1))).setFill()
        let columns = Int(tile.width) - 6
        for i in 0..<columns {
            let from = i * peaks.count / columns, to = max((i + 1) * peaks.count / columns, from + 1)
            let height = max(CGFloat(peaks[from..<min(to, peaks.count)].max() ?? 0) * (tile.height - 6), 1)
            NSRect(x: tile.minX + 3 + CGFloat(i), y: tile.midY - height / 2, width: 1, height: height).fill()
        }
    }
}

/// The sounds made so far, newest first. One click plays, and rows can be dragged to the sources, to
/// Finder or into any music program.
struct SoundList: NSViewRepresentable {
    let sounds: [Sound]
    let current: String?
    let favorites: Set<String>
    let isNarrowed: Bool            // these aren't all of them
    let studio: Studio

    func makeCoordinator() -> Coordinator { Coordinator(studio) }

    func makeNSView(context: Context) -> NSScrollView {
        let (scroll, table) = StripedTable.make(rowHeight: 38)
        let coordinator = context.coordinator
        coordinator.table = table
        table.allowsMultipleSelection = true
        table.dataSource = coordinator
        table.delegate = coordinator
        table.target = coordinator
        table.action = #selector(Coordinator.clicked)
        table.onDelete = { [weak coordinator] in coordinator?.trash() }
        table.onOpen = { [weak coordinator] in coordinator?.play() }
        table.setAccessibilityLabel("Sounds")
        let menu = NSMenu()
        menu.delegate = coordinator
        table.menu = menu
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.table?.theme = context.environment.theme
        context.coordinator.show(self)
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        let studio: Studio
        weak var table: StripedTable?
        private var sounds: [Sound] = []
        private var current: String?
        private var favorites: Set<String> = []
        private var isNarrowed = false
        private var quiet = false           // the selection is changing by itself

        init(_ studio: Studio) { self.studio = studio }

        func show(_ list: SoundList) {
            if list.favorites != favorites {
                favorites = list.favorites
                table?.enumerateAvailableRowViews { row, i in
                    if sounds.indices.contains(i) { (row.view(atColumn: 0) as? LibraryCell)?.isFavorite = favorites.contains(sounds[i].file) }
                }
            }
            let sounds = list.sounds, current = list.current
            guard let table, sounds.map(\.id) != self.sounds.map(\.id) || current != self.current else { return }
            quiet = true
            defer { quiet = false }
            let chosen = Set(table.selectedRowIndexes.compactMap { self.sounds.indices.contains($0) ? self.sounds[$0].id : nil })
            let changed = sounds.map(\.id) != self.sounds.map(\.id), moved = current != self.current
            (self.sounds, self.current) = (sounds, current)
            if changed { table.reloadData() }
            let wanted = moved || chosen.isEmpty ? Set([current].compactMap { $0 }) : chosen
            let rows = IndexSet(sounds.indices.filter { wanted.contains(sounds[$0].id) })
            table.selectRowIndexes(rows, byExtendingSelection: false)
            if moved || list.isNarrowed != isNarrowed, let row = rows.first { table.scrollRowToVisible(row) }
            isNarrowed = list.isNarrowed
        }

        func numberOfRows(in table: NSTableView) -> Int { sounds.count }

        func tableView(_ table: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
            let id = NSUserInterfaceItemIdentifier("sound"), sound = sounds[row]
            let cell = table.makeView(withIdentifier: id, owner: nil) as? LibraryCell ?? LibraryCell()
            cell.identifier = id
            cell.theme = self.table?.theme ?? cell.theme
            cell.isFavorite = favorites.contains(sound.file)
            cell.mark = { [studio] in studio.setFavorite([sound], !studio.isFavorite(sound)) }
            (cell.name, cell.detail, cell.peaks) = (sound.title, "\(clock(sound.seconds))   \(ModelStore.title(sound.recipe?.model ?? ""))", sound.peaks)
            cell.toolTip = sound.recipe.map { $0.prompt.isEmpty ? "Made without a prompt" : $0.prompt }
            cell.setAccessibilityLabel("\(sound.title), \(clock(sound.seconds))")
            return cell
        }

        func tableView(_ table: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { StripedRow(row, in: table) }
        func tableView(_ table: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { sounds[row].url as NSURL }

        func tableViewSelectionDidChange(_ note: Notification) {
            guard !quiet, let table, table.selectedRowIndexes.count == 1, sounds.indices.contains(table.selectedRow) else { return }
            current = sounds[table.selectedRow].id
            studio.open(sounds[table.selectedRow])
        }

        /// Selecting a sound plays it. Clicking it once more plays it again from the start.
        @objc func clicked() {
            guard let table, table.clickedRow >= 0, table.clickedRow == table.pressedOn, table.selectedRowIndexes == [table.clickedRow] else { return }
            studio.open(sounds[table.clickedRow])
        }

        func play() { if let table, sounds.indices.contains(table.selectedRow) { studio.open(sounds[table.selectedRow]) } }
        func trash() { studio.trash(chosen) }

        /// The rows a command is about: the clicked one, or all selected ones if it is among them.
        private var chosen: [Sound] {
            guard let table else { return [] }
            let clicked = table.clickedRow
            let rows = clicked >= 0 && !table.selectedRowIndexes.contains(clicked) ? IndexSet(integer: clicked) : table.selectedRowIndexes
            return rows.filter(sounds.indices.contains).map { sounds[$0] }
        }

        func menuNeedsUpdate(_ menu: NSMenu) {
            menu.removeAllItems()
            let sounds = chosen
            guard let sound = sounds.first else { return }
            func item(_ title: String, _ action: @escaping () -> Void) { menu.addItem(MenuAction(title, action)) }
            item(sounds.count > 1 ? "Use as Sources" : "Use as Source") { [studio] in studio.add(sounds.map(\.url)) }
            if sounds.count == 1 { item("Borrow Its Notes") { [studio] in studio.borrow(from: sound.url) } }
            if sounds.count == 1, sound.recipe != nil { item("Bring Back Its Settings") { [studio] in studio.restore(sound) } }
            let areFavorites = sounds.allSatisfy(studio.isFavorite)
            item(areFavorites ? "Remove from Favorites" : "Add to Favorites") { [studio] in studio.setFavorite(sounds, !areFavorites) }
            item("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(sounds.map(\.url)) }
            menu.addItem(.separator())
            item("Move to Trash") { [studio] in studio.trash(sounds) }
        }
    }
}

final class MenuAction: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(act), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }
    @objc private func act() { run() }
}

/// Five numbered places for the sounds to start from. The order from top to bottom is the order in time,
/// but for a blend, where each has a slider instead.
struct SourceList: NSViewRepresentable {
    let sources: [Source]
    let from: Origin
    let rowHeight: CGFloat
    let studio: Studio

    func makeCoordinator() -> Coordinator { Coordinator(studio) }

    func makeNSView(context: Context) -> NSScrollView {
        let (scroll, table) = StripedTable.make(rowHeight: rowHeight)
        table.stripesBelow = false
        let coordinator = context.coordinator
        coordinator.table = table
        table.dataSource = coordinator
        table.delegate = coordinator
        table.registerForDraggedTypes(Dragged.kinds + [Coordinator.kind])
        table.setDraggingSourceOperationMask([.move, .copy], forLocal: true)
        table.draggingDestinationFeedbackStyle = .gap
        table.target = coordinator
        table.doubleAction = #selector(Coordinator.open)
        table.onDelete = { [weak coordinator] in coordinator?.remove() }
        table.onOpen = { [weak coordinator] in coordinator?.open() }
        table.setAccessibilityLabel("Sources")
        scroll.verticalScrollElasticity = .none
        let menu = NSMenu()
        menu.delegate = coordinator
        table.menu = menu
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let table = context.coordinator.table
        if table?.rowHeight != rowHeight { table?.rowHeight = rowHeight }
        table?.theme = context.environment.theme
        context.coordinator.show(sources, from: from)
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        static let kind = NSPasteboard.PasteboardType("local.ether.source")
        let studio: Studio
        weak var table: StripedTable?
        private var sources: [Source] = []
        private var from = Origin.prompt
        private var peaks: [String: [Float]] = [:]

        init(_ studio: Studio) { self.studio = studio }

        func show(_ sources: [Source], from: Origin) {
            guard let table, sources != self.sources || from != self.from || table.numberOfRows == 0 else { return }
            let row = table.selectedRow
            // While a slider is held, the rows have to stay the ones they are.
            let onlyAmounts = from == .blend && self.from == .blend && sources.count == self.sources.count
                && zip(sources, self.sources).allSatisfy { new, old in Source(path: old.path, start: old.start, end: old.end, seconds: old.seconds, amount: new.amount) == new }
            (self.sources, self.from) = (sources, from)
            if onlyAmounts {
                for row in sources.indices { (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? SourceCell)?.amount = amount(row) }
                return
            }
            table.reloadData()
            if sources.indices.contains(row) { table.selectRowIndexes([row], byExtendingSelection: false) }
            for source in sources where peaks[source.path] == nil { outline(source) }
        }

        private func outline(_ source: Source) {
            peaks[source.path] = studio.sounds.first { $0.path == source.path }?.peaks
            guard peaks[source.path] == nil else { table?.reloadData(); return }
            peaks[source.path] = []
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let found = Overview.peaks(of: source.url) ?? []
                DispatchQueue.main.async { self?.peaks[source.path] = found; self?.table?.reloadData() }
            }
        }

        func numberOfRows(in table: NSTableView) -> Int { Studio.mostSources }

        func tableView(_ table: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
            let id = NSUserInterfaceItemIdentifier("source")
            let cell = table.makeView(withIdentifier: id, owner: nil) as? SourceCell ?? SourceCell()
            cell.identifier = id
            cell.theme = self.table?.theme ?? cell.theme
            cell.number = "\(row + 1)"
            cell.alphaValue = from == .prompt && sources.indices.contains(row) ? cell.theme.faded(0.5) : 1
            guard sources.indices.contains(row) else {
                let isNext = row == sources.count
                cell.isEmptySlot = true
                cell.remove = nil
                cell.amount = nil
                cell.open = isNext ? { [studio] in studio.chooseFiles() } : nil
                cell.name = !isNext ? "" : from != .blend || row > 1 ? "Drop a sound here" : row == 0 ? "Drop two to five sounds here" : "Drop another sound here"
                cell.detail = isNext ? "From the list, Finder or another program" : ""
                cell.toolTip = nil
                cell.setAccessibilityLabel("Place \(row + 1), empty")
                return cell
            }
            let source = sources[row]
            cell.isEmptySlot = false
            cell.open = nil
            cell.name = studio.name(of: source)
            cell.detail = (source.start == nil ? clock(source.seconds) : String(format: "%.2f to %.2f s", source.start ?? 0, source.end ?? 0))
                + (from == .prompt ? "   Not used" : "")
            cell.peaks = part(of: source)
            cell.remove = { [studio] in studio.removeSource(row) }
            cell.amount = amount(row)
            cell.toolTip = source.path
            cell.setAccessibilityLabel("\(row + 1), \(cell.name), \(cell.detail)")
            return cell
        }

        private func amount(_ row: Int) -> AmountView? {
            guard from == .blend else { return nil }
            var recipe = Recipe()
            recipe.sources = sources
            return AmountView(name: studio.name(of: sources[row]), amount: sources[row].amount, share: recipe.shares[row]) { [studio] in studio.setAmount(row, to: $0) }
        }

        private func part(of source: Source) -> [Float] {
            guard let all = peaks[source.path], let start = source.start, let end = source.end, !all.isEmpty else { return peaks[source.path] ?? [] }
            let whole = studio.sounds.first { $0.path == source.path }?.seconds ?? Overview.seconds(of: source.url) ?? end
            let from = min(Int(start / whole * Double(all.count)), all.count - 1)
            return Array(all[from..<max(min(Int(end / whole * Double(all.count)), all.count), from + 1)])
        }

        func tableView(_ table: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { StripedRow(row, in: table) }
        func tableView(_ table: NSTableView, shouldSelectRow row: Int) -> Bool { sources.indices.contains(row) }

        // Dragging

        func tableView(_ table: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            guard sources.indices.contains(row) else { return nil }
            let item = NSPasteboardItem()
            item.setString("\(row)", forType: Coordinator.kind)
            item.setString(sources[row].url.absoluteString, forType: .fileURL)
            return item
        }

        /// The row that is being moved, if it comes from this list.
        private static func moving(_ info: NSDraggingInfo) -> Int? {
            info.draggingPasteboard.string(forType: kind).flatMap(Int.init)
        }

        func tableView(_ table: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                       proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
            let moves = Coordinator.moving(info) != nil
            guard moves || (sources.count < Studio.mostSources && Dragged.hasFiles(info)) else { return [] }
            table.setDropRow(min(max(row, 0), sources.count), dropOperation: .above)
            return moves ? .move : .copy
        }

        func tableView(_ table: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
            if let from = Coordinator.moving(info) { studio.moveSource(from, to: min(row, sources.count)); return true }
            var next = row
            return Dragged.take(info) { [studio] in studio.add($0, at: next); next += $0.count }
        }

        // Commands

        private var chosen: Int? {
            guard let table else { return nil }
            let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
            return sources.indices.contains(row) ? row : nil
        }

        @objc func open() { if let row = chosen { studio.open(file: sources[row].url) } else { studio.chooseFiles() } }
        func remove() { if let row = chosen { studio.removeSource(row) } }

        func menuNeedsUpdate(_ menu: NSMenu) {
            menu.removeAllItems()
            guard let row = chosen else { menu.addItem(MenuAction("Open File…") { [studio] in studio.chooseFiles() }); return }
            let source = sources[row]
            menu.addItem(MenuAction("Open in the Player") { [studio] in studio.open(file: source.url) })
            menu.addItem(MenuAction("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([source.url]) })
            menu.addItem(.separator())
            if row > 0 { menu.addItem(MenuAction("Move Up") { [studio] in studio.moveSource(row, to: row - 1) }) }
            if row < sources.count - 1 { menu.addItem(MenuAction("Move Down") { [studio] in studio.moveSource(row, to: row + 2) }) }
            menu.addItem(MenuAction("Remove") { [studio] in studio.removeSource(row) })
        }
    }
}

/// Stands in the place where the next sound goes.
struct OpenButton: View {
    let theme: Theme                        // from the cell: a list hands no environment on
    let action: () -> Void

    var body: some View { Button("Open File…", action: action).buttonStyle(PushButton()).fixedSize().environment(\.theme, theme) }
}

/// How much of a sound goes into the blend, and what share of it that makes.
struct AmountView: View {
    let name: String
    let amount, share: Double
    var isSelected = false                  // as is the row
    var theme = Theme.aqua                  // from the cell: a list hands no environment on
    let set: (Double) -> Void

    var body: some View {
        HStack(spacing: 2) {
            Fader(label: "Amount of \(name)", value: Binding(get: { amount }, set: set), range: 0...1, usual: Source.usual, isInSelection: isSelected)
            Text("\(Int((share * 100).rounded()))%").typeset(side: .trailing).inked(isSelected ? .selected(1) : .value)
                .frame(width: 36, alignment: .trailing)
                .accessibilityLabel("\(Int((share * 100).rounded())) percent of the blend")
        }
        .environment(\.theme, theme)
    }

    init(name: String, amount: Double, share: Double, set: @escaping (Double) -> Void) {
        (self.name, self.amount, self.share, self.set) = (name, amount, share, set)
    }
}

/// A row of the sources, with a button that takes it out and, in a blend, a slider.
final class SourceCell: SoundCell {
    var remove: (() -> Void)? { didSet { button.isHidden = remove == nil } }
    var amount: AmountView? { didSet { showAmount() } }
    var open: (() -> Void)? { didSet { showOpener() } }
    override var backgroundStyle: NSView.BackgroundStyle { didSet { showAmount() } }
    override var theme: Theme { didSet { if theme.id != oldValue.id { dress() } } }
    private let button = SignButton(.remove, name: "Remove")
    private var slider: NSHostingView<AmountView>?
    private var opener: NSHostingView<OpenButton>?

    override init(frame: NSRect) {
        super.init(frame: frame)
        trailing = 28
        button.target = self
        button.action = #selector(take)
        addSubview(button)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        button.frame = NSRect(x: bounds.width - 24, y: bounds.midY - 9, width: 18, height: 18)
        let width = slider == nil ? 0 : min(max(bounds.width * 0.42, 140), 210).rounded()
        slider?.frame = NSRect(x: bounds.width - 28 - width, y: 0, width: width, height: bounds.height)
        var taken = 28 + width
        if let opener {
            let size = opener.fittingSize
            opener.frame = NSRect(x: bounds.width - 8 - size.width, y: ((bounds.height - size.height) / 2).rounded(), width: size.width, height: size.height)
            taken = 16 + size.width
        }
        if trailing != taken { trailing = taken; needsDisplay = true }
    }

    private func dress() {
        button.theme = theme
        showAmount()
        showOpener()
    }

    private func showOpener() {
        let face = open.map { OpenButton(theme: theme, action: $0) }
        if let face, let opener { opener.rootView = face; return }
        opener?.removeFromSuperview()
        opener = face.map { NSHostingView(rootView: $0) }
        opener.map(addSubview)
        needsLayout = true
    }

    private func showAmount() {
        guard var amount else {
            slider?.removeFromSuperview()
            slider = nil
            needsLayout = true
            return
        }
        (amount.isSelected, amount.theme) = (backgroundStyle == .emphasized, theme)
        if let slider { slider.rootView = amount; return }
        let view = NSHostingView(rootView: amount)
        view.sizingOptions = []
        addSubview(view)
        slider = view
        needsLayout = true
    }

    @objc private func take() { remove?() }
}
