import KlondikeCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: GameModel

    var body: some View {
        VStack(spacing: 0) {
            BoardView()
            StatusBar()
        }
        .background(NoirTable())
        .preferredColorScheme(.dark)
        .tint(Palette.gold)
        .overlay {
            if model.isWon && !model.isAutoFinishing {
                WinOverlay()
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if model.showsStuckWarning {
                StuckBanner()
                    .padding(.bottom, 64) // sits just above the status bar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.isWon && !model.isAutoFinishing)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: model.showsStuckWarning)
        .sheet(isPresented: $model.showingStats) {
            StatsView().environmentObject(model)
        }
    }
}

/// The table: black baize under a single overhead spotlight, with a faint Art Deco pinstripe.
struct NoirTable: View {
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Palette.tableDark
                RadialGradient(colors: [Palette.tableLight, Palette.tableMid, Palette.tableDark],
                               center: UnitPoint(x: 0.5, y: 0.32),
                               startRadius: 0, endRadius: max(size.width, size.height) * 0.75)
                Canvas { context, canvasSize in
                    var stripes = Path()
                    var x: CGFloat = 0
                    while x < canvasSize.width {
                        stripes.move(to: CGPoint(x: x, y: 0))
                        stripes.addLine(to: CGPoint(x: x, y: canvasSize.height))
                        x += 9
                    }
                    context.stroke(stripes, with: .color(.white.opacity(0.018)), lineWidth: 1)
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Round gold button shown on the table when the game can finish itself.
struct AutoFinishButton: View {
    let width: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: width * 0.04) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: width * 0.2, weight: .semibold))
                Text("Auto\nFinish")
                    .font(.system(size: max(9, width * 0.1), weight: .semibold))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Palette.ink)
            .frame(width: width * 0.72, height: width * 0.72)
            .background(Circle().fill(Palette.gold))
            .overlay(Circle().strokeBorder(Palette.paper.opacity(0.6), lineWidth: 1))
            .shadow(color: Palette.gold.opacity(0.45), radius: width * 0.1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Play every remaining card to the foundations (⌘F)")
    }
}

struct DragState {
    let pile: PileID
    let index: Int
    var translation: CGSize
    var target: PileID?
}

@MainActor
final class DragController: ObservableObject {
    @Published var drag: DragState?
}

struct BoardView: View {
    @EnvironmentObject private var model: GameModel

    /// Drag state lives in a small ObservableObject rather than `@State`: on recent SDKs `@State` is a
    /// macro whose plugin ships only with full Xcode, so this keeps the app buildable with the
    /// Command Line Tools alone.
    @StateObject private var dragController = DragController()

    private var drag: DragState? {
        get { dragController.drag }
        nonmutating set { dragController.drag = newValue }
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = BoardLayout(size: geometry.size)
            let state = model.game.state
            let placements = layout.placements(for: state, drawCount: model.drawCount)

            ZStack {
                ForEach(slotPiles, id: \.self) { pile in
                    SlotView(pile: pile, width: layout.cardWidth,
                             canRecycle: pile == .stock && !state.waste.isEmpty)
                        .overlay {
                            if let target = drag?.target, target == pile, state[pile].isEmpty {
                                RoundedRectangle(cornerRadius: layout.cardWidth * 0.08)
                                    .strokeBorder(Palette.gold, lineWidth: 3)
                            }
                        }
                        .onTapGesture { if pile == .stock { model.draw() } }
                        .position(layout.slotCenter(pile))
                        .zIndex(-1)
                }

                ForEach(placements) { placement in
                    let dragged = isDragged(placement)
                    CardView(card: placement.card, width: layout.cardWidth,
                             isHighlighted: isDropHighlight(placement, state: state))
                        .scaleEffect(dragged ? 1.04 : 1)
                        .onTapGesture { model.tap(placement.pile, index: placement.index) }
                        .gesture(dragGesture(for: placement, layout: layout))
                        .offset(dragged ? drag!.translation : .zero)
                        .position(placement.center)
                        .zIndex(zIndex(for: placement, dragged: dragged))
                }

                // Auto Finish sits on the table between the waste and the first foundation.
                if model.game.canAutoFinish && !model.isAutoFinishing {
                    AutoFinishButton(width: layout.cardWidth) { model.autoFinish() }
                        .position(x: layout.columnX(2) + layout.cardWidth * 0.14, y: layout.topRowY)
                        .zIndex(3000)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.game.canAutoFinish)
            .frame(width: geometry.size.width, height: geometry.size.height)
            .coordinateSpace(name: "board")
        }
    }

    private var slotPiles: [PileID] {
        [.stock, .waste] + PileID.allFoundations + PileID.allTableaus
    }

    private func isDragged(_ p: Placement) -> Bool {
        guard let drag else { return false }
        return drag.pile == p.pile && p.index >= drag.index
    }

    /// Outline the top card of the pile the drag would land on.
    private func isDropHighlight(_ p: Placement, state: TableState) -> Bool {
        guard let target = drag?.target, target == p.pile else { return false }
        return p.index == state[target].count - 1
    }

    private func zIndex(for p: Placement, dragged: Bool) -> Double {
        if dragged { return 2000 + Double(p.index) }
        if model.recentlyMoved.contains(p.card.id) { return 1000 + p.z }
        return p.z
    }

    private func dragGesture(for placement: Placement, layout: BoardLayout) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("board"))
            .onChanged { value in
                if drag == nil {
                    guard !model.isAutoFinishing,
                          model.game.canPickUp(from: placement.pile, index: placement.index) else { return }
                    drag = DragState(pile: placement.pile, index: placement.index, translation: .zero)
                }
                guard var current = drag, current.pile == placement.pile, current.index == placement.index
                else { return }
                current.translation = value.translation
                current.target = target(for: placement, translation: value.translation, layout: layout)
                drag = current
            }
            .onEnded { value in
                guard let current = drag, current.pile == placement.pile, current.index == placement.index
                else { return }
                let destination = target(for: placement, translation: value.translation, layout: layout)
                withAnimation(GameModel.moveAnimation) {
                    if let destination {
                        model.move(from: current.pile, index: current.index, to: destination)
                    }
                    drag = nil
                }
            }
    }

    private func target(for placement: Placement, translation: CGSize, layout: BoardLayout) -> PileID? {
        let center = CGPoint(x: placement.center.x + translation.width,
                             y: placement.center.y + translation.height)
        let game = model.game
        return layout.dropTarget(for: layout.rect(centeredAt: center), state: game.state) {
            game.canMove(from: placement.pile, index: placement.index, to: $0)
        }
    }
}

struct StatusBar: View {
    @EnvironmentObject private var model: GameModel

    var body: some View {
        HStack(spacing: 14) {
            Button {
                model.newGame()
            } label: {
                Label("New Game", systemImage: "arrow.triangle.2.circlepath")
            }
            Button {
                model.undo()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)

            Picker("Draw", selection: Binding(get: { model.drawCount },
                                              set: { model.newGame(drawCount: $0) })) {
                Text("Draw 1").tag(1)
                Text("Draw 3").tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 130)
            .help("Changing the draw mode deals a new game")

            Picker("Level", selection: Binding(get: { model.difficulty },
                                               set: { model.newGame(difficulty: $0) })) {
                ForEach(Difficulty.allCases) { level in
                    Text(level.title).tag(Difficulty?.some(level))
                }
                Divider()
                Text("Random deal").tag(Difficulty?.none)
            }
            .labelsHidden()
            .fixedSize()
            .help("Every level's deals are proven winnable. Random deals may not be.")

            Spacer()

            Button {
                model.soundOn.toggle()
            } label: {
                Image(systemName: model.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .frame(width: 18)
            }
            .help(model.soundOn ? "Turn sound effects off" : "Turn sound effects on")

            Button {
                model.showingStats = true
            } label: {
                Label("Lv \(model.stats.level) · \(model.stats.rank)", systemImage: "chart.bar.xaxis")
            }
            .help("Statistics, XP and achievements")

            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 18) {
                    stat("Score", "\(model.game.state.score)")
                    stat("Moves", "\(model.game.state.moveCount)")
                    stat("Time", formatTime(model.elapsed(at: context.date)))
                }
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(title).foregroundStyle(.secondary)
            Text(value).monospacedDigit().fontWeight(.semibold)
        }
    }
}

/// Shown when no useful move is left. Non-blocking: the board stays usable underneath.
struct StuckBanner: View {
    @EnvironmentObject private var model: GameModel

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(Palette.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text("No more useful moves")
                    .font(.headline)
                Text(model.game.canUndo ? "Undo to try another line, or start over."
                                        : "This deal is blocked from the start.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button("Undo") { model.undo() }
                .disabled(!model.canUndo)
            Button("Restart Deal") { model.restartDeal() }
            Button("New Game") { model.newGame() }
                .keyboardShortcut(.defaultAction)
            Button {
                model.dismissStuckWarning()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Keep playing")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 720)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
        .padding(.horizontal, 20)
    }
}

struct WinOverlay: View {
    @EnvironmentObject private var model: GameModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Palette.gold)
                Text("You won!")
                    .font(.system(size: 34, weight: .bold, design: .serif))
                Text(model.difficulty.map { "\($0.title) deal · Draw \(model.drawCount)" } ?? "Random deal · Draw \(model.drawCount)")
                    .font(.headline)
                Text("Score \(model.game.state.score) · \(model.game.state.moveCount) moves · "
                     + formatTime(model.elapsed(at: Date())))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if let outcome = model.lastOutcome {
                    WinRewards(outcome: outcome, stats: model.stats)
                }
                HStack(spacing: 12) {
                    Button("Statistics") { model.showingStats = true }
                        .controlSize(.large)
                    Button("Play Again") { model.newGame() }
                        .keyboardShortcut(.defaultAction)
                        .controlSize(.large)
                }
                .padding(.top, 6)
            }
            .padding(36)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(radius: 24)
        }
    }
}

/// XP earned, level-ups, new personal bests and achievements, shown on the win screen.
struct WinRewards: View {
    let outcome: RecordOutcome
    let stats: PlayerStats

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("+\(outcome.xpGained) XP")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.gold)
                if let level = outcome.newLevel {
                    Text("Level \(level) reached · \(PlayerStats.rank(forLevel: level))")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Palette.gold.opacity(0.25), in: Capsule())
                }
            }
            ProgressView(value: stats.levelProgress)
                .tint(Palette.gold)
                .frame(width: 260)
            if !outcome.newRecords.isEmpty {
                Text("New best: " + outcome.newRecords.joined(separator: ", "))
                    .font(.subheadline.weight(.semibold))
            }
            ForEach(outcome.newAchievements) { achievement in
                Label("Achievement unlocked: \(achievement.title)", systemImage: achievement.symbol)
                    .font(.subheadline)
            }
        }
        .padding(.vertical, 4)
    }
}

func formatTime(_ seconds: TimeInterval) -> String {
    let total = Int(seconds)
    return total >= 3600
        ? String(format: "%d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
        : String(format: "%d:%02d", total / 60, total % 60)
}
