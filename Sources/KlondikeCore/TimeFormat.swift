import Foundation

/// m:ss, or h:mm:ss from an hour up.
public func formatTime(_ seconds: TimeInterval) -> String {
    let total = Int(seconds)
    return total >= 3600
        ? String(format: "%d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
        : String(format: "%d:%02d", total / 60, total % 60)
}
