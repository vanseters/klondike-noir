import CGtk4
import Foundation
import KlondikeCore

/// The game window: the table, the status bar under it, and the pause, win, warning and statistics overlays.
final class MainWindow {
    let window: Widget
    private let app: UnsafeMutablePointer<GtkApplication>
    private let session: GameSession
    private let board: BoardWidget
    private let mixer = SoundMixer()
    private var stats: StatsPanel!

    private var actions: [String: OpaquePointer] = [:]

    // Status bar
    private var newButton, undoButton, drawOne, drawThree, levels, soundButton, statsButton, pauseButton: Widget!
    private let score = label("0", "value"), moves = label("0", "value"), time = label("0:00", "value")
    private var scoreGroup, movesGroup: Widget!
    private var updating = false
    private var width = 1100

    // Overlays
    private var pauseOverlay, winOverlay, banner: Widget!
    private let pausedAt = label("", "dim", "numbers")
    private let winContent = vbox(spacing: 12)
    private let bannerDetail = label("", "dim", "small", align: GTK_ALIGN_START, wrap: true)
    private var bannerUndo: Widget!

    init(app: UnsafeMutablePointer<GtkApplication>, session: GameSession) {
        self.app = app
        self.session = session
        board = BoardWidget(session: session)
        window = gtk_application_window_new(app)!
        window.addClasses("noir")
        gtk_window_set_title(window.cast(), "Klondike Noir")
        gtk_window_set_icon_name(window.cast(), appID)
        gtk_window_set_default_size(window.cast(), 1100, 820)
        gtk_widget_set_size_request(window, 380, 340)

        stats = StatsPanel(session: session) { [unowned self] in showStats(false) }
        buildActions()
        let layers = gtk_overlay_new()!
        gtk_overlay_set_child(layers.opaque, board.widget)
        for overlay in buildOverlays() { gtk_overlay_add_overlay(layers.opaque, overlay) }
        let all = gtk_overlay_new()!
        gtk_overlay_set_child(all.opaque, vbox(spacing: 0, layers, buildStatusBar()))
        gtk_overlay_add_overlay(all.opaque, stats.widget)
        gtk_window_set_child(window.cast(), all)
        addKeyboard()

        board.onAutoFinish = { [unowned self] in autoFinish() }
        board.onResize = { [unowned self] in
            width = $0
            refresh()
        }
        session.onSound = { [unowned self] in mixer.play($0, volume: $1, after: $2) }
        session.onChange = { [unowned self] change in
            board.update(change)
            refresh()
            if change == .deal { gtk_widget_grab_focus(board.widget) }
        }
        // Four times a second, so the clock never visibly skips a second.
        every(milliseconds: 250) { [weak self] in
            self?.refreshClock()
            return self != nil
        }
        refresh()
        gtk_widget_grab_focus(board.widget)
        session.playOpeningShuffle()
    }

    // MARK: - Actions and keyboard

    private func buildActions() {
        func add(_ name: String, _ keys: [String], _ run: @escaping () -> Void) {
            let action = g_simple_action_new(name, nil)!
            connect(action, "activate", run)
            g_action_map_add_action(OpaquePointer(app), action)
            actions[name] = action
            var accelerators: [UnsafePointer<CChar>?] = keys.map { UnsafePointer(strdup($0)) } + [nil]
            gtk_application_set_accels_for_action(app, "app.\(name)", &accelerators)
            accelerators.forEach { free(UnsafeMutablePointer(mutating: $0)) }
        }
        add("new", ["<Ctrl>n"]) { [unowned self] in session.newGame() }
        add("restart", ["<Ctrl>r"]) { [unowned self] in session.restartDeal() }
        add("undo", ["<Ctrl>z"]) { [unowned self] in session.undo() }
        add("draw", ["<Ctrl>d"]) { [unowned self] in session.draw() }
        add("finish", ["<Ctrl>f"]) { [unowned self] in autoFinish() }
        add("pause", ["<Ctrl>p"]) { [unowned self] in session.togglePause() }
        add("stats", ["<Ctrl><Shift>s"]) { [unowned self] in showStats(!stats.widget.isVisible) }
        add("sound", ["<Ctrl><Shift>m"]) { [unowned self] in toggleSound() }
        add("quit", ["<Ctrl>q", "<Ctrl>w"]) { [unowned self] in gtk_window_close(window.cast()) }
    }

    private func addKeyboard() {
        let keys = gtk_event_controller_key_new()!
        gtk_event_controller_set_propagation_phase(keys, GTK_PHASE_CAPTURE)
        let pressed: @convention(c) (OpaquePointer, guint, guint, GdkModifierType, UnsafeMutableRawPointer) -> gboolean = {
            _, key, _, modifiers, me in
            Unmanaged<MainWindow>.fromOpaque(me).takeUnretainedValue().keyPressed(key, modifiers) ? 1 : 0
        }
        g_signal_connect_data(UnsafeMutableRawPointer(keys), "key-pressed", unsafeBitCast(pressed, to: GCallback.self),
                              Unmanaged.passUnretained(self).toOpaque(), nil, GConnectFlags(rawValue: 0))
        gtk_widget_add_controller(window, keys)
    }

    private func keyPressed(_ key: guint, _ modifiers: GdkModifierType) -> Bool {
        let held = modifiers.rawValue & (GDK_CONTROL_MASK.rawValue | GDK_ALT_MASK.rawValue | GDK_SUPER_MASK.rawValue)
        guard held == 0 else { return false }
        switch key {
        case guint(GDK_KEY_space):
            // Leave Space alone when it would press a button reached with Tab, or pick from an open menu.
            let focus = gtk_window_get_focus(window.cast())
            if focus != nil, focus != board.widget, gtk_window_get_focus_visible(window.cast()) != 0 { return false }
            if !stats.widget.isVisible { session.togglePause() }
            return true
        case guint(GDK_KEY_Escape):
            guard stats.widget.isVisible else { return false }
            showStats(false)
            return true
        default:
            return false
        }
    }

    private func toggleSound() {
        session.soundOn.toggle()
        if !session.soundOn { mixer.silence() }
    }

    private func showStats(_ show: Bool) {
        if show { stats.show() } else { stats.widget.isVisible = false }
        gtk_widget_grab_focus(board.widget)
        refresh()
    }

    private func autoFinish() {
        guard session.beginAutoFinish() else { return }
        every(milliseconds: 90) { [weak self] in self?.session.autoFinishStep() ?? false }
    }

    // MARK: - Status bar

    private func buildStatusBar() -> Widget {
        newButton = button("New Game") { [unowned self] in session.newGame() }
        gtk_widget_set_tooltip_text(newButton, "Deal a new game (Ctrl+N)")
        undoButton = button("Undo") { [unowned self] in session.undo() }
        gtk_widget_set_tooltip_text(undoButton, "Undo (Ctrl+Z)")

        drawOne = gtk_toggle_button_new_with_label("Draw 1")
        drawThree = gtk_toggle_button_new_with_label("Draw 3")
        gtk_toggle_button_set_group(drawThree.cast(), drawOne.cast())
        for (toggle, count) in [(drawOne!, 1), (drawThree!, 3)] {
            gtk_widget_set_focus_on_click(toggle, 0)
            gtk_widget_set_tooltip_text(toggle, "Changing the draw mode deals a new game")
            connect(toggle.opaque, "toggled") { [unowned self] in
                if !updating, gtk_toggle_button_get_active(toggle.cast()) != 0 { session.newGame(drawCount: count) }
            }
        }
        let drawMode = hbox(spacing: 0, drawOne, drawThree)
        drawMode.addClasses("linked")

        let names = gtk_string_list_new(nil)!
        (Difficulty.allCases.map(\.title) + ["Random deal"]).forEach { gtk_string_list_append(names, $0) }
        levels = gtk_drop_down_new(names, nil)
        gtk_widget_set_tooltip_text(levels, "Every level's deals are proven winnable. Random deals may not be.")
        connect(levels.opaque, "notify::selected") { [unowned self] in
            if !updating { session.newGame(level: Difficulty(rawValue: Int(gtk_drop_down_get_selected(levels.opaque)))) }
        }

        soundButton = iconButton("audio-volume-high-symbolic", tooltip: "") { [unowned self] in toggleSound() }
        statsButton = button("") { [unowned self] in showStats(true) }
        gtk_widget_set_tooltip_text(statsButton, "Statistics, XP and achievements (Ctrl+Shift+S)")
        pauseButton = iconButton("media-playback-pause-symbolic", tooltip: "") { [unowned self] in session.togglePause() }

        scoreGroup = hbox(spacing: 5, label("Score", "dim"), score)
        movesGroup = hbox(spacing: 5, label("Moves", "dim"), moves)
        gtk_label_set_width_chars(time.opaque, 5)

        let bar = hbox(spacing: 10, newButton, undoButton, drawMode, levels, spacer(), soundButton, statsButton,
                       scoreGroup, movesGroup, time, pauseButton, menuButton())
        bar.addClasses("bar")
        // The bar must never dictate the window's width: a tiling desktop may give it less than it asks for.
        let scroller = gtk_scrolled_window_new()!
        gtk_scrolled_window_set_policy(scroller.opaque, GTK_POLICY_EXTERNAL, GTK_POLICY_NEVER)
        gtk_scrolled_window_set_child(scroller.opaque, bar)
        return scroller
    }

    private func menuButton() -> Widget {
        let menu = g_menu_new()!
        for section in [[("New Game", "new"), ("Restart This Deal", "restart")],
                        [("Undo", "undo"), ("Draw from Stock", "draw"), ("Auto Finish", "finish"), ("Pause / Resume", "pause")],
                        [("Statistics", "stats"), ("Sound On / Off", "sound")], [("Quit", "quit")]] {
            let part = g_menu_new()!
            for (title, action) in section { g_menu_append(part, title, "app.\(action)") }
            g_menu_append_section(menu, nil, UnsafeMutableRawPointer(part).assumingMemoryBound(to: GMenuModel.self))
        }
        let widget = gtk_menu_button_new()!
        gtk_menu_button_set_icon_name(widget.opaque, "open-menu-symbolic")
        gtk_menu_button_set_menu_model(widget.opaque, UnsafeMutableRawPointer(menu).assumingMemoryBound(to: GMenuModel.self))
        gtk_widget_set_focus_on_click(widget, 0)
        gtk_widget_set_tooltip_text(widget, "Menu")
        return widget
    }

    // MARK: - Overlays

    private func buildOverlays() -> [Widget] {
        func rule() -> Widget {
            let line = hbox(spacing: 0)
            line.addClasses("rule")
            gtk_widget_set_valign(line, GTK_ALIGN_CENTER)
            return line
        }
        let ornament = hbox(spacing: 14, rule(), label("◆", "gold", "small"), rule())
        gtk_widget_set_halign(ornament, GTK_ALIGN_CENTER)
        let resume = button("Resume", "primary", "large") { [unowned self] in session.togglePause() }
        gtk_widget_set_halign(resume, GTK_ALIGN_CENTER)
        pauseOverlay = vbox(spacing: 16, ornament, label("PAUSED", "paused", "gold", "serif"), pausedAt, resume)
        gtk_widget_set_halign(pauseOverlay, GTK_ALIGN_CENTER)
        gtk_widget_set_valign(pauseOverlay, GTK_ALIGN_CENTER)

        winContent.addClasses("panel", "win")
        gtk_widget_set_halign(winContent, GTK_ALIGN_CENTER)
        gtk_widget_set_valign(winContent, GTK_ALIGN_CENTER)
        gtk_widget_set_hexpand(winContent, 1)
        winOverlay = hbox(spacing: 0, winContent)
        winOverlay.addClasses("shade")

        bannerUndo = button("Undo") { [unowned self] in session.undo() }
        let words = vbox(spacing: 2, label("No more useful moves", "strong", align: GTK_ALIGN_START), bannerDetail)
        gtk_widget_set_hexpand(words, 1)
        let choices = hbox(spacing: 8, bannerUndo, button("Restart Deal") { [unowned self] in session.restartDeal() },
                           button("New Game", "primary") { [unowned self] in session.newGame() },
                           iconButton("window-close-symbolic", tooltip: "Keep playing") { [unowned self] in
                               session.dismissStuckWarning()
                           })
        gtk_widget_set_valign(choices, GTK_ALIGN_CENTER)
        banner = hbox(spacing: 16, words, choices)
        banner.addClasses("panel", "banner")
        gtk_widget_set_halign(banner, GTK_ALIGN_CENTER)
        gtk_widget_set_valign(banner, GTK_ALIGN_END)
        return [banner, pauseOverlay, winOverlay]
    }

    private func buildWinContent() {
        clearChildren(of: winContent)
        func add(_ widget: Widget) { gtk_box_append(winContent.cast(), widget) }
        let level = session.difficulty.map { "\($0.title) deal" } ?? "Random deal"
        add(label("♛", "crown", "gold"))
        add(label("You won!", "title", "serif"))
        add(label("\(level) · Draw \(session.drawCount)", "strong"))
        add(label("Score \(session.game.state.score) · \(session.game.state.moveCount) moves · \(formatTime(session.elapsed))",
                  "dim", "numbers"))
        if let outcome = session.lastOutcome {
            add(label("+\(outcome.xpGained) XP", "xp", "gold"))
            if let level = outcome.newLevel {
                add(label("Level \(level) reached · \(PlayerStats.rank(forLevel: level))", "strong"))
            }
            let progress = gtk_progress_bar_new()!
            gtk_progress_bar_set_fraction(progress.opaque, session.stats.levelProgress)
            add(progress)
            if !outcome.newRecords.isEmpty {
                add(label("New best: " + outcome.newRecords.joined(separator: ", "), "small", "strong"))
            }
            for achievement in outcome.newAchievements {
                add(label("Achievement unlocked: \(achievement.title)", "small"))
            }
        }
        let again = button("Play Again", "primary", "large") { [unowned self] in session.newGame() }
        let row = hbox(spacing: 12, button("Statistics", "large") { [unowned self] in showStats(true) }, again)
        gtk_widget_set_halign(row, GTK_ALIGN_CENTER)
        gtk_widget_set_margin_top(row, 6)
        add(row)
        gtk_widget_grab_focus(again) // Enter plays again
    }

    // MARK: - Keeping the window in step with the game

    private func refresh() {
        updating = true
        defer { updating = false }
        let state = session.game.state

        // Drop the less important parts of the bar as the window narrows.
        newButton.setButtonText(width < 620 ? "New" : "New Game")
        statsButton.setButtonText(width < 940 ? "Lv \(session.stats.level)"
                                              : "Lv \(session.stats.level) · \(session.stats.rank)")
        movesGroup.isVisible = width >= 860
        scoreGroup.isVisible = width >= 760
        soundButton.isVisible = width >= 700
        statsButton.isVisible = width >= 640
        undoButton.isVisible = width >= 580
        time.isVisible = width >= 520

        score.setText("\(state.score)")
        moves.setText("\(state.moveCount)")
        refreshClock()
        undoButton.isSensitive = session.canUndo
        gtk_toggle_button_set_active((session.drawCount == 3 ? drawThree : drawOne)!.cast(), 1)
        gtk_drop_down_set_selected(levels.opaque, guint(session.difficulty?.rawValue ?? Difficulty.allCases.count))
        gtk_button_set_icon_name(soundButton.cast(), session.soundOn ? "audio-volume-high-symbolic"
                                                                     : "audio-volume-muted-symbolic")
        gtk_widget_set_tooltip_text(soundButton, session.soundOn ? "Turn sound effects off" : "Turn sound effects on")
        gtk_button_set_icon_name(pauseButton.cast(), session.isPaused ? "media-playback-start-symbolic"
                                                                      : "media-playback-pause-symbolic")
        gtk_widget_set_tooltip_text(pauseButton, session.isPaused ? "Resume (Space)"
                                                                  : "Pause the clock and hide the table (Space)")
        pauseButton.isSensitive = session.canPause || session.isPaused

        pausedAt.setText("The clock is stopped at \(formatTime(session.elapsed))")
        pauseOverlay.isVisible = session.isPaused
        bannerDetail.setText(session.game.canUndo ? "Undo to try another line, or start over."
                                                  : "This deal is blocked from the start.")
        bannerUndo.isSensitive = session.canUndo
        gtk_orientable_set_orientation(banner.opaque, width < 620 ? GTK_ORIENTATION_VERTICAL : GTK_ORIENTATION_HORIZONTAL)
        banner.isVisible = session.showsStuckWarning
        if session.showsWin != winOverlay.isVisible {
            winOverlay.isVisible = session.showsWin
            if session.showsWin { buildWinContent() }
        }

        let playing = !stats.widget.isVisible
        for (name, enabled) in ["new": playing, "restart": playing, "undo": playing && session.canUndo,
                                "draw": playing && session.acceptsMoves, "finish": playing && session.canAutoFinish,
                                "pause": playing && (session.canPause || session.isPaused)] {
            g_simple_action_set_enabled(actions[name], enabled ? 1 : 0)
        }
    }

    private func refreshClock() { time.setText(formatTime(session.elapsed)) }
}

private extension UnsafeMutablePointer where Pointee == GtkWidget {
    func setButtonText(_ text: String) { gtk_button_set_label(cast(), text) }
}
