/// Built-in, pre-rated deals for each difficulty level.
///
/// Each seed reproduces a deal through `KlondikeGame(drawCount:seed:)`. The tables in
/// `DealLibraryData.swift` were produced offline by running `Solver.analyze` on thousands of random
/// deals, keeping only those it proved winnable, and sorting them into levels by search effort
/// (positions explored) using `Difficulty.percentileCutoffs`.
public enum DealLibrary {
    public static func seeds(drawCount: Int, difficulty: Difficulty) -> [UInt64] {
        let table = drawCount == 3 ? DealLibraryData.drawThree : DealLibraryData.drawOne
        return table[difficulty.rawValue]
    }

    /// A random seed for the level, avoiding `excluding` (normally the deal just played) when possible.
    public static func randomSeed(drawCount: Int, difficulty: Difficulty, excluding: UInt64? = nil) -> UInt64? {
        var rng = SystemRandomNumberGenerator()
        return randomSeed(drawCount: drawCount, difficulty: difficulty, excluding: excluding, using: &rng)
    }

    public static func randomSeed(drawCount: Int, difficulty: Difficulty, excluding: UInt64?,
                                  using rng: inout some RandomNumberGenerator) -> UInt64? {
        let all = seeds(drawCount: drawCount, difficulty: difficulty)
        let choices = all.count > 1 ? all.filter { $0 != excluding } : all
        return choices.randomElement(using: &rng)
    }
}
