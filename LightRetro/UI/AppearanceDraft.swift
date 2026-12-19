import Foundation

/// Only appearance is committed. A profile's games, favourites, controller
/// preferences and other settings may have changed while this screen was open.
struct AppearanceDraft: Equatable {
    var theme = "orange"
    var colourHex: String?
    var strength = 1.0
    var brightness = 1.0
    var darkText = false
    var leftHanded = false
    var compactTiles = true
    var showCategories = true

    init() {}

    init(profile: PlayerProfile) {
        theme = profile.theme
        colourHex = profile.colourHex
        strength = min(1, max(0, profile.colourStrength ?? 1))
        brightness = min(1, max(0.3, profile.brightness ?? 1))
        darkText = profile.darkText ?? false
        leftHanded = profile.leftHanded
        compactTiles = profile.compactTiles ?? true
        showCategories = profile.showCategoryColumn ?? true
    }

    func apply(to profile: inout PlayerProfile) {
        profile.theme = theme
        profile.colourHex = colourHex
        profile.colourStrength = strength
        profile.brightness = brightness
        profile.darkText = darkText
        profile.leftHanded = leftHanded
        profile.compactTiles = compactTiles
        profile.showCategoryColumn = showCategories
    }
}

struct AppearanceContrast {
    let white: Double
    let dark: Double

    static func luminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ component: Double) -> Double {
            let value = min(1, max(0, component))
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    // Score the least legible of the background, regular tiles and selection.
    // A good result on the background alone can hide unreadable selected text.
    init(surfaces: [Double]) {
        let ink = Self.luminance(red: 0.06, green: 0.06, blue: 0.06)
        white = 1.05 / ((surfaces.max() ?? 1) + 0.05)
        dark = surfaces.map { (max($0, ink) + 0.05) / (min($0, ink) + 0.05) }.min() ?? 1
    }

    var prefersDarkText: Bool { dark > white }
    func ratio(darkText: Bool) -> Double { darkText ? dark : white }
}
