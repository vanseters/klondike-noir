import CGtk4
import Foundation
import KlondikeCore

/// Also the name of the desktop file and icon, which is how the desktop matches them to the window.
let appID = "io.github.vanseters.KlondikeNoir"

/// Kept alive for as long as the app runs.
var mainWindow: MainWindow?

let application = gtk_application_new(appID, GApplicationFlags(rawValue: 0))!
connect(OpaquePointer(application), "activate") {
    // Starting the game again brings the running one forward.
    if mainWindow == nil {
        Style.install()
        mainWindow = MainWindow(app: application, session: GameSession(store: .standard(), game: DebugTable.requested))
    }
    gtk_window_present(mainWindow!.window.cast())
}
let status = g_application_run(UnsafeMutableRawPointer(application).assumingMemoryBound(to: GApplication.self),
                               CommandLine.argc, CommandLine.unsafeArgv)
exit(status)
