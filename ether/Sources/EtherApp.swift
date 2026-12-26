import AppKit
import SwiftUI

@main
struct EtherApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate
    @StateObject private var studio = Studio()
    private var theme: Theme { .named(studio.options.theme) }

    var body: some Scene {
        Window("Ether", id: "main") {
            MainView()
                .environmentObject(studio)
                .environmentObject(studio.script)
                .environmentObject(studio.status)
                .environmentObject(studio.player)
                .frame(minWidth: 1080, minHeight: 776)
                .themed(theme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 852)
        .commands { MenuCommands(studio: studio) }

        Window("Models", id: "models") {
            ModelsView().environmentObject(studio.store).themed(theme)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        Window("Options", id: "options") {
            OptionsView().environmentObject(studio).themed(theme)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }
}

struct MenuCommands: Commands {
    @ObservedObject var studio: Studio
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Options…") { openWindow(id: "options") }.keyboardShortcut(",")
        }
        CommandGroup(replacing: .newItem) {
            Button("Open File as Source…") { studio.chooseFiles() }.keyboardShortcut("o")
            Button("Show Sounds in Finder") {
                try? FileManager.default.createDirectory(at: Engine.library, withIntermediateDirectories: true)
                NSWorkspace.shared.open(Engine.library)
            }
            Divider()
            Button(studio.preset.map { "Save Preset “\($0.name)”" } ?? "Save Preset…") { studio.savePreset() }.keyboardShortcut("s")
            Button("Save Preset As…") { studio.naming = .saving }.keyboardShortcut("s", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .help) {
            Link("Stable Audio 3 Prompt Guide", destination: URL(string: "https://stability.ai/guides/stable-audio-3-prompt-guide")!)
        }
        CommandMenu("Sound") {
            Button("Generate") { studio.generate() }.keyboardShortcut(.return).disabled(studio.phase != .ready || studio.lack != nil)
            Button("Redo Selected Part") { studio.generate(redo: true) }
                .keyboardShortcut(.return, modifiers: [.command, .shift]).disabled(studio.phase != .ready || studio.parts.isEmpty)
            Button("Stop") { studio.cancel() }.keyboardShortcut(".").disabled(studio.phase != .working)
            Divider()
            Button("Find Sound") { studio.seeking += 1 }.keyboardShortcut("f")
            Button(studio.listed.map(studio.isFavorite) == true ? "Remove from Favorites" : "Add to Favorites") {
                if let sound = studio.listed { studio.setFavorite([sound], !studio.isFavorite(sound)) }
            }
            .keyboardShortcut("d").disabled(studio.listed == nil)
            Divider()
            Button("Use Open Sound as Source") { studio.useCurrentAsSource() }.keyboardShortcut("u").disabled(studio.current == nil)
            Button("Use Default Settings") { studio.useDefaults() }
        }
    }
}
