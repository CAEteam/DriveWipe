import AppKit
import SwiftUI

@main
struct USBEraserApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("USB Eraser", id: "main") {
            ContentView()
                .environment(model)
                .onAppear {
                    appDelegate.isErasing = { [model] in model.isErasing }
                    model.start()
                }
        }
        .defaultSize(width: 1020, height: 600)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Drive") {
                Button("Eject") { model.ejectSelected() }
                    .keyboardShortcut("e")
                    .disabled(!model.canEject)
                Button("Erase…") { model.requestErase() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(!model.canErase)
                Divider()
                Button("Rescan Drives") { model.refresh() }
                    .keyboardShortcut("r")
                    .disabled(model.isBusy)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var isErasing: @MainActor () -> Bool = { false }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard isErasing() else { return .terminateNow }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "An Erase Is in Progress"
        alert.informativeText = "Quitting now would leave the drive partly erased. Wait for the erase to finish, or stop it first."
        alert.addButton(withTitle: "OK")
        alert.runModal()
        return .terminateCancel
    }
}
