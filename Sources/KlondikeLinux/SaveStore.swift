import Foundation
import KlondikeCore

/// Everything the game remembers between launches.
struct SaveData: Codable, Equatable {
    var drawCount = 1
    /// `Difficulty.rawValue`, or nil for plain random deals.
    var level: Int? = Difficulty.medium.rawValue
    var soundOn = true
    var stats = PlayerStats()
    /// The game in progress, updated after every move. If the app quits mid-game it is counted as a
    /// loss at the next launch, the same as abandoning it for a new deal.
    var pending: GameResult?
}

/// Reads and writes `SaveData` as JSON in the user's data folder.
struct SaveStore {
    let url: URL

    /// `$XDG_DATA_HOME/klondike-noir/save.json`, normally `~/.local/share/klondike-noir/save.json`.
    static func standard(environment: [String: String] = ProcessInfo.processInfo.environment) -> SaveStore {
        let base: URL
        // The XDG spec says to ignore relative paths.
        if let path = environment["XDG_DATA_HOME"], path.hasPrefix("/") {
            base = URL(fileURLWithPath: path)
        } else {
            // Foundation's own lookup reads the password file and ignores $HOME.
            let home = environment["HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
                ?? FileManager.default.homeDirectoryForCurrentUser
            base = home.appendingPathComponent(".local/share")
        }
        return SaveStore(url: base.appendingPathComponent("klondike-noir/save.json"))
    }

    func load() -> SaveData {
        guard let data = try? Data(contentsOf: url) else { return SaveData() }
        if let save = try? JSONDecoder().decode(SaveData.self, from: data) { return save }
        // Unreadable: keep a copy instead of silently overwriting someone's statistics.
        let backup = url.appendingPathExtension("unreadable")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: url, to: backup)
        return SaveData()
    }

    func save(_ data: SaveData) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(data).write(to: url, options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("klondike-noir: could not save \(url.path): \(error)\n".utf8))
        }
    }
}
