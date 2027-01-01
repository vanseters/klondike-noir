import AppKit
import KlondikeCore
import SwiftUI

@main
struct KlondikeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = GameModel()

    var body: some Scene {
        Window("Klondike Noir", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 600)
        }
        .defaultSize(width: 1100, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Game") { model.newGame() }
                    .keyboardShortcut("n")
            }
            CommandGroup(replacing: .printItem) {} // frees ⌘P for the pause button in the status bar
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }
                    .keyboardShortcut("z")
                    .disabled(!model.canUndo)
            }
            CommandGroup(before: .toolbar) { // in the View menu
                Picker("Button Size", selection: $model.buttonSize) {
                    ForEach(ButtonSize.allCases) { Text($0.title).tag($0) }
                }
                Divider()
            }
            CommandMenu("Game") {
                Button("Draw from Stock") { model.draw() }
                    .keyboardShortcut("d")
                Button("Auto Finish") { model.autoFinish() }
                    .keyboardShortcut("f")
                    .disabled(!model.game.canAutoFinish)
                Divider()
                Button("Restart This Deal") { model.restartDeal() }
                    .keyboardShortcut("r")
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled((!model.canPause && !model.isPaused) || model.showingStats)
                Button("Statistics…") { model.showingStats = true }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Toggle("Sound Effects", isOn: $model.soundOn)
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                Divider()
                Picker("Draw Mode", selection: Binding(
                    get: { model.drawCount },
                    set: { model.newGame(drawCount: $0) }
                )) {
                    Text("Draw One").tag(1)
                    Text("Draw Three").tag(3)
                }
                .pickerStyle(.inline)
                Divider()
                Picker("Difficulty", selection: Binding(
                    get: { model.difficulty },
                    set: { model.newGame(difficulty: $0) }
                )) {
                    ForEach(Difficulty.allCases) { level in
                        Text(level.title).tag(Difficulty?.some(level))
                    }
                    Text("Random Deal").tag(Difficulty?.none)
                }
                .pickerStyle(.inline)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (`swift run`) rather than from an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
