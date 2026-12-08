import Foundation

/// A Camelot wheel position, e.g. `8A` (A minor) or `8B` (C major).
public struct Camelot: Hashable, Sendable, CustomStringConvertible {
    public let number: Int   // 1…12
    public let isMajor: Bool // B = major, A = minor

    public init?(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard let letter = trimmed.last, letter == "A" || letter == "B",
              let number = Int(trimmed.dropLast()), (1...12).contains(number) else { return nil }
        self.number = number
        self.isMajor = letter == "B"
    }

    public init(number: Int, isMajor: Bool) {
        self.number = ((number - 1) % 12 + 12) % 12 + 1
        self.isMajor = isMajor
    }

    public var description: String { "\(number)\(isMajor ? "B" : "A")" }

    /// Same key, ±1 on the wheel (same mode), or the relative major/minor.
    public func isCompatible(with other: Camelot) -> Bool {
        if self == other { return true }
        if number == other.number { return true } // relative major/minor
        guard isMajor == other.isMajor else { return false }
        let diff = abs(number - other.number)
        return diff == 1 || diff == 11
    }
}
