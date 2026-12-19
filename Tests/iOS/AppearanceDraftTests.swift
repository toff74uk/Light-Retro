import XCTest
@testable import LightRetro

final class AppearanceDraftTests: XCTestCase {
    func testCancelLeavesAppearanceAndOtherProfileStateIntact() {
        var original = PlayerProfile(name: "Player")
        original.theme = "blue"
        original.leftHanded = true
        original.colourHex = "008CDA"
        original.showCategoryColumn = false
        original.brightness = 0.65
        var draft = AppearanceDraft(profile: original)
        draft.colourHex = "FF6025"
        draft.brightness = 1
        draft.leftHanded = false
        draft.showCategories = true
        var preview = original
        draft.apply(to: &preview)
        XCTAssertEqual(preview.colourHex, "FF6025")
        XCTAssertFalse(preview.leftHanded)
        XCTAssertEqual(original.colourHex, "008CDA")
        XCTAssertEqual(original.brightness, 0.65)
        XCTAssertEqual(original.showCategoryColumn, false)
        XCTAssertTrue(original.leftHanded)
    }

    func testSaveMergesOnlyAppearanceAndResetRestoresDefaults() throws {
        var profile = PlayerProfile(name: "Player")
        let id = profile.id
        profile.theme = "pink"
        var draft = AppearanceDraft(profile: profile)
        draft.colourHex = "EEEEEE"
        draft.strength = 0.57
        draft.brightness = 0.9
        draft.darkText = true
        draft.leftHanded = true
        draft.showCategories = false
        draft.compactTiles = false
        let favourite = UUID()
        profile.favourites.insert(favourite)
        profile.actionsOnLeft = false
        profile.hiddenSystems = [.bbc]
        draft.apply(to: &profile)
        let reopened = try JSONDecoder().decode(PlayerProfile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(AppearanceDraft(profile: reopened), draft)
        XCTAssertTrue(reopened.favourites.contains(favourite))

        AppearanceDraft().apply(to: &profile)
        XCTAssertEqual(profile.id, id)
        XCTAssertEqual(profile.theme, "orange")
        XCTAssertNil(profile.colourHex)
        XCTAssertEqual(profile.darkText, false)
        XCTAssertFalse(profile.leftHanded)
        XCTAssertEqual(profile.colourStrength, 1)
        XCTAssertEqual(profile.brightness, 1)
        XCTAssertEqual(profile.showCategoryColumn, true)
        XCTAssertEqual(profile.compactTiles, true)
        XCTAssertEqual(profile.actionsOnLeft, false)
        XCTAssertEqual(profile.hiddenSystems, [.bbc])
        XCTAssertTrue(profile.favourites.contains(favourite))
    }

    func testContrastChecksWorstSurfaceAndRecommendsClearerText() {
        let white = AppearanceContrast.luminance(red: 1, green: 1, blue: 1)
        let black = AppearanceContrast.luminance(red: 0, green: 0, blue: 0)
        XCTAssertEqual(white, 1, accuracy: 0.0001)
        XCTAssertEqual(black, 0, accuracy: 0.0001)
        XCTAssertEqual(AppearanceContrast.luminance(red: 1, green: 0, blue: 0), 0.2126, accuracy: 0.0001)
        let light = AppearanceContrast(surfaces: [white, 0.8, 0.65])
        XCTAssertTrue(light.prefersDarkText)
        XCTAssertEqual(light.white, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(light.dark, 4.5)
        let dim = AppearanceContrast(surfaces: [black, 0.05, 0.10])
        XCTAssertFalse(dim.prefersDarkText)
        XCTAssertEqual(dim.white, 7, accuracy: 0.0001)
        XCTAssertLessThan(dim.dark, 4.5)
        let mixed = AppearanceContrast(surfaces: [white, 0.16])
        XCTAssertLessThan(mixed.ratio(darkText: true), 4.5)
        XCTAssertTrue(mixed.prefersDarkText)
    }

    #if canImport(SwiftUI)
    @MainActor
    func testAdviceFollowsRenderedTileColours() {
        var profile = PlayerProfile(name: "Player")
        XCTAssertEqual(RetroPalette(profile: profile).baseHex, "FF6025")
        profile.colourHex = "EEEEEE"
        XCTAssertTrue(RetroPalette(profile: profile).contrast.prefersDarkText)
        profile.brightness = 0.3
        XCTAssertFalse(RetroPalette(profile: profile).contrast.prefersDarkText)
    }
    #endif
}
