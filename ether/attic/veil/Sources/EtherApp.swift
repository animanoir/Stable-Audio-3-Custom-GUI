import AppKit
import SwiftUI

@main
struct EtherApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate
    @StateObject private var seance = Seance()

    var body: some Scene {
        Window("Ether", id: "main") {
            RoomView()
                .environmentObject(seance)
                .environmentObject(seance.player)
                .frame(minWidth: 1080, minHeight: 720)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open sound to reshape…") { openSource() }.keyboardShortcut("o")
                Button("Show sounds in Finder") {
                    try? FileManager.default.createDirectory(at: Engine.library, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(Engine.library)
                }
            }
            CommandMenu("Sound") {
                Button("Invoke") { seance.invoke() }
                    .keyboardShortcut(.return).disabled(seance.phase != .ready)
                Button("Stop") { seance.stopWorking() }
                    .keyboardShortcut(".").disabled(!seance.isWorking)
                Divider()
                Button("Surprise me") { seance.surprise() }.keyboardShortcut("r")
            }
        }
    }

    private func openSource() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.prompt = "Reshape"
        if panel.runModal() == .OK, let url = panel.url { seance.reshape(url) }
    }

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }
}
