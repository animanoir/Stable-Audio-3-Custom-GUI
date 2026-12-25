import SwiftUI

/// The window that installs and updates models. Nothing is downloaded until its button is pressed.
struct ModelsView: View {
    @EnvironmentObject private var store: ModelStore
    @Environment(\.theme) private var theme

    private static let about = [
        "medium": "Music and sound effects, up to 6:20",
        "sm-music": "Music, light and fast, up to 2:00",
        "sm-sfx": "Sound effects, light and fast, up to 2:00",
        "medium-base": "Medium before its final training. Slower, not better",
        "sm-music-base": "Small Music before its final training. Slower, not better",
        "sm-sfx-base": "Small SFX before its final training. Slower, not better",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { i, item in
                    row(item).background(i % 2 == 0 ? theme.field : theme.stripe)
                }
            }
            .frame(minHeight: 290, alignment: .top)
            .background(SurfaceView(.list))
            .overlay(SurfaceView(.edge))
            HStack(spacing: 10) {
                Button("Check for Updates") { store.check() }.buttonStyle(PushButton(prominent: true)).disabled(store.work != nil)
                Text(note).typeset(stressed: store.problem != nil).inked(store.problem == nil ? .label : .alert).etched().lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)       // the window grows if a message needs it
                Spacer()
            }
            Text("Models are made by Stability AI and come from Hugging Face. When one is updated, its earlier version stays in the Hugging Face cache on this Mac.")
                .typeset(10).inked(.faint).etched().fixedSize(horizontal: false, vertical: true)
        }
        .smallWindow("Models", width: 600)
        .onAppear { store.list() }
    }

    private var note: String {
        if let problem = store.problem { return problem }
        if store.work == .checking { return "Comparing with Hugging Face…" }
        guard let checked = store.checked else { return "Not checked yet." }
        let old = store.items.filter { $0.outdated > 0 }.count
        return "Checked at \(checked.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())). "
            + (old == 0 ? "What you have is up to date." : old == 1 ? "One update is available." : "\(old) updates are available.")
    }

    private func row(_ item: ModelStore.Item) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(ModelStore.title(item.name)).typeset(12, bold: true)
                Text(ModelsView.about[item.name] ?? "").typeset(10).inked(.text(0.6))
            }
            Spacer(minLength: 8)
            if store.work == .fetching(item.name) {
                VStack(alignment: .trailing, spacing: 4) {
                    ProgressBar(value: store.total > 0 ? store.done / store.total : 0).frame(width: 190)
                    Text(progress).typeset(10, side: .trailing).monospacedDigit().fixedSize()
                }
                Button("Stop") { store.cancel() }.buttonStyle(PushButton()).frame(width: 84, alignment: .trailing)
            } else {
                Text(state(item)).typeset(side: .trailing).inked(.text(item.installed ? 0.85 : 0.6)).multilineTextAlignment(.trailing)
                Group {
                    if let action = action(item) { Button(action) { store.fetch(item.name) }.buttonStyle(PushButton()).disabled(store.work != nil) }
                    else { Color.clear }
                }
                .frame(width: 84, height: 22, alignment: .trailing)
            }
        }
        .inked(.text(1))
        .padding(.horizontal, 12).frame(height: 48)
    }

    private func action(_ item: ModelStore.Item) -> String? {
        item.outdated > 0 ? "Update" : !item.installed ? "Install" : item.missing > 0 ? "Add" : nil
    }

    private func state(_ item: ModelStore.Item) -> String {
        if item.outdated > 0 { return "Update, \(size(item.outdated))" }
        if !item.installed { return size(item.missing) }
        if item.missing == 0 { return "Installed" }
        // Any encoder can read sounds for any model, so its own is only needed when there is no other.
        let hasOther = store.items.contains { $0.name.hasPrefix("medium") != item.name.hasPrefix("medium") && $0.installed && $0.missing == 0 }
        return "Installed\n" + (hasOther ? "Optional: its own encoder, " : "Can't use sources without its encoder, ") + size(item.missing)
    }

    private func size(_ bytes: Double) -> String {
        bytes >= 1e9 ? String(format: "%.1f GB", bytes / 1e9) : String(format: "%.0f MB", bytes / 1e6)
    }

    private var progress: String {
        guard store.total > 0 else { return "Getting ready" }
        var text = "\(size(store.done)) of \(size(store.total))"
        if store.speed > 0 {
            let left = (store.total - store.done) / store.speed
            text += ", \(size(store.speed))/s, " + (left < 90 ? "\(Int(left)) s left" : "\(Int((left / 60).rounded())) min left")
        }
        return text
    }
}

struct ProgressBar: View {
    @Environment(\.theme) private var theme
    let value: Double

    var body: some View {
        theme.control(.progress(min(max(value, 0), 1)), ControlState())
            .frame(height: 12)
            .accessibilityElement()
            .accessibilityLabel("Progress")
            .accessibilityValue("\(Int(value * 100))%")
    }
}

extension View {
    /// Makes this the content of a window that is just as large as it needs to be.
    func smallWindow(_ title: String, width: CGFloat) -> some View {
        WholePoints { self.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16).frame(width: width) }
            .background { SurfaceView(.window).ignoresSafeArea() }
            .overlay { GeometryReader { space in TitleBar(title: title).offset(y: -space.safeAreaInsets.top) } }
    }
}

/// Rounds the height of its content up. A window is always a whole number of points high, and content that is
/// even a fraction smaller doesn't touch its edges: then nothing is drawn behind the title bar, and it stays white.
private struct WholePoints: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: size.width, height: size.height.rounded(.up))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: proposal)
    }
}

/// The top of a window.
struct TitleBar: View {
    let title: String

    var body: some View {
        ZStack {
            Text(title).typeset(13, side: .center).inked(.heading).etched()
            HStack { TrafficLights(); Spacer() }.padding(.leading, 12)
        }
        .frame(height: 28)
    }
}
