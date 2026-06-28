import SwiftUI

@main
struct VocalisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(appState: appState)
        } label: {
            MenuBarLabel(appState: appState)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(appState: appState)
        }

        Window("History", id: "history") {
            HistoryView(appState: appState)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        Window("Welcome to Vocalis", id: "onboarding") {
            OnboardingView(appState: appState)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}

/// The menu-bar icon. Because this view is rendered at launch, it's also where
/// we capture the `openWindow` action and trigger first-run onboarding.
private struct MenuBarLabel: View {
    @ObservedObject var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: appState.menuBarSymbolName)
            .onAppear {
                appState.registerWindowOpener { id in openWindow(id: id) }
                appState.showOnboardingIfNeeded()
            }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar-only app: no Dock icon, no main window.
        NSApp.setActivationPolicy(.accessory)
        // Touch the shared state so services (hotkey, settings) initialize now.
        _ = AppState.shared
    }
}
