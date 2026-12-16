import CoreGraphics

enum ScanZoom {
    /// Long-focus main lenses start zoomed so the card can sit where they focus.
    static func initial(distanceMM: Int, limit: CGFloat) -> CGFloat {
        distanceMM >= 150 && limit >= 1.5 ? 1.5 : 1
    }

    /// The device factor for a zoom requested relative to the main lens, capped at 2x.
    static func factor(_ requested: CGFloat, base: CGFloat, minimum: CGFloat, maximum: CGFloat) -> CGFloat {
        min(maximum, max(minimum, base * min(2, max(1, requested))))
    }
}
