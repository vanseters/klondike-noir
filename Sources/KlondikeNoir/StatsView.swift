import KlondikeCore
import SwiftUI

/// The Statistics window: player level and XP, per-level records, and achievements.
struct StatsView: View {
    @EnvironmentObject private var model: GameModel

    private var drawFilter: Int? { model.statsDrawFilter == 0 ? nil : model.statsDrawFilter }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LevelHeader(stats: model.stats)

            HStack {
                Text("Records").font(.title3.weight(.semibold))
                Spacer()
                Picker("Draw mode", selection: $model.statsDrawFilter) {
                    Text("All").tag(0)
                    Text("Draw 1").tag(1)
                    Text("Draw 3").tag(3)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
            recordsTable

            Text("Achievements").font(.title3.weight(.semibold))
            achievementsGrid

            HStack {
                Button("Reset Statistics…", role: .destructive) { model.confirmingStatsReset = true }
                Spacer()
                Button("Done") { model.showingStats = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 760)
        .confirmationDialog("Reset all statistics, XP and achievements?",
                            isPresented: $model.confirmingStatsReset) {
            Button("Reset Everything", role: .destructive) { model.resetStats() }
        } message: {
            Text("This can't be undone.")
        }
    }

    private struct Row {
        let title: String
        /// See `PlayerStats.key`: .none = every level, .some(nil) = random deals only.
        let level: Int??
    }

    private var rows: [Row] {
        var result = Difficulty.allCases.map { Row(title: $0.title, level: .some(.some($0.rawValue))) }
        result.append(Row(title: "Random deals", level: .some(.none)))
        result.append(Row(title: "All games", level: .none))
        return result
    }

    private var recordsTable: some View {
        Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 7) {
            GridRow {
                Text("Level").gridColumnAlignment(.leading)
                Text("Played"); Text("Won"); Text("Win %"); Text("Streak"); Text("Best streak")
                Text("Fastest"); Text("Average"); Text("High score")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(rows, id: \.title) { row in
                let b = model.stats.bucket(drawCount: drawFilter, level: row.level)
                GridRow {
                    Text(row.title)
                        .fontWeight(row.level == nil ? .semibold : .regular)
                        .gridColumnAlignment(.leading)
                    Text("\(b.played)")
                    Text("\(b.won)")
                    Text(b.played == 0 ? "–" : "\(Int((b.winRate * 100).rounded()))%")
                    Text("\(b.currentStreak)")
                    Text("\(b.bestStreak)")
                    Text(b.bestSeconds.map { formatTime(TimeInterval($0)) } ?? "–")
                    Text(b.averageWinSeconds.map { formatTime(TimeInterval($0)) } ?? "–")
                    Text(b.won == 0 ? "–" : "\(b.bestScore)")
                }
                .monospacedDigit()
                .foregroundStyle(b.played == 0 ? .secondary : .primary)
                if row.title == "Random deals" {
                    Divider().gridCellUnsizedAxes(.horizontal)
                }
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var achievementsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                  alignment: .leading, spacing: 10) {
            ForEach(Achievement.all) { achievement in
                let unlocked = model.stats.achievements.contains(achievement.id)
                HStack(spacing: 10) {
                    Image(systemName: achievement.symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .foregroundStyle(unlocked ? Palette.ink : Color.secondary)
                        .background(Circle().fill(unlocked ? Palette.gold : Color.secondary.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(achievement.title).fontWeight(.semibold)
                        Text(achievement.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .opacity(unlocked ? 1 : 0.55)
            }
        }
    }
}

/// Player level badge, rank title and XP progress bar.
struct LevelHeader: View {
    let stats: PlayerStats

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Palette.ink)
                Circle().strokeBorder(Palette.gold, lineWidth: 3)
                VStack(spacing: -2) {
                    Text("LEVEL").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.gold)
                    Text("\(stats.level)").font(.system(size: 26, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: 6) {
                Text(stats.rank).font(.system(size: 22, weight: .bold, design: .serif))
                ProgressView(value: stats.levelProgress)
                    .tint(Palette.gold)
                Text("\(stats.xp) XP · \(stats.xpToNextLevel) XP to level \(stats.level + 1)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(stats.overall.won) of \(stats.overall.played) won")
                    .font(.headline)
                    .monospacedDigit()
                Text("\(stats.achievements.count) of \(Achievement.all.count) achievements")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
