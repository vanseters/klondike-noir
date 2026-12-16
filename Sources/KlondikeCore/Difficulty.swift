/// Difficulty levels. The rules are the same at every level; what changes is the deal.
/// Every deal at every level has been proven winnable by `Solver`, and deals are sorted into
/// levels by how much searching the solver needed to find the win (see `DealLibrary`).
public enum Difficulty: Int, CaseIterable, Identifiable, Sendable {
    case easy, medium, hard, expert, master, grandmaster

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .easy: return "Easy"
        case .medium: return "Medium"
        case .hard: return "Hard"
        case .expert: return "Expert"
        case .master: return "Master"
        case .grandmaster: return "Grandmaster"
        }
    }

    /// Upper bound (exclusive) of solver effort for each level, as a share of rated deals, from easiest.
    /// Easy is the easiest 30%, Grandmaster the hardest 5%.
    public static let percentileCutoffs: [Double] = [0.30, 0.55, 0.75, 0.88, 0.95, 1.0]
}
