import CGtk4
import Foundation
import KlondikeCore

/// The Statistics panel: player level and XP, per-level records, and achievements.
final class StatsPanel {
    let widget: Widget
    private let session: GameSession
    private let content = vbox(spacing: 16)
    /// Draw-mode filter: nil = both.
    private var drawFilter: Int?
    private var confirmingReset = false

    init(session: GameSession, close: @escaping () -> Void) {
        self.session = session
        self.close = close
        content.addClasses("stats")
        // Scrolls when the window is smaller than the panel, which is common in a tiled layout.
        let scroller = gtk_scrolled_window_new()!
        gtk_scrolled_window_set_propagate_natural_width(scroller.opaque, 1)
        gtk_scrolled_window_set_propagate_natural_height(scroller.opaque, 1)
        gtk_scrolled_window_set_child(scroller.opaque, content)
        scroller.addClasses("panel")
        gtk_widget_set_halign(scroller, GTK_ALIGN_CENTER)
        gtk_widget_set_valign(scroller, GTK_ALIGN_CENTER)
        for side in [gtk_widget_set_margin_top, gtk_widget_set_margin_bottom,
                     gtk_widget_set_margin_start, gtk_widget_set_margin_end] { side(scroller, 12) }
        let shade = gtk_overlay_new()!
        shade.addClasses("shade")
        gtk_overlay_add_overlay(shade.opaque, scroller)
        gtk_overlay_set_measure_overlay(shade.opaque, scroller, 0)
        widget = shade
        widget.isVisible = false
    }

    private let close: () -> Void

    func show() {
        confirmingReset = false
        rebuild()
        widget.isVisible = true
    }

    func rebuild() {
        clearChildren(of: content)
        let stats = session.stats
        [header(stats), filterRow(), records(stats), label("Achievements", "section", align: GTK_ALIGN_START),
         achievements(stats), footer()].forEach { gtk_box_append(content.cast(), $0) }
    }

    private func header(_ stats: PlayerStats) -> Widget {
        let number = vbox(spacing: 0, label("LEVEL", "tiny", "gold"), label("\(stats.level)", "number", "serif"))
        gtk_widget_set_valign(number, GTK_ALIGN_CENTER)
        gtk_widget_set_hexpand(number, 1)
        let badge = hbox(spacing: 0, number)
        badge.addClasses("badge")
        gtk_widget_set_hexpand(badge, 0) // the number fills the badge, but the badge keeps its size
        gtk_widget_set_valign(badge, GTK_ALIGN_CENTER)

        let progress = gtk_progress_bar_new()!
        gtk_progress_bar_set_fraction(progress.opaque, stats.levelProgress)
        let middle = vbox(spacing: 6, label(stats.rank, "title", "serif", align: GTK_ALIGN_START), progress,
                          label("\(stats.xp) XP · \(stats.xpToNextLevel) XP to level \(stats.level + 1)",
                                "small", "dim", "numbers", align: GTK_ALIGN_START))
        gtk_widget_set_hexpand(middle, 1)
        let totals = vbox(spacing: 2, label("\(stats.overall.won) of \(stats.overall.played) won", "strong",
                                            align: GTK_ALIGN_END),
                          label("\(stats.achievements.count) of \(Achievement.all.count) achievements",
                                "small", "dim", align: GTK_ALIGN_END))
        gtk_widget_set_valign(totals, GTK_ALIGN_CENTER)
        return hbox(spacing: 16, badge, middle, totals)
    }

    private func filterRow() -> Widget {
        let row = hbox(spacing: 6, label("Records", "section"), spacer())
        for (title, value) in [("All", nil), ("Draw 1", 1), ("Draw 3", 3)] as [(String, Int?)] {
            let choice = button(title) { [unowned self] in
                drawFilter = value
                // Not from inside the click: rebuilding destroys the button being clicked.
                later { self.rebuild() }
            }
            if value == drawFilter { choice.addClasses("primary") }
            gtk_box_append(row.cast(), choice)
        }
        return row
    }

    private func records(_ stats: PlayerStats) -> Widget {
        let grid = gtk_grid_new()!
        grid.addClasses("table")
        gtk_grid_set_column_spacing(grid.cast(), 18)
        gtk_grid_set_row_spacing(grid.cast(), 6)
        func add(_ cells: [String], row: Int32, _ classes: String...) {
            for (i, text) in cells.enumerated() {
                let cell = label(text, "numbers", align: i == 0 ? GTK_ALIGN_START : GTK_ALIGN_END)
                classes.forEach { cell.addClasses($0) }
                gtk_widget_set_hexpand(cell, 1)
                gtk_grid_attach(grid.cast(), cell, Int32(i), row, 1, 1)
            }
        }
        func divider(row: Int32) {
            gtk_grid_attach(grid.cast(), gtk_separator_new(GTK_ORIENTATION_HORIZONTAL), 0, row, 9, 1)
        }
        func values(_ title: String, _ b: StatsBucket) -> [String] {
            func time(_ seconds: Int?) -> String { seconds.map { formatTime(TimeInterval($0)) } ?? "–" }
            return [title, "\(b.played)", "\(b.won)",
                    b.played == 0 ? "–" : "\(Int((b.winRate * 100).rounded()))%",
                    "\(b.currentStreak)", "\(b.bestStreak)", time(b.bestSeconds), time(b.averageWinSeconds),
                    b.won == 0 ? "–" : "\(b.bestScore)"]
        }
        add(["Level", "Played", "Won", "Win %", "Streak", "Best streak", "Fastest", "Average", "High score"],
            row: 0, "small", "strong", "dim")
        divider(row: 1)
        var row: Int32 = 2
        for level in Difficulty.allCases.map(Optional.some) + [nil] {
            let bucket = stats.bucket(drawCount: drawFilter, level: .some(level?.rawValue))
            add(values(level?.title ?? "Random deals", bucket), row: row, bucket.played == 0 ? "dim" : "normal")
            row += 1
        }
        divider(row: row)
        add(values("All games", stats.bucket(drawCount: drawFilter, level: .none)), row: row + 1, "strong")
        return grid
    }

    /// What each medal says. Plain text, so it doesn't depend on an icon theme.
    private static let medals = ["firstWin": "1st", "noUndo": "0↶", "quick": "3m", "streak5": "5×", "drawThree": "D3",
                                 "expert": "EX", "grandmaster": "GM", "allLevels": "6/6", "devoted": "100",
                                 "hundredWins": "C"]

    private func achievements(_ stats: PlayerStats) -> Widget {
        let grid = gtk_grid_new()!
        gtk_grid_set_column_spacing(grid.cast(), 12)
        gtk_grid_set_row_spacing(grid.cast(), 10)
        gtk_grid_set_column_homogeneous(grid.cast(), 1)
        for (i, achievement) in Achievement.all.enumerated() {
            let unlocked = stats.achievements.contains(achievement.id)
            let text = label(Self.medals[achievement.id] ?? "★")
            gtk_widget_set_hexpand(text, 1)
            let medal = hbox(spacing: 0, text)
            medal.addClasses("medal")
            gtk_widget_set_hexpand(medal, 0)
            medal.setClass("unlocked", unlocked)
            gtk_widget_set_valign(medal, GTK_ALIGN_CENTER)
            let words = vbox(spacing: 1, label(achievement.title, "strong", align: GTK_ALIGN_START),
                             label(achievement.detail, "small", "dim", align: GTK_ALIGN_START))
            let item = hbox(spacing: 10, medal, words)
            item.setClass("locked", !unlocked)
            gtk_grid_attach(grid.cast(), item, Int32(i % 2), Int32(i / 2), 1, 1)
        }
        return grid
    }

    private func footer() -> Widget {
        func ask(_ on: Bool) {
            confirmingReset = on
            later { self.rebuild() }
        }
        if confirmingReset {
            return hbox(spacing: 8, label("Reset all statistics, XP and achievements? This can't be undone."),
                        spacer(), button("Cancel") { ask(false) },
                        button("Reset Everything", "danger") { [unowned self] in
                            session.resetStats()
                            ask(false)
                        })
        }
        return hbox(spacing: 8, button("Reset Statistics…") { ask(true) }, spacer(),
                    button("Done", "primary") { [unowned self] in close() })
    }

    private func later(_ run: @escaping () -> Void) {
        every(milliseconds: 0) {
            run()
            return false
        }
    }
}
