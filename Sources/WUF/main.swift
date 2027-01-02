import SwiftUI
import AppKit

@main
struct WUFApp: App {
    @NSApplicationDelegateAdaptor(WUFAppDelegate.self) var appDelegate
    @StateObject private var store = WUFStore()

    var body: some Scene {
        WindowGroup("WUF") {
            WUFMainView(store: store)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 480, height: 530)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

final class WUFAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
