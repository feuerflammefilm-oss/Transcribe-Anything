import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct SchnittlisteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var store = ProjectStore()

    var body: some Scene {
        WindowGroup("FuFF Schnittliste") {
            MainView()
                .environmentObject(store)
                .frame(minWidth: 1100, minHeight: 640)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Neue Schnittliste") { store.newProject() }
                    .keyboardShortcut("n")
                Button("Öffnen …") { store.open() }
                    .keyboardShortcut("o")
                Divider()
                Button("EDL laden …") { store.chooseEDLs() }
                    .keyboardShortcut("i")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Sichern") { store.save() }
                    .keyboardShortcut("s")
                Button("Sichern unter …") { store.save(as: true) }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button("Als Excel exportieren …") { store.exportExcel() }
                    .keyboardShortcut("e")
                    .disabled(store.project.rows.isEmpty)
            }
            CommandMenu("Zeilen") {
                Button("Zusammenfassen") { store.mergeSelection() }
                    .keyboardShortcut("j")
                    .disabled(store.selection.count < 2)
                Button("In Einzelclips teilen") { store.splitSelection() }
                    .keyboardShortcut("j", modifiers: [.command, .shift])
                    .disabled(store.selection.isEmpty)
                Divider()
                Button("Spuren & Regeln …") { store.showSettings = true }
                    .keyboardShortcut(",", modifiers: [.command, .option])
            }
        }
    }
}
