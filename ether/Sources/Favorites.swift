import SwiftUI

/// What the list of sounds is narrowed down to: words that are in the name or the prompt, favorites, or both.
/// It is forgotten when Ether quits, so that no sound seems to be lost the next time.
struct Sieve {
    var text = "" { didSet { if text != oldValue { since = .now } } }
    var onlyFavorites = false { didSet { since = .now } }
    private var since = Date.distantPast

    private var words: [Substring] { text.split(separator: " ") }
    var isOpen: Bool { words.isEmpty && !onlyFavorites }

    /// Sounds that were made since then get through as well. Otherwise a new one would be nowhere to be seen.
    func keeps(_ sound: Sound, isFavorite: Bool) -> Bool {
        if isOpen || sound.created > since.timeIntervalSince1970 { return true }
        guard isFavorite || !onlyFavorites else { return false }
        let known = sound.title + " " + (sound.recipe?.prompt ?? "")
        return words.allSatisfy { known.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// What the list says when nothing is left.
    var nothing: String {
        let wanted = text.trimmingCharacters(in: .whitespaces)
        return wanted.isEmpty ? "No favorites yet. Click the star beside a sound, or press ⌘D while it is open."
            : "No \(onlyFavorites ? "favorite" : "sound") has “\(wanted)” in its name or prompt."
    }
}

/// The favorites are a list of file names beside the descriptions of the sounds, so they stay with the folder.
extension Studio {
    private static var favoritesFile: URL { Engine.library.appendingPathComponent(".ether/favorites.json") }

    /// Nil if there is a list, but it can't be read.
    static func readFavorites() -> Set<String>? {
        guard FileManager.default.fileExists(atPath: favoritesFile.path) else { return [] }
        return (try? Data(contentsOf: favoritesFile)).flatMap { try? JSONDecoder().decode(Set<String>.self, from: $0) }
    }

    func isFavorite(_ sound: Sound) -> Bool { favorites.contains(sound.file) }

    func setFavorite(_ sounds: [Sound], _ isOne: Bool) {
        let files = sounds.map(\.file)
        do {
            guard var names = Studio.readFavorites() else { throw CocoaError(.fileReadCorruptFile) }
            if isOne { names.formUnion(files) } else { names.subtract(files) }
            try FileManager.default.createDirectory(at: Studio.favoritesFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(names.sorted()).write(to: Studio.favoritesFile, options: .atomic)
            favorites = names
        } catch {
            status.warning = "The favorites can't be saved in \(libraryName). \(error.localizedDescription)"
        }
    }

    /// The sound in the player, if it is one of the list.
    var listed: Sound? { current.flatMap { open in sounds.first { $0.id == open.id } } }
}

/// The filter above the list.
struct FavoritesButton: View {
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Hovering { ControlView(.favorites, isOn: isOn, isHovered: $0).frame(width: 22, height: 20).contentShape(Rectangle()) }
        }
        .buttonStyle(.plain)
        .help(isOn ? "Show all sounds" : "Show only favorites")
        .accessibilityLabel("Only favorites")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct Star: Shape {
    func path(in r: CGRect) -> Path {
        let center = CGPoint(x: r.midX, y: r.minY + r.height * 0.53), radius = min(r.width, r.height) * 0.52
        return Path { path in
            path.addLines((0..<10).map { i in
                let angle = Double(i) * .pi / 5 - .pi / 2, reach = i % 2 == 0 ? radius : radius * 0.45
                return CGPoint(x: center.x + reach * cos(angle), y: center.y + reach * sin(angle))
            })
            path.closeSubpath()
        }
    }
}

/// A small sign in a row that can be pressed. That neither selects the row nor takes the keyboard from the list.
final class SignButton: NSButton {
    var theme = Theme.aqua { didSet { if theme.id != oldValue.id { dress() } } }
    var isOn = false { didSet { if isOn != oldValue { dress() } } }
    var isInSelection = false { didSet { if isInSelection != oldValue { dress() } } }
    var isHovered = false { didSet { if isHovered != oldValue { dress() } } }
    private let sign: Drawing

    init(_ sign: Drawing, name: String) {
        self.sign = sign
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        refusesFirstResponder = true
        toolTip = name
        setAccessibilityLabel(name)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        dress()
    }

    required init?(coder: NSCoder) { nil }

    private func dress() {
        image = NSImage(size: NSSize(width: 14, height: 14), flipped: true) { [sign, theme, isOn, isHovered, isInSelection] box in
            theme.paint(sign, box, ControlState(isOn: isOn, isHovered: isHovered, isInSelection: isInSelection))
            return true
        }
    }

    // An assistive program talks to the cell of a button, which doesn't ask the button.
    override func setAccessibilityLabel(_ label: String?) { cell?.setAccessibilityLabel(label) }
    override func setAccessibilityRole(_ role: NSAccessibility.Role?) { cell?.setAccessibilityRole(role) }
    override func setAccessibilityValue(_ value: Any?) { cell?.setAccessibilityValue(value) }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
}

/// A row of the list of sounds, with a star that makes it a favorite.
final class LibraryCell: SoundCell {
    var mark: (() -> Void)?
    var isFavorite = false {
        didSet {
            star.isOn = isFavorite
            star.toolTip = isFavorite ? "Remove from Favorites" : "Add to Favorites"
            star.setAccessibilityValue(isFavorite)
        }
    }
    override var backgroundStyle: NSView.BackgroundStyle { didSet { star.isInSelection = backgroundStyle == .emphasized } }
    override var theme: Theme { didSet { star.theme = theme } }
    private let star = SignButton(.favorite, name: "Favorite")

    override init(frame: NSRect) {
        super.init(frame: frame)
        detailTrailing = 28
        star.setAccessibilityRole(.checkBox)
        star.target = self
        star.action = #selector(press)
        addSubview(star)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        star.frame = NSRect(x: bounds.width - 24, y: bounds.midY - 1, width: 18, height: 18)     // beside the detail: the name needs its room
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        star.isHovered = false
    }

    @objc private func press() { mark?() }
}
