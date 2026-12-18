// © Pexilim
#if os(macOS) && NOTCH_EDITION
import Sparkle
import SwiftUI

/// Blink for Users' updates (Sparkle): checks downloads.blinkk.app/appcast.xml about once a day and offers the new
/// version; every update must be signed with Pexilim's key (SUPublicEDKey) or Sparkle refuses it.
@MainActor
enum Updater {
    static let controller: SPUStandardUpdaterController = {
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        // On by default, set once so turning it off in Settings sticks (Sparkle would otherwise ask on the second run).
        if !UserDefaults.standard.bool(forKey: "user.updates.defaulted") {
            UserDefaults.standard.set(true, forKey: "user.updates.defaulted")
            controller.updater.automaticallyChecksForUpdates = true
        }
        return controller
    }()
    static var updater: SPUUpdater { controller.updater }
}

/// Settings › Account: check now, and whether Blink checks on its own.
struct UpdatesSection: View {
    @State private var automatic = Updater.updater.automaticallyChecksForUpdates

    var body: some View {
        Section {
            Toggle("Check for updates automatically", isOn: $automatic)
                .onChange(of: automatic) { _, on in Updater.updater.automaticallyChecksForUpdates = on }
            Button("Check for Updates…") { Updater.controller.checkForUpdates(nil) }
        } footer: {
            Text("New versions of Blink are signed by Pexilim, and Blink installs only those.")
        }
    }
}
#endif
