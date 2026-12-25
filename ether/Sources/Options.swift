import SwiftUI

/// What belongs to the app and not to a sound. Presets leave it alone.
struct Options: Codable, Equatable {
    var autoplay = true
    var rest = 300              // seconds without work until the models' memory is given back; below 0 is never
    var meterRate = 1           // measurements a second; 0 hides the meters
    var theme = Theme.all[0].id

    static let rests = [(0, "Only while working"), (60, "For 1 minute"), (300, "For 5 minutes"), (900, "For 15 minutes"), (3600, "For 1 hour"), (-1, "Until I quit")]
    static let rates = [(0, "Off")] + [1, 2, 5, 10, 15, 30, 60].map { ($0, "\($0) fps") }
}

extension Options {
    /// Missing values fall back to the defaults.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        autoplay = (try? values.decode(Bool.self, forKey: .autoplay)) ?? autoplay
        rest = (try? values.decode(Int.self, forKey: .rest)) ?? rest
        meterRate = (try? values.decode(Int.self, forKey: .meterRate)).map { min(max($0, 0), 60) } ?? meterRate
        theme = (try? values.decode(String.self, forKey: .theme)).map { Theme.named($0).id } ?? theme
    }
}

/// The window for them.
struct OptionsView: View {
    @EnvironmentObject private var studio: Studio

    var body: some View {
        VStack(spacing: 5) {
            Setting(name: "CPU and GPU meters", hint: "meters", width: 150) {
                Popup(label: "CPU and GPU meters", selection: $studio.options.meterRate, options: Options.rates).frame(width: 170)
            }
            Setting(name: "Keep models in memory", hint: "keep", width: 150) {
                Popup(label: "Keep models in memory", selection: $studio.options.rest, options: Options.rests).frame(width: 170)
            }
            Setting(name: "Save sounds in", hint: "folder", width: 150) {
                HStack(spacing: 8) {
                    Text(studio.libraryName).typeset().inked(.label).etched().lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Button("Choose…") { studio.chooseLibrary() }.buttonStyle(PushButton()).disabled(studio.phase == .working)
                }
            }
            HStack {
                Toggle("Play when ready", isOn: $studio.options.autoplay).toggleStyle(Checkbox())
                Spacer()
                HintButton("autoplay")
            }
            .padding(.leading, 158).frame(height: 24)
            Setting(name: "Theme", hint: "theme", width: 150) {
                Popup(label: "Theme", selection: $studio.options.theme, options: Theme.all.map { ($0.id, $0.name) }).frame(width: 170)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 12)
        .background(SurfaceView(.tray))
        .smallWindow("Options", width: 500)
    }
}
