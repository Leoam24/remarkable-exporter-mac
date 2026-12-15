import AppKit
import SwiftUI

@main
struct RemarkableExporterApp: App {
    @StateObject private var viewModel = MainViewModel()

    init() {
        // Ensure the app behaves as a standard foreground macOS app even when launched from SwiftPM.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("reMarkable Exporter") {
            ContentView(viewModel: viewModel)
        }
        .defaultSize(width: 760, height: 540)
        .commands {
            CommandMenu("Outils") {
                Button(viewModel.isDemoMode ? "Quitter le mode démo" : "Tester en mode démo (sans tablette)") {
                    viewModel.toggleDemoMode()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button("Actualiser la tablette") {
                    viewModel.refreshTree()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.screenState != .ready)
            }
        }
    }
}
