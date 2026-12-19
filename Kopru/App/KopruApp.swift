import SwiftUI
import AppKit

@main
struct KopruApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Köprü", id: "main") {
            RootView(model: model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .commands {
            CommandGroup(replacing: .newItem) { }

            CommandMenu("Session") {
                Button(model.isRunning || model.isStarting ? "Stop Listening" : "Start Listening") {
                    model.toggleSession()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!model.canStart && !model.isRunning && !model.isStarting)

                Button("Clear Conversation") {
                    withAnimation(.easeOut(duration: 0.2)) {
                        model.clearConversation()
                    }
                }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(model.entries.isEmpty && model.livePartial == nil)

                Divider()

                Toggle("Keep Köprü on Top", isOn: $model.alwaysOnTop)
                    .keyboardShortcut("t", modifiers: [.command, .shift])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
