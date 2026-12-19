import SwiftUI

struct AppearanceView: View {
    @EnvironmentObject private var store: LibraryStore

    var body: some View {
        AppearanceEditor(profile: store.profile)
            .id(store.profile.id)
    }
}

private struct AppearanceEditor: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: AppearanceDraft
    private let player: UUID

    init(profile: PlayerProfile) {
        player = profile.id
        _draft = State(initialValue: AppearanceDraft(profile: profile))
    }

    private var previewProfile: PlayerProfile {
        var profile = store.profile
        draft.apply(to: &profile)
        return profile
    }

    var body: some View {
        let profile = previewProfile
        let palette = RetroPalette(profile: profile)
        VStack(spacing: 0) {
            GeometryReader { geometry in
                let narrow = geometry.size.width < 600
                let left = min(420, geometry.size.width * (narrow ? 0.50 : 0.52))
                let padding: CGFloat = narrow ? 8 : 12
                HStack(alignment: .top, spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            colourChoices(hex: palette.baseHex, width: left - 2 * padding)
                            adjustment("Colour strength", value: $draft.strength, range: 0...1)
                            adjustment("Brightness", value: $draft.brightness, range: 0.3...1)
                            textChoice
                            Divider()
                            Text("Layout").font(.headline)
                            Toggle("Left-handed navigation", isOn: $draft.leftHanded)
                            Toggle("Compact game tiles", isOn: $draft.compactTiles)
                            Toggle("Show categories column", isOn: $draft.showCategories)
                            Divider()
                            Button {
                                draft = AppearanceDraft()
                            } label: {
                                Label("Reset appearance", systemImage: "arrow.counterclockwise")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("appearance-reset")
                            .accessibilityHint("Preview the original colours and layout. Save to keep them.")
                        }
                        .font(.subheadline)
                        .padding(padding)
                    }
                    .frame(width: left)
                    Divider()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Library preview").font(.headline)
                            LibraryAppearancePreview(profile: profile, games: store.data.games, narrow: narrow)
                            contrastAdvice(palette.contrast)
                        }
                        .padding(padding)
                        .frame(maxWidth: 560, alignment: .leading)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            Divider()
            actions
        }
        .foregroundStyle(.white)
        .tint(LightChrome.orange)
        .background(LightChrome.key.ignoresSafeArea())
    }

    private func colourChoices(hex: String, width: CGFloat) -> some View {
        let columns = min(8, max(3, Int(width / 44)))
        let name = RetroPalette.colours.first { $0.1 == hex }?.0 ?? "#\(hex)"
        return VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Brand colour").font(.headline).fixedSize()
                    Spacer(minLength: 6)
                    Text(name).foregroundStyle(.secondary).fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Brand colour").font(.headline)
                    Text(name).foregroundStyle(.secondary)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 0) {
                ForEach(RetroPalette.colours, id: \.1) { colour, value in
                    swatch(name: colour, hex: value, selected: hex == value)
                }
            }
        }
    }

    private func swatch(name: String, hex: String, selected: Bool) -> some View {
        Button {
            draft.colourHex = hex
        } label: {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(uiColor: RetroPalette.swatch(hex)))
                .overlay {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3.bold())
                            .symbolRenderingMode(.palette).foregroundStyle(.white, .black)
                    }
                }
                .padding(3)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func adjustment(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        let percentage = "\(Int((value.wrappedValue * 100).rounded()))%"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title)
                Spacer(minLength: 0)
                Text(percentage).font(.caption.weight(.semibold)).monospacedDigit().fixedSize()
            }
            .accessibilityHidden(true)
            Slider(value: value, in: range, step: 0.01)
                .frame(minHeight: 44)
                .accessibilityLabel(title)
                .accessibilityValue(percentage)
        }
    }

    private var textChoice: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                textOption(false, "White text")
                textOption(true, "Dark text")
            }
            VStack(spacing: 6) {
                textOption(false, "White text")
                textOption(true, "Dark text")
            }
        }
    }

    private func textOption(_ dark: Bool, _ title: String) -> some View {
        let selected = draft.darkText == dark
        return Button {
            draft.darkText = dark
        } label: {
            HStack(spacing: 5) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? LightChrome.orange : Color.secondary)
                Text(title)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func contrastAdvice(_ contrast: AppearanceContrast) -> some View {
        let ratio = contrast.ratio(darkText: draft.darkText)
        let improved = contrast.prefersDarkText != draft.darkText
        return VStack(alignment: .leading, spacing: 5) {
            Label(ratio >= 4.5 ? "Good text contrast" : "Low text contrast",
                  systemImage: ratio >= 4.5 ? "checkmark.circle" : "circle.lefthalf.filled")
                .font(.subheadline.weight(.semibold))
            if improved {
                Button {
                    draft.darkText = contrast.prefersDarkText
                } label: {
                    Text(contrast.prefersDarkText ? "Use dark text" : "Use white text")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("appearance-contrast-fix")
            } else if ratio < 4.5 {
                Text(draft.darkText ? "Try less colour strength or more brightness." : "Try lowering brightness.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Text("Cancel").frame(maxWidth: .infinity, minHeight: 44)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityIdentifier("appearance-cancel")
            Button {
                guard store.profile.id == player else { dismiss(); return }
                store.updateProfile { profile in draft.apply(to: &profile) }
                dismiss()
            } label: {
                Text("Save").frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(.black)
                    .background(LightChrome.orange, in: RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityIdentifier("appearance-save")
        }
        .font(.headline)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

extension RetroPalette {
    var contrast: AppearanceContrast {
        let surfaces = [tone(), tone(0.98, saturation: 1.25), tile, selected]
        return AppearanceContrast(surfaces: surfaces.map { colour in
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            UIColor(colour).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            return AppearanceContrast.luminance(red: Double(red), green: Double(green), blue: Double(blue))
        })
    }
}

private struct LibraryAppearancePreview: View {
    let profile: PlayerProfile
    let games: [Game]
    let narrow: Bool
    private var palette: RetroPalette { RetroPalette(profile: profile) }

    // Bundled system artwork keeps the preview instant, including with an empty library.
    private var tiles: [(title: String, system: GameSystem)] {
        if games.isEmpty {
            return [("Street Fighter II", .arcade), ("Super Mario World", .snes),
                    ("Sonic the Hedgehog", .mega), ("Super Mario 64", .n64)]
        }
        return games.prefix(4).map { ($0.displayTitle, $0.system) }
    }

    private var previewValue: String {
        let colour = RetroPalette.colours.first { $0.1 == palette.baseHex }?.0 ?? profile.theme
        return [colour, profile.darkText == true ? "dark text" : "white text",
                profile.leftHanded ? "navigation right" : "navigation left",
                (profile.compactTiles ?? true) ? "compact tiles" : "large tiles",
                (profile.showCategoryColumn ?? true) ? "categories visible" : "categories hidden"]
            .joined(separator: ", ")
    }

    var body: some View {
        let compact = profile.compactTiles ?? true
        let columns = compact ? (narrow ? 2 : 3) : (narrow ? 1 : 2)
        return VStack(alignment: .leading, spacing: 9) {
            Image("Brand").resizable().scaledToFit().frame(height: narrow ? 26 : 36)
            Text("All games").font(.subheadline.bold())
            HStack(alignment: .top, spacing: 5) {
                if !profile.leftHanded {
                    navigation
                    if profile.showCategoryColumn ?? true { previewCategories }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 4) {
                    ForEach(Array(tiles.enumerated()), id: \.offset) { index, tile in
                        VStack(spacing: 2) {
                            if let image = UIImage(named: "system_" + tile.system.rawValue) {
                                Image(uiImage: image).resizable().scaledToFit()
                                    .frame(height: compact ? 20 : 32)
                            } else {
                                Image(systemName: tile.system.isComputer ? "keyboard" : "gamecontroller")
                                    .resizable().scaledToFit().frame(height: compact ? 20 : 32)
                            }
                            Text(tile.title).font(.system(size: narrow ? 9 : 11, weight: .semibold))
                                .lineLimit(2).multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity, minHeight: narrow ? 22 : 28)
                        }
                        .padding(3)
                        .background(index == 0 ? palette.selected : palette.tile)
                        .overlay { if index == 0 { Rectangle().strokeBorder(palette.text, lineWidth: 1) } }
                    }
                }
                if profile.leftHanded {
                    if profile.showCategoryColumn ?? true { previewCategories }
                    navigation
                }
            }
        }
        .padding(narrow ? 6 : 10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(palette.text)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Library preview")
        .accessibilityValue(previewValue)
        .accessibilityIdentifier("appearance-preview")
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach([("All games", "square.grid.2x2"), ("Favourites", "heart"), ("Recent", "clock")], id: \.0) { name, symbol in
                HStack(spacing: 3) {
                    Image(systemName: symbol)
                    if !narrow { Text(name).lineLimit(1) }
                }
                .font(.caption2)
                .padding(4)
                .frame(maxWidth: .infinity, minHeight: 23, alignment: narrow ? .center : .leading)
                .background(name == "All games" ? palette.selected : palette.tile)
            }
        }
        .frame(width: narrow ? 23 : 77)
    }
    private var previewCategories: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(["All ROMs", "Sonic Games", "Sega Games", "Favourites"], id: \.self) { title in
                Text(narrow ? String(title.prefix(3)) : title)
                    .font(.caption2)
                    .lineLimit(1)
                    .padding(4)
                    .frame(maxWidth: .infinity, minHeight: 23, alignment: .leading)
                    .background(title == "All ROMs" ? palette.selected : palette.tile)
            }
        }
        .frame(width: narrow ? 26 : 76)
    }

}
