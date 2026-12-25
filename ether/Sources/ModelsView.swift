import SwiftUI

/// The window that installs and updates models. Nothing is downloaded until its button is pressed.
struct ModelsView: View {
    @EnvironmentObject private var store: ModelStore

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
                    row(item).background(i % 2 == 0 ? Color.white : Aqua.stripe)
                }
            }
            .frame(minHeight: 290, alignment: .top)
            .background(Color.white)
            .overlay(Inset())
            HStack(spacing: 10) {
                Button("Check for Updates") { store.check() }.buttonStyle(AquaButton(prominent: true)).disabled(store.work != nil)
                Text(note).font(Aqua.font()).foregroundStyle(store.problem == nil ? .black : Color(hex: 0x8A1010)).etched().lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)       // the window grows if a message needs it
                Spacer()
            }
            Text("Models are made by Stability AI and come from Hugging Face. When one is updated, its earlier version stays in the Hugging Face cache on this Mac.")
                .font(Aqua.font(10)).foregroundStyle(Aqua.faint).etched().fixedSize(horizontal: false, vertical: true)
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
                Text(ModelStore.title(item.name)).font(Aqua.font(12, bold: true))
                Text(ModelsView.about[item.name] ?? "").font(Aqua.font(10)).foregroundStyle(.black.opacity(0.6))
            }
            Spacer(minLength: 8)
            if store.work == .fetching(item.name) {
                VStack(alignment: .trailing, spacing: 4) {
                    AquaProgress(value: store.total > 0 ? store.done / store.total : 0).frame(width: 190)
                    Text(progress).font(Aqua.font(10)).monospacedDigit().fixedSize()
                }
                Button("Stop") { store.cancel() }.buttonStyle(AquaButton()).frame(width: 84, alignment: .trailing)
            } else {
                Text(state(item)).font(Aqua.font()).foregroundStyle(.black.opacity(item.installed ? 0.85 : 0.6)).multilineTextAlignment(.trailing)
                Group {
                    if let action = action(item) { Button(action) { store.fetch(item.name) }.buttonStyle(AquaButton()).disabled(store.work != nil) }
                    else { Color.clear }
                }
                .frame(width: 84, height: 22, alignment: .trailing)
            }
        }
        .foregroundStyle(.black)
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

/// A blue progress bar in a white groove.
struct AquaProgress: View {
    let value: Double

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Rectangle().fill(LinearGradient(colors: [Color(hex: 0xD5D5D5), .white], startPoint: .top, endPoint: .bottom))
                Rectangle().fill(LinearGradient(stops: [.init(color: Tint.blue.top, location: 0), .init(color: Tint.blue.middle, location: 0.48),
                                                        .init(color: Tint.blue.lower, location: 0.52), .init(color: Tint.blue.bottom, location: 1)], startPoint: .top, endPoint: .bottom))
                    .frame(width: space.size.width * min(max(value, 0), 1))
                Rectangle().strokeBorder(.black.opacity(0.45), lineWidth: 1)
            }
        }
        .frame(height: 12)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(value * 100))%")
    }
}

extension View {
    /// Makes this the content of a metal window that is just as large as it needs to be.
    func smallWindow(_ title: String, width: CGFloat) -> some View {
        WholePoints { self.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16).frame(width: width) }
            .background { Metal().ignoresSafeArea() }
            .overlay { GeometryReader { space in TitleBar(title: title).offset(y: -space.safeAreaInsets.top) } }
            .preferredColorScheme(.light)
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

/// The top of a metal window.
struct TitleBar: View {
    let title: String

    var body: some View {
        ZStack {
            Text(title).font(Aqua.font(13)).foregroundStyle(.black).etched()
            HStack { TrafficLights(); Spacer() }.padding(.leading, 12)
        }
        .frame(height: 28)
    }
}
