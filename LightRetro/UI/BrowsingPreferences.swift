import SwiftUI

/// Edit the order and visibility together. Back or Cancel leaves the library unchanged.
struct BrowsingPreferences: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlayerProfile

    init(profile: PlayerProfile) { _draft = State(initialValue: profile) }

    private var showCategories: Bool { draft.showCategoryColumn ?? true }
    private var hidden: Set<GameSystem> { draft.hiddenSystems ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Game tiles") {
                    Toggle("Compact game tiles", isOn: Binding(
                        get: { draft.compactTiles ?? true }, set: { draft.compactTiles = $0 }))
                    Button { draft.showCategoryColumn = !showCategories } label: {
                        HStack {
                            Label("Show categories column", systemImage: "rectangle.split.2x1")
                            Spacer()
                            Text(showCategories ? "On" : "Off")
                            Image(systemName: showCategories ? "eye" : "eye.slash")
                        }
                    }
                    .accessibilityIdentifier("categories-column-toggle")
                    .accessibilityLabel(showCategories ? "Hide categories" : "Show categories")
                }
                Section {
                    ForEach(Array(draft.orderedSystems.enumerated()), id: \.element) { index, system in
                        HStack(spacing: 4) {
                            Toggle(system.title, isOn: Binding(get: { !hidden.contains(system) }, set: { visible in
                                var updated = hidden
                                if visible { updated.remove(system) } else { updated.insert(system) }
                                draft.hiddenSystems = updated
                            }))
                            moveButton(system, by: -1).disabled(index == 0)
                            moveButton(system, by: 1).disabled(index == draft.orderedSystems.count - 1)
                        }
                        .contextMenu {
                            Button("Move up") { draft.moveSystem(system, offset: -1) }.disabled(index == 0)
                            Button("Move down") { draft.moveSystem(system, offset: 1) }.disabled(index == draft.orderedSystems.count - 1)
                            Button("Move to top") {
                                draft.systemOrder = ([system] + draft.orderedSystems.filter { $0 != system }).map(\.rawValue)
                            }.disabled(index == 0)
                        }
                    }
                } header: {
                    Text("System order & visibility")
                } footer: {
                    Text("Use the arrows or hold a row to move a system. Hiding a system keeps its games and saves.")
                }
                Section {
                    Button("Show all systems") { draft.hiddenSystems = [] }
                    Button("Restore original order") { draft.systemOrder = nil }
                }
            }
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text("Cancel").frame(maxWidth: .infinity, minHeight: 44)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                }.accessibilityIdentifier("browsing-cancel")
                Button {
                    guard store.profile.id == draft.id else { dismiss(); return }
                    store.updateProfile { profile in
                        profile.systemOrder = draft.systemOrder
                        profile.hiddenSystems = draft.hiddenSystems
                        profile.compactTiles = draft.compactTiles
                        profile.showCategoryColumn = draft.showCategoryColumn
                    }
                    dismiss()
                } label: {
                    Text("Save").foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 44)
                        .background(LightChrome.orange, in: RoundedRectangle(cornerRadius: 8))
                }.accessibilityIdentifier("browsing-save")
            }
            .font(.headline).foregroundStyle(.white).buttonStyle(.plain)
            .padding(.horizontal, 12).padding(.vertical, 8).background(LightChrome.key)
        }
    }

    private func moveButton(_ system: GameSystem, by offset: Int) -> some View {
        let direction = offset < 0 ? "up" : "down"
        return Button { draft.moveSystem(system, offset: offset) } label: {
            Image(systemName: "arrow." + direction + ".circle.fill")
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Move " + system.title + " " + direction)
        .accessibilityIdentifier("move-system-" + direction + "-" + system.rawValue)
    }
}
