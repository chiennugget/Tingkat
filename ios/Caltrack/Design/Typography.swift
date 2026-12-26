import SwiftUI

/// Nunito in the app's few sizes. All grow with the phone's text size.
extension Font {
    /// The one big number on a card.
    static let hero = nunito(.black, 46, .largeTitle)
    static let screenTitle = nunito(.black, 28, .title)
    static let sectionTitle = nunito(.black, 19, .title3)
    static let figure = nunito(.black, 18, .headline)
    static let itemName = nunito(.extraBold, 16, .callout)
    static let copy = nunito(.bold, 16, .callout)
    static let button = nunito(.black, 16, .callout)
    static let detail = nunito(.bold, 13, .footnote)
    static let tabLabel = nunito(.extraBold, 12, .caption)

    private enum Face: String {
        case bold = "Bold", extraBold = "ExtraBold", black = "Black"
    }

    private static func nunito(_ face: Face, _ size: CGFloat, _ style: TextStyle) -> Font {
        .custom("Nunito-\(face.rawValue)", size: size, relativeTo: style)
    }
}

extension Double {
    /// "1,357"
    var whole: String { formatted(.number.precision(.fractionLength(0))) }
    /// "3.5", or "22" when there is nothing after the point.
    var grams: String { formatted(.number.precision(.fractionLength(0...1))) }
}
