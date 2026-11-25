import Testing
@testable import ThreeWhitesDesign

@Test func neutralTokensMatchSpec() {
    #expect(TWPalette.rgb(.background, .light) == RGB(hex: 0xF7F4EE))
    #expect(TWPalette.rgb(.surface, .light) == RGB(hex: 0xEFEAE1))
    #expect(TWPalette.rgb(.text, .light) == RGB(hex: 0x17150F))
    #expect(TWPalette.rgb(.textSecondary, .light) == RGB(hex: 0x6B6357))
    #expect(TWPalette.rgb(.line, .light) == RGB(hex: 0xE6DFD2))
    #expect(TWPalette.rgb(.lightOff, .light) == RGB(hex: 0xE6E0D5))
    #expect(TWPalette.rgb(.background, .dark) == RGB(hex: 0x12100C))
    #expect(TWPalette.rgb(.surface, .dark) == RGB(hex: 0x1D1A15))
    #expect(TWPalette.rgb(.text, .dark) == RGB(hex: 0xF3EFE7))
    #expect(TWPalette.rgb(.textSecondary, .dark) == RGB(hex: 0x9C9384))
    #expect(TWPalette.rgb(.line, .dark) == RGB(hex: 0x2A261F))
    #expect(TWPalette.rgb(.lightOff, .dark) == RGB(hex: 0x2C2821))
    #expect(TWPalette.rgb(.lightOn, .light) == RGB(hex: 0xFFFFFF))
    #expect(TWPalette.rgb(.lightOn, .dark) == RGB(hex: 0xFFFFFF))
}

@Test func blackOnWhiteContrastIs21() {
    #expect(abs(contrastRatio(RGB(hex: 0x000000), RGB(hex: 0xFFFFFF)) - 21) < 0.01)
}

@Test func contrastIsSymmetric() {
    let a = RGB(hex: 0x6B6357), b = RGB(hex: 0xF7F4EE)
    #expect(contrastRatio(a, b) == contrastRatio(b, a))
}

@Test(arguments: [TWTheme.light, .dark])
func textMeetsAA(theme: TWTheme) {
    for background in [TWColorToken.background, .surface] {
        for text in [TWColorToken.text, .textSecondary] {
            #expect(contrastRatio(TWPalette.rgb(text, theme), TWPalette.rgb(background, theme)) >= 4.5)
        }
    }
}

@Test(arguments: [TWTheme.light, .dark])
func dataColorsMeetGraphicsContrast(theme: TWTheme) {
    for zone in [TWColorToken.zoneFast, .zoneHeavy, .zoneNearFailure] {
        for surface in [TWColorToken.background, .surface] {
            #expect(contrastRatio(TWPalette.rgb(zone, theme), TWPalette.rgb(surface, theme)) >= 3.0)
        }
    }
}

@Test func everyTokenHasBothThemes() {
    for token in TWColorToken.allCases {
        _ = TWPalette.rgb(token, .light)
        _ = TWPalette.rgb(token, .dark)
    }
}
