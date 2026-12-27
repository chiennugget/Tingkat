import Foundation

/// Rounds halves up, like JavaScript's Math.round: -2.5 becomes -2, where Swift's own rounding gives -3.
/// The web app and this one must show the same numbers for the same diary.
public func roundHalfUp(_ value: Double) -> Double {
    let floor = value.rounded(.down)
    return value - floor >= 0.5 ? floor + 1 : floor
}

/// One decimal place, rounded like the web app.
public func round1(_ value: Double) -> Double {
    roundHalfUp(value * 10) / 10
}

extension Date {
    /// Milliseconds since 1970: how the shared diary format stores every time.
    public var milliseconds: Double { (timeIntervalSince1970 * 1000).rounded(.down) }
}

extension Sequence {
    /// Sorts, keeping the original order of equal items. Swift doesn't promise that; the web app relies on it.
    func stablySorted(by precedes: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { precedes($0.element, $1.element) || (!precedes($1.element, $0.element) && $0.offset < $1.offset) }
            .map(\.element)
    }
}
