//
//  SomaMark.swift
//  SomaUI
//

import SwiftUI

/// Perf's mark: an open ring with a dot in the gap.
///
/// Drawn from a path rather than shipped as an image, so it wears the ink of the
/// theme it sits in and stays sharp at any size on every platform the package
/// builds for.
public struct SomaMark: View {
    /// Where the mark sits, which decides its size and its ink.
    public enum Role: Sendable {
        /// On its own: the size of a glyph, in the primary ink.
        case standard
        /// Beside a caption, signing what Soma wrote: caption sized, in the
        /// accent, which is the mark's own colour on the website.
        case caption
    }

    private let accessibilityLabel: LocalizedStringResource
    private let role: Role
    private let fixedSide: CGFloat?

    @Environment(\.somaTheme) private var theme

    public init(accessibilityLabel: LocalizedStringResource, role: Role = .standard) {
        self.accessibilityLabel = accessibilityLabel
        self.role = role
        self.fixedSide = nil
    }

    /// The mark in the primary ink at `side` points, drawn at that size rather
    /// than scaled up from a glyph, so it stays sharp as a hero.
    public init(accessibilityLabel: LocalizedStringResource, side: CGFloat) {
        self.accessibilityLabel = accessibilityLabel
        self.role = .standard
        self.fixedSide = side
    }

    public var body: some View {
        SomaMarkShape()
            .fill(ink, style: FillStyle(eoFill: true))
            .frame(width: side, height: side)
            .accessibilityElement()
            .accessibilityLabel(Text(accessibilityLabel))
            .accessibilityAddTraits(.isImage)
    }

    private var side: CGFloat {
        if let fixedSide { return fixedSide }
        return switch role {
        case .standard: theme.metrics.markSize
        case .caption: theme.metrics.markCaptionSize
        }
    }

    private var ink: Color {
        switch role {
        case .standard: theme.colors.inkPrimary.color
        case .caption: theme.colors.accent.color
        }
    }
}

/// The mark's outline, fitted to the largest square the rect holds and centred
/// in it, so a frame of the wrong proportions never stretches the arms.
struct SomaMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let scale = side / Self.box
        let placement = CGAffineTransform(
            translationX: rect.midX - side / 2,
            y: rect.midY - side / 2
        )
        .scaledBy(x: scale, y: scale)

        return (Self.outline ?? Path()).applying(placement)
    }

    /// Edge of the square the trace is drawn on.
    static let box: CGFloat = 100

    /// Parsed once, the first time a mark is drawn.
    static let outline = path(from: trace)

    /// Perf's own mark, not Soma's (see TRADEMARKS.md): an open ring with a dot in
    /// the gap, on a 100 by 100 box. `soma.mark.svg` in the app's asset catalog
    /// draws the same path.
    static let trace = "M99.51 43.04C102.51 64.33 91.55 85.15 72.31 94.75C53.07 104.34 29.85 100.56 14.64 85.36C-0.56 70.15 -4.34 46.93 5.25 27.69C14.85 8.45 35.67 -2.51 56.96 0.49C61.33 1.10 64.38 5.15 63.77 9.52C63.15 13.90 59.11 16.95 54.73 16.33C40.25 14.30 26.10 21.74 19.57 34.83C13.05 47.91 15.62 63.70 25.96 74.04C36.30 84.38 52.09 86.95 65.17 80.43C78.26 73.90 85.70 59.75 83.67 45.27C83.05 40.89 86.10 36.85 90.48 36.23C94.85 35.62 98.90 38.67 99.51 43.04ZM88.20 20.30C88.20 25.00 84.39 28.80 79.70 28.80C75.00 28.80 71.20 25.00 71.20 20.30C71.20 15.61 75.00 11.80 79.70 11.80C84.39 11.80 88.20 15.61 88.20 20.30Z"

    /// Reads the three commands the trace is written in: `M`, `C` and `Z`, all
    /// absolute.
    ///
    /// Anything else returns `nil` rather than half a mark, so a new trace that
    /// reaches for another command fails a test instead of drawing wrong.
    static func path(from data: String) -> Path? {
        let scanner = Scanner(string: data)
        scanner.charactersToBeSkipped = .whitespacesAndNewlines.union(CharacterSet(charactersIn: ","))

        func point() -> CGPoint? {
            guard let x = scanner.scanDouble(), let y = scanner.scanDouble() else { return nil }
            return CGPoint(x: x, y: y)
        }

        var path = Path()
        while let command = scanner.scanCharacter() {
            switch command {
            case "M":
                guard let start = point() else { return nil }
                path.move(to: start)
            case "C":
                // One C may carry several segments in a row, three points each.
                while let control1 = point() {
                    guard let control2 = point(), let end = point() else { return nil }
                    path.addCurve(to: end, control1: control1, control2: control2)
                }
            case "Z":
                path.closeSubpath()
            default:
                return nil
            }
        }
        return path
    }
}

#Preview("Mark") {
    ZStack {
        SomaPreviewBackdrop()
        VStack(spacing: 16) {
            SomaMark(accessibilityLabel: "Soma")
            SomaMark(accessibilityLabel: "Soma", role: .caption)
        }
    }
}
