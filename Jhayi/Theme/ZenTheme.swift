import SwiftUI

/// Adaptive, WCAG-AA verified palette backed by `Assets.xcassets/Colors/` with Light, Dark,
/// and High-Contrast appearances. Zero runtime hex-string parsing.
enum ZenTheme {
    // Surfaces
    static let parchmentBg = Color("ZenBackground")
    static let cardBg = Color("ZenSurface")
    static let cardTinted = Color("ZenSurfaceTinted")
    static let cardWarm = Color("ZenSurfaceWarm")
    static let subtleSurface = Color("ZenSurfaceSubtle")
    static let cardBorder = Color("ZenBorder")
    static let cardShadow = Color("ZenShadow")

    // Inks (all >= 4.5:1 on surfaces in Light & Dark)
    static let inkPrimary = Color("ZenInkPrimary")
    static let inkSecondary = Color("ZenInkSecondary")
    static let inkMuted = Color("ZenInkMuted")

    // Semantic Actions (fill + subtle tactile bevel — bevel colors are NEVER used as text!)
    static let primaryAction = Color("ZenPrimaryAction")
    static let primaryBevel = Color("ZenPrimaryBevel")

    static let tranquilBlue = Color("ZenTranquilBlue")
    static let tranquilBevel = Color("ZenTranquilBevel")

    static let lotusGold = Color("ZenLotusGold")
    static let lotusGoldBevel = Color("ZenLotusGoldBevel")
    static let lotusGoldInk = Color("ZenLotusGoldInk")

    static let alertAccent = Color("ZenAlert")
    static let alertBevel = Color("ZenAlertBevel")

    // Lineage & Stage Accents (text-safe >= 4.5:1)
    static let lineageGreen = Color("LineageGreen")
    static let lineageAmber = Color("LineageAmber")
    static let lineageBlue = Color("LineageBlue")
    static let lineageViolet = Color("LineageViolet")

    // Eyes-Closed Sanctuary Sit Palette
    static let sitCanvas = Color("SitCanvas")
    static let sitCard = Color("SitCard")
    static let sitBorder = Color("SitBorder")
    static let sitTextPrimary = Color("SitTextPrimary")
    static let sitTextSecondary = Color("SitTextSecondary")

    static func named(_ assetName: String) -> Color {
        Color(assetName)
    }

    // Dynamic Type rounded typography helpers
    // `.caption2` bottoms out at 11pt and fails Dynamic Type legibility audits;
    // promote it to `.caption` (12pt) so all labels scale cleanly across Dynamic Type sizes.
    static func font(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let effectiveStyle: Font.TextStyle = (style == .caption2) ? .caption : style
        return .system(effectiveStyle, design: .rounded).weight(weight)
    }
}
