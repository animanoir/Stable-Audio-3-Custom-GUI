import AppKit
import SwiftUI

/// What the app looks like: its colours, the shapes of its controls, its typeface, and what is behind it all.
/// A theme never decides on a size, a place or a word. Whatever it draws goes into the frame that the control
/// has anyway, and its letters into the room that Aqua's take, so every window is laid out the same in all of them.
///
/// To add one, write another value of this type and put it in `all`.
struct Theme {
    var id: String                      // what Options remembers
    var name: String                    // what its menu says
    var isDark = false                  // for what macOS draws itself, such as open menus and spelling marks

    var regular, bold, code: String     // typefaces, by their PostScript names. None may be wider than Aqua's
    var stresses = false                // whether an alert, and what is chosen, are set in the bold one as well
    var ink: (Ink) -> Color             // whatever is written
    var etch: Color                     // the edge below letters that are cut into the window. Clear if they aren't
    var field, stripe: Color            // behind text and lists, and behind every other row
    var paper: Color                    // of the help tags
    var hairline: Color                 // between one thing and the next
    var part, partEdge, playhead: Color // what is selected in the wave, and where the sound is
    var bars: Color                     // in the meters
    var ring: Color?                    // around what has the keyboard, and of the cursor and selected text. If nil, as macOS has them
    var fade = 1.0                      // how much of Aqua's fading there is in what can't be used. Less, if its shape says it too

    // The shapes. AppKit can't use the views of SwiftUI in a list, so what it draws has a function of its own.
    var surface: (Surface) -> AnyView
    var control: (Control, ControlState) -> AnyView
    var paint: (Drawing, NSRect, ControlState) -> Void

    static let all = [metalheart, aqua]     // Ether starts with the first one
    static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? all[0] }

    var appearance: NSAppearance? { NSAppearance(named: isDark ? .darkAqua : .aqua) }
    func font(_ size: CGFloat, bold isBold: Bool = false) -> Font { .custom(isBold ? bold : regular, fixedSize: size) }
    func nsFont(_ size: CGFloat, bold isBold: Bool = false) -> NSFont { NSFont(name: isBold ? bold : regular, size: size) ?? .systemFont(ofSize: size) }
    func faded(_ opacity: Double) -> Double { 1 - (1 - opacity) * fade }
}

/// Everything that is written, by what it is for. A number says how much it stands out: 1 is a name, or what
/// was typed, and less is a detail.
enum Ink {
    case heading, label, value              // on the window: a title, the name of a control, and what it is set to
    case faint, alert                       // there as well: what can be missed, and what shouldn't be
    case text(Double), placeholder          // on a field or in a list, and what stands there while it is empty
    case ignored, tooLong                   // in the prompt: what the model doesn't read, and the line that says so
    case selected(Double)                   // in a selected row
    case display(Double)                    // on a display. The wave is one of its texts
    case tag(Double)                        // on a help tag
    case button(isMain: Bool, isEnabled: Bool)
    case tab(isSelected: Bool)
}

/// What things lie on or are framed by. It is drawn behind them or around them, and takes no room.
enum Surface {
    case window
    case band(isWide: Bool)                 // behind words that stand on the window itself. It starts at the edge of the
                                            // window, and reaches the other one if it is wide
    case tray                               // behind a group of settings
    case display                            // behind the status, and behind the wave
    case list                               // behind a list
    case box(isRaised: Bool)                // behind the prompt, which can be drawn out over everything else
    case edge                               // around both of them
    case footer                             // behind the line below the prompt
    case tag                                // behind a help tag
}

/// What can be pressed, moved or filled.
enum Control {
    case button(isMain: Bool), popup, checkbox, tab(Int, of: Int), field
    case favorites                          // the star above the list of sounds. If it is on, only they are shown
    case rail, usual, knob                  // of a slider. The second marks the usual value
    case focus                              // over a field that is being written in
    case play, light(Light), grip
    case gauge(Double), progress(Double)    // on the display, and in a list. From 0 to 1

    enum Light { case close, minimize, zoom }
}

struct ControlState {
    var isEnabled = true
    var isOn = false                        // chosen, ticked or playing
    var isPressed = false
    var isFocused = false                   // has the keyboard
    var isHovered = false                   // is under the pointer
    var isInSelection = false               // lies on a selected row
}

/// What AppKit draws, because it is in a list or changes too often for SwiftUI.
enum Drawing {
    case selection                          // behind a selected row. It is on in the list that has the focus
    case tile                               // behind the small wave in a row
    case slot, thumb                        // of a scroller
    case help, remove, favorite             // the small signs. The last one is on beside a favorite
    case graph, cells([NSRect])             // the boxes of the meters, before anything is measured
}

// MARK: Handing it on

extension EnvironmentValues {
    /// Kept as a name, which SwiftUI can compare: then a theme that is handed on again unchanged redraws nothing.
    private struct ThemeName: EnvironmentKey { static let defaultValue = Theme.aqua.id }

    var theme: Theme {
        get { Theme.named(self[ThemeName.self]) }
        set { self[ThemeName.self] = newValue.id }
    }
}

extension View {
    /// Dresses a window with everything in it. AppKit's own windows, such as the ones that open files, follow.
    func themed(_ theme: Theme) -> some View {
        environment(\.theme, theme)
            .focusEffectDisabled(theme.ring != nil)
            .preferredColorScheme(theme.isDark ? .dark : .light)
            .onChange(of: theme.isDark, initial: true) { NSApp.appearance = theme.appearance }
    }

    /// Sets words that can't be edited. `side` says where they begin, for a typeface that needs less room than Aqua's.
    func typeset(_ size: CGFloat = 11, bold: Bool = false, stressed: Bool = false, side: HorizontalAlignment = .leading) -> some View {
        modifier(Typeset(size: size, bold: bold, stressed: stressed, side: side))
    }
    func inked(_ ink: Ink) -> some View { modifier(Inked(ink: ink)) }

    /// Cuts text into the window, where the theme does that.
    func etched() -> some View { modifier(Etched()) }
}

/// Keeps the room that Aqua's letters take, and draws the ones of the theme into it. Most of a window is laid out
/// around its words, so setting them in another typeface would move everything after them. What Aqua shows in full
/// is shown in full, even if a word such as BPM needs a little more, and what it cuts or wraps has the same width.
private struct Typeset: ViewModifier {
    @Environment(\.theme) private var theme
    let size: CGFloat, bold, stressed: Bool, side: HorizontalAlignment

    @ViewBuilder func body(content: Content) -> some View {
        let letters = content.font(theme.font(size, bold: bold || stressed && theme.stresses))
        if theme.regular == Theme.aqua.regular {
            letters
        } else {
            let room = content.font(Theme.aqua.font(size, bold: bold)).foregroundStyle(.clear)
            let corner = Alignment(horizontal: side, vertical: .firstTextBaseline)
            room.overlay(alignment: corner) {
                ViewThatFits(in: .horizontal) {
                    room.overlay(alignment: corner) { letters.fixedSize() }
                    letters
                }
                .accessibilityHidden(true)
            }
        }
    }
}

private struct Inked: ViewModifier {
    @Environment(\.theme) private var theme
    let ink: Ink
    func body(content: Content) -> some View { content.foregroundStyle(theme.ink(ink)) }
}

private struct Etched: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View { content.shadow(color: theme.etch, radius: 0, y: 1) }
}

struct SurfaceView: View {
    @Environment(\.theme) private var theme
    let surface: Surface
    init(_ surface: Surface) { self.surface = surface }
    var body: some View { theme.surface(surface) }
}

/// A control as it is drawn. It finds out by itself what the button around it is doing.
struct ControlView: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    let control: Control
    var isOn = false, isPressed = false, isHovered = false

    init(_ control: Control, isOn: Bool = false, isPressed: Bool = false, isHovered: Bool = false) {
        (self.control, self.isOn, self.isPressed, self.isHovered) = (control, isOn, isPressed, isHovered)
    }

    var body: some View {
        theme.control(control, ControlState(isEnabled: enabled, isOn: isOn, isPressed: isPressed, isFocused: focused, isHovered: isHovered))
    }
}

/// Tells what is inside whether the pointer is over it.
struct Hovering<Content: View>: View {
    @Local private var isHovered = false
    @ViewBuilder let content: (Bool) -> Content
    var body: some View { content(isHovered).onHover { isHovered = $0 } }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    var cg: CGColor { NSColor(self).cgColor }       // for layers
}
