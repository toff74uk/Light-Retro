import SwiftUI
import AVFoundation
import GameController

@MainActor final class GameSession: ObservableObject {
    let engine = RetroEngine()
    @Published private(set) var configuring = false
    @Published private(set) var options: [LREmulatorOption] = []
    @Published var paused = true
    @Published var loaded = false
    @Published var message: String?
    @Published var slot = 1
    @Published private(set) var selectedDisk = -1
    @Published private(set) var fastForward = false
    @Published private(set) var slotDates: [Int: Date] = [:]
    var allowsStates: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--paused-game") { return true }
        #endif
        return engine.supportsSaveStates
    }
    func swap(_ disk: Int) {
        guard paused, engine.selectDisk(disk) else {
            message = "Couldn’t insert that disk. Check the playlist and try again."
            selectedDisk = engine.currentDiskIndex
            return
        }
        selectedDisk = engine.currentDiskIndex
    }
    func setSpeed(_ fast: Bool) {
        engine.fastForward = fast
        fastForward = fast
    }
    private func refreshSlots() {
        guard let saves else { return }
        var dates = [Int: Date]()
        for slot in 1...3 {
            let url = saves.appendingPathComponent("slot-\(slot).state")
            dates[slot] = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        }
        slotDates = dates
    }
    @Published var hasResume = false
    @Published var fbneoInputs: [Int] = []
    @Published var megaButtons = 6
    @Published var activeSystem: GameSystem?
    @Published var displayAspect = 4.0 / 3.0
    private var access: GameAccess?
    private var saves: URL?
    func open(_ original: Game, store: LibraryStore, input: ControllerHub, useMAME: Bool = false) {
        guard !loaded else { return }
        engine.displayAspectChanged = { [weak self] aspect in self?.displayAspect = aspect }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-preview") && arguments.contains("--paused-game") { loaded = true; return }
        #endif
        do {
            if let problem = Firmware.problem(for: original.system, in: store.biosURL) { throw StoreError.message(problem) }
            let access = try store.accessGame(original)
            var game = store.resolveArcadeRoute(original, archive: access.url)
            if useMAME && game.system == .fbneo {
                let previous = game
                game.system = .arcade
                game.preserveSaves(from: previous)
            }
            activeSystem = game.system
            guard let core = game.system.core else { throw StoreError.message(game.system.help) }
            let saves = try store.saveDirectory(for: game)
            if game.system == .mega { megaButtons = TouchPad.megaDriveButtonCount(rom: access.url) }
            if game.system == .fbneo {
                engine.arcadeInputsChanged = { [weak self] ids in self?.fbneoInputs = ids.map(\.intValue) }
            }
            engine.messageHandler = { [weak self] text in self?.message = text }
            if let error = engine.loadCore(core, game: access.url.path, system: store.biosURL.path, save: saves.path) {
                if let set = GameCatalogue.shared.discSet(for: game) {
                    throw StoreError.message(error + "\n\n" + ArcadeFileCheck.report(game: game, archive: access.url, set: set))
                }
                throw StoreError.message(error)
            }
            self.access = access; self.saves = saves; loaded = true
            selectedDisk = engine.currentDiskIndex
            fastForward = false
            refreshSlots()
            hasResume = allowsStates && FileManager.default.fileExists(atPath: saves.appendingPathComponent("auto.state").path)
            input.onMenuInput = nil
            input.analogueGameplay = game.system == .n64
            input.onPause = { [weak self] in self?.pause() }
            input.onGameInput = { [weak self] ports in
                guard let self, !self.paused else { return }
                for port in 0..<4 {
                    for button in 0..<16 { self.engine.setButton(button, pressed: ports[port].buttons[button] ?? false, port: port) }
                    for stick in 0..<2 { for axis in 0..<2 {
                        self.engine.setAxis(axis, value: ports[port].sticks[stick][axis], stick: stick, port: port)
                    } }
                }
            }
            store.played(game)
            if !hasResume { resume() }
        } catch { message = error.localizedDescription }
    }
    func openSetup(for system: GameSystem) {
        if system == .arcade && !hasResume {
            resume() // The MAME menu needs a running core to receive Tab.
            engine.clearButtons()
            if engine.toggleMAMEMenu() { return }
        }
        pause()
        refreshOptions()
        configuring = true
    }
    func closeSetup() { configuring = false }
    private func refreshOptions() {
        options = engine.emulatorOptions().sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    func setOption(_ key: String, value: String) {
        if !engine.setOption(key, value: value) { message = "This setting is no longer available." }
        refreshOptions()
    }
    func resume() { guard loaded else { return }; configuring = false; hasResume = false; paused = false; engine.start(); UIApplication.shared.isIdleTimerDisabled = true }
    func pause() { configuring = false; engine.pause(); selectedDisk = engine.currentDiskIndex; paused = true; UIApplication.shared.isIdleTimerDisabled = false; if !engine.saveRAM() { message = "Could not save battery progress. Check your iPhone's free space." } }
    func restoreAutomatic() { guard let saves else { return }; if engine.loadState(saves.appendingPathComponent("auto.state").path) { hasResume = false; resume() } else { message = "This automatic save could not be loaded. It may belong to an older engine build." } }
    func saveSlot() { guard let saves else { return }; defer { refreshSlots() }; message = engine.saveState(saves.appendingPathComponent("slot-\(slot).state").path) ? "Saved to slot \(slot)." : "The state could not be saved. Check free space; this game may not support save states." }
    func loadSlot() { guard let saves else { return }; if engine.loadState(saves.appendingPathComponent("slot-\(slot).state").path) { resume() } else { message = "Slot \(slot) is empty or incompatible with this game engine." } }
    @discardableResult func automaticSave(reportFailure: Bool = true) -> Bool {
        // Preserve the existing automatic state until the player chooses to play.
        guard loaded, !hasResume, let saves else { return true }
        let ram = engine.saveRAM()
        let state = !allowsStates || engine.saveState(saves.appendingPathComponent("auto.state").path)
        if reportFailure && (!ram || !state) { message = "Some progress could not be saved. Check your free space. You can retry, or exit without an automatic state." }
        return ram && state
    }
    func stop(input: ControllerHub) {
        input.onGameInput = nil; input.onPause = nil; input.analogueGameplay = false; input.clear()
        engine.stop(); access = nil; loaded = false; UIApplication.shared.isIdleTimerDisabled = false
    }
}

struct PlayerView: View {
    let game: Game
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var input: ControllerHub
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var session = GameSession()
    @State private var showControls = true
    @State private var overlayVisible = true
    @State private var pendingHide: Task<Void, Never>?
    @State private var dpadMode = false
    @State private var confirmReset = false
    @State private var confirmOverwrite = false
    @State private var computerMode = ComputerMode.joystick
    private enum Panel { case settings, controls, exit }
    @State private var panel = Panel.settings
    @State private var resumeAfterPanelDismiss = false
    @State private var exitSaveFailed = false
    private var activeSystem: GameSystem { session.activeSystem ?? game.system }
    private var automaticButtons: Int {
        switch activeSystem {
        case .mega: return session.megaButtons
        case .nes, .pce, .pcecd, .gb, .gbc, .gba, .gg, .sms, .sg, .bbc: return 2
        case .amiga, .c64: return 3
        case .snes: return 4
        case .n64: return 6
        default: break
        }
        if activeSystem == .fbneo && !session.fbneoInputs.isEmpty { return min(6, max(2, session.fbneoInputs.count)) }
        return GameCatalogue.shared.arcadeButtonCount(for: game)
    }
    private var buttons: Int { store.profile.touchButtonOverride(for: game) ?? automaticButtons }
    private func clearGameInput() {
        input.clear()
        session.engine.clearButtons()
    }
    private func resumeGame() {
        panel = .settings
        clearGameInput()
        session.resume()
    }
    private func showPanel(_ next: Panel) {
        if next != .settings { resumeAfterPanelDismiss = !session.paused }
        if next == .exit { exitSaveFailed = false }
        clearGameInput()
        if !session.paused { session.pause() }
        panel = next
    }
    private func dismissPanel() {
        if resumeAfterPanelDismiss { resumeGame() }
        else { panel = .settings }
    }
    private func exitGame() {
        if !exitSaveFailed && !session.automaticSave(reportFailure: false) {
            exitSaveFailed = true
            return
        }
        // Stop before dismissal so onDisappear cannot attempt a second save.
        session.stop(input: input)
        dismiss()
    }
    private func changeControls(_ update: () -> Void) {
        input.clear()
        session.engine.clearButtons()
        update()
        showControls = true
        revealOverlay()
    }

    private var controlLayoutOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Joypad type", selection: Binding(
                get: { store.profile.touchJoypadType ?? .joystick },
                set: { value in changeControls { store.updateProfile { $0.touchJoypadType = value } } }
            )) {
                ForEach(TouchJoypadType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }.pickerStyle(.menu).accessibilityIdentifier("joypad-type")
            if activeSystem.isArcade {
                Picker("Number of buttons", selection: Binding(
                    get: { store.profile.touchButtonOverride(for: game) },
                    set: { (count: Int?) in
                        changeControls {
                            store.updateProfile { $0.setTouchButtonOverride(count, for: game) }
                        }
                    }
                )) {
                    Text("Automatic (\(automaticButtons) buttons)").tag(nil as Int?)
                    ForEach(2...6, id: \.self) { count in Text("\(count) buttons").tag(Optional(count)) }
                }.pickerStyle(.menu).accessibilityIdentifier("arcade-layout")
            }
            if activeSystem == .n64 {
                Picker("N64 direction control", selection: $dpadMode) {
                    Text("Analogue stick").tag(false)
                    Text("D-pad").tag(true)
                }.pickerStyle(.segmented)
            }
        }
    }

    private func toolbarButton(_ title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(width: 54, height: 44)
            .background(LightChrome.key.opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if id == "game-settings" {
                    Circle().fill(LightChrome.orange).frame(width: 6, height: 6).padding(5)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            if !session.paused && (overlayVisible || activeSystem.isComputer) && showControls { systemKeys }
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                toolbarButton("Controls", icon: "gamecontroller", id: "game-controls") { showPanel(.controls) }
                toolbarButton("Settings", icon: "gearshape", id: "game-settings") { showPanel(.settings) }
                toolbarButton("Exit", icon: "rectangle.portrait.and.arrow.right", id: "game-exit") { showPanel(.exit) }
                    .padding(.leading, 4)
            }
            .accessibilityElement(children: .contain)
        }
        .foregroundStyle(.white.opacity(session.paused || overlayVisible ? 0.95 : 0.8))
        .frame(height: 48)
        .padding(.horizontal, 6)
    }

    private func revealOverlay() { refreshOverlay(touching: input.touchingControls) }

    private func refreshOverlay(touching: Bool) {
        pendingHide?.cancel()
        guard !session.paused else { return }
        overlayVisible = true
        guard !touching, session.message == nil, computerMode == .joystick else { return }
        #if DEBUG
        // Geometry checks take multiple accessibility snapshots. Keep controls
        // present for that fixture; the separate idle test uses the real timer.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-preview") && arguments.contains("--ui-layout-check") { return }
        #endif
        pendingHide = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { overlayVisible = false }
        }
    }

    @ViewBuilder private var touchPad: some View {
        if activeSystem.isComputer && computerMode != .joystick {
            ComputerPad(engine: session.engine, system: activeSystem, mode: computerMode)
                .id(computerMode.rawValue)
        } else {
            TouchControls(system: activeSystem, count: buttons, fbneoInputs: session.fbneoInputs,
                          dpadMode: dpadMode)
                .id(store.profile.touchJoypadType ?? .joystick)
        }
    }

    private var viewport: some View {
        GameScreen(engine: session.engine)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay {
                if !session.paused {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { revealOverlay() }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Game screen")
                        .accessibilityHint("Tap to show the game controls")
                        .accessibilityIdentifier("game-viewport")
                }
            }
            .overlay(alignment: .topTrailing) {
                if session.fastForward && !session.paused {
                    Button("2×", systemImage: "forward.fill") { session.setSpeed(false) }
                        .font(.footnote.bold()).foregroundStyle(LightChrome.orange)
                        .frame(width: 66, height: 44).background(LightChrome.key, in: RoundedRectangle(cornerRadius: 8))
                        .padding(.trailing, 8).padding(.top, 54).accessibilityLabel("Return to normal speed")
                }
            }
    }

    private func playArea(_ layout: PlayLayout, width: CGFloat) -> some View {
        ZStack {
            Color.black.ignoresSafeArea().contentShape(Rectangle()).onTapGesture { revealOverlay() }
            if !layout.portrait {
                // Preserve full-bleed landscape video. Controls remain inside safe insets.
                viewport.ignoresSafeArea()
            }
            VStack(spacing: 0) {
                if layout.portrait {
                    viewport.frame(width: width, height: layout.videoHeight).padding(.top, layout.top)
                }
                if !session.paused {
                    if layout.portrait { Spacer(minLength: 4) }
                    VStack(spacing: 0) {
                        toolbar.padding(.horizontal, layout.portrait ? 0 : 6)
                        if !layout.portrait { Spacer(minLength: 4) }
                        if showControls && overlayVisible {
                            touchPad.frame(height: layout.padHeight)
                                .padding(.horizontal, layout.portrait ? 10 : 14)
                                .padding(.bottom, layout.bottom)
                        } else if layout.portrait && showControls {
                            // Keep the menu within thumb reach and stationary during a fade.
                            Color.clear.frame(height: layout.padHeight + layout.bottom).allowsHitTesting(false)
                        }
                    }
                    .background((layout.portrait && showControls ? LightChrome.key.opacity(0.46) : Color.clear)
                        .ignoresSafeArea(edges: .bottom).allowsHitTesting(false))
                } else { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if session.configuring {
                setupPanel
            } else if session.paused {
                VStack(spacing: 6) {
                    if session.loaded && panel == .settings { toolbar }
                    pausedContent.padding(12).frame(maxWidth: 450, maxHeight: 430)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
                .frame(maxWidth: 450).padding(12)
            }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            // Read the system's safe proposal. Ignoring the safe area on this
            // GeometryReader would erase the Dynamic Island and home insets.
            let layout = PlayLayout(size: geometry.size, aspect: session.displayAspect,
                                    raised: store.profile.raisedPad ?? false, computer: activeSystem.isComputer)
            playArea(layout, width: geometry.size.width)
                .onChange(of: layout.portrait) { _ in clearGameInput(); revealOverlay() }
        }.statusBarHidden()
            .onAppear { showControls = input.names.isEmpty; session.open(game, store: store, input: input) }
            .onChange(of: dpadMode) { _ in input.clear(); session.engine.clearButtons(); revealOverlay() }
            .onChange(of: session.paused) { _ in revealOverlay() }
            .onChange(of: session.message) { _ in revealOverlay() }
            .onReceive(input.$touchingControls.dropFirst()) { held in refreshOverlay(touching: held) }
            .onDisappear {
                pendingHide?.cancel()
                if session.loaded { session.pause(); session.automaticSave() }
                session.stop(input: input)
            }
            .onChange(of: phase) { value in
                if value == .inactive {
                    input.clear(); session.pause(); session.automaticSave(); session.engine.finishGraphics()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in input.clear(); session.pause() }
            .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in input.clear(); session.pause(); showControls = true }
            .alert("Light Retro", isPresented: Binding(get: { session.message != nil }, set: { if !$0 { session.message = nil } })) { Button("OK") { session.message = nil } } message: { Text(session.message ?? "") }
            .confirmationDialog("Replace the save in slot \(session.slot)?", isPresented: $confirmOverwrite, titleVisibility: .visible) {
                Button("Replace save", role: .destructive) { session.saveSlot() }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Restart this game? Unsaved progress will be lost.", isPresented: $confirmReset, titleVisibility: .visible) { Button("Restart", role: .destructive) { session.engine.resetGame(); session.hasResume = false; session.resume() } }
    }
    private func modeButton(_ mode: ComputerMode, symbol: String) -> some View {
        let selected = computerMode == mode
        return toolbarButton(selected ? "Pad" : mode.rawValue, icon: selected ? "gamecontroller" : symbol, id: "mode-" + mode.rawValue) {
            changeControls { computerMode = selected ? .joystick : mode }
        }
    }

    private var systemKeys: some View {
        HStack(spacing: 2) {
            if activeSystem.isComputer {
                modeButton(.keyboard, symbol: "keyboard")
                if activeSystem == .amiga { modeButton(.pointer, symbol: "computermouse") }
                if activeSystem == .c64 {
                    toolbarButton("Ports", icon: "arrow.left.arrow.right", id: "swap-ports") {
                        session.engine.setKey(305, pressed: true)
                        session.engine.setKey(305, pressed: false)
                        revealOverlay()
                    }.accessibilityLabel("Swap joystick ports")
                }
                if activeSystem == .bbc { SystemKey(label: "ESC", id: 2, width: 52) }
            } else {
                if activeSystem != .n64 && activeSystem != .sms && activeSystem != .sg && activeSystem != .gg && (activeSystem != .mega || buttons == 6) {
                    let label = activeSystem.isArcade ? "COIN" : (activeSystem == .mega ? "MODE" : "SELECT")
                    SystemKey(label: label, id: 2, width: 52)
                }
                let start = activeSystem == .pce || activeSystem == .pcecd ? "RUN" : (activeSystem == .sms ? "PAUSE" : "START")
                if activeSystem != .sg { SystemKey(label: start, id: 3, width: 52) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game-system-keys")
    }

    private var setupPanel: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(activeSystem.title) setup").font(.headline)
                Spacer()
                Button("Done") { session.closeSetup() }
                    .frame(minHeight: 44).accessibilityIdentifier("setup-done")
            }.padding(.horizontal)
            if session.options.isEmpty {
                ContentUnavailableView("No emulator options", systemImage: "gearshape",
                    description: Text("This emulator has no adjustable settings for this game."))
            } else {
                List {
                    Section {
                        ForEach(session.options, id: \.key) { option in
                            VStack(alignment: .leading, spacing: 4) {
                                Picker(option.title, selection: Binding(
                                    get: { option.value },
                                    set: { session.setOption(option.key, value: $0) }
                                )) {
                                    ForEach(option.values.indices, id: \.self) { index in
                                        Text(option.labels[index]).tag(option.values[index])
                                    }
                                }.pickerStyle(.menu)
                                if !option.helpText.isEmpty {
                                    Text(option.helpText).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Saved for this game. Some changes take effect when you reopen it.").textCase(nil)
                    }
                }.listStyle(.plain)
            }
        }
        .frame(maxWidth: 600, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(8)
    }

    @ViewBuilder private var pausedContent: some View {
        switch panel {
        case .settings: settingsPanel
        case .controls: controlsPanel
        case .exit: exitPanel
        }
    }

    private var controlsPanel: some View {
        VStack(spacing: 10) {
            Text("Controls").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Touch controls", isOn: $showControls)
                    controlLayoutOptions
                    ControlOptions()
                    if activeSystem == .bbc {
                        Text("The BBC pad starts with Z and X for left and right, colon and slash for up and down. Change the mapping in Emulator setup. Hold Shift and press Break in Fn to reboot a disk.").font(.caption)
                    } else if activeSystem.isComputer {
                        Text("Switch between the pad and Keys while playing. Hold Shift or Ctrl with a second finger. Use Settings to change disks in a playlist.").font(.caption)
                    }
                }.padding(4)
            }
            Button("Done") { dismissPanel() }
                .buttonStyle(.borderedProminent)
                .frame(minHeight: 44)
                .accessibilityIdentifier("controls-done")
        }
    }

    private var exitPanel: some View {
        VStack(spacing: 14) {
            Text(exitSaveFailed ? "Couldn’t save a resume point" : "Return to library?")
                .font(.headline)
            if activeSystem == .bbc && !exitSaveFailed {
                Text("This machine keeps disk changes only. Save in the game before leaving.").font(.footnote)
            }
            if exitSaveFailed {
                Text("Your manual save slots are untouched. You can keep playing or exit without a new resume point.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Button("Keep playing") { dismissPanel() }
                .buttonStyle(.borderedProminent).accessibilityIdentifier("exit-cancel")
            Button(exitSaveFailed ? "Exit without a resume point" : "Exit game", role: .destructive) { exitGame() }
                .buttonStyle(.bordered).accessibilityIdentifier("exit-confirm")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exit-panel")
    }

    @ViewBuilder private var arcadeTools: some View {
        if let set = GameCatalogue.shared.discSet(for: game) {
            HStack {
                Button("Check game files") {
                    do {
                        let access = try store.accessGame(game)
                        var selected = game
                        selected.system = activeSystem
                        session.message = ArcadeFileCheck.report(game: selected, archive: access.url, set: set)
                    } catch { session.message = error.localizedDescription }
                }
                if activeSystem == .fbneo {
                    Button("Play with MAME") {
                        if session.loaded { session.stop(input: input) }
                        session.open(game, store: store, input: input, useMAME: true)
                    }
                }
            }.buttonStyle(.bordered)
        }
    }

    @ViewBuilder private var saveTools: some View {
        if session.allowsStates {
            Picker("Save slot", selection: $session.slot) {
                ForEach(1...3, id: \.self) { Text("Slot \($0)").tag($0) }
            }.pickerStyle(.segmented)
            if let date = session.slotDates[session.slot] {
                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.footnote)
            } else { Text("Empty slot").font(.footnote).foregroundStyle(.secondary) }
            HStack {
                Button("Save state") {
                    if session.slotDates[session.slot] == nil { session.saveSlot() }
                    else { confirmOverwrite = true }
                }.disabled(session.hasResume)
                Spacer()
                Button("Load state") { session.loadSlot() }.disabled(session.slotDates[session.slot] == nil)
            }.buttonStyle(.bordered)
        } else {
            Text("Save to disk in the game. BBC Micro has no resume states.").font(.footnote)
        }
    }

    private var settingsPanel: some View {
        VStack(spacing: 8) {
            Text(game.displayTitle).font(.headline).lineLimit(1)
            if session.loaded {
                if session.hasResume {
                    Button("Resume saved game") { session.restoreAutomatic() }.buttonStyle(.borderedProminent)
                }
                Button(session.hasResume ? "Start fresh" : "Resume game") { resumeGame() }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("settings-resume")
                ScrollView {
                    VStack(spacing: 12) {
                        saveTools
                        if session.engine.diskLabels.count > 1 {
                            let labels = session.engine.diskLabels
                            Picker("Disk", selection: Binding(get: { session.selectedDisk }, set: { session.swap($0) })) {
                                if session.selectedDisk < 0 { Text("Ejected").tag(-1) }
                                ForEach(labels.indices, id: \.self) { i in Text(labels[i]).tag(i) }
                            }.pickerStyle(.menu)
                        }
                        Toggle("2× fast-forward · muted", isOn: Binding(get: { session.fastForward }, set: { session.setSpeed($0) }))
                        Button(activeSystem == .arcade ? "MAME setup" : "Emulator setup") {
                            clearGameInput()
                            session.openSetup(for: activeSystem)
                        }.accessibilityIdentifier("emulator-setup")
                        Button("Restart game") { confirmReset = true }
                        arcadeTools
                    }.padding(4)
                }
            } else {
                arcadeTools
                Button("Back to games") { dismiss() }.buttonStyle(.borderedProminent)
            }
        }
    }
}

struct GameScreen: UIViewRepresentable {
    let engine: RetroEngine
    func makeUIView(context: Context) -> UIView { engine.videoView }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct TouchControls: View {
    let system: GameSystem
    let count: Int
    let fbneoInputs: [Int]
    let dpadMode: Bool
    @EnvironmentObject private var store: LibraryStore
    var body: some View {
        let face = TouchPad.face(system: system, count: count, fbneoInputs: fbneoInputs)
        GeometryReader { area in
            let layout = PadLayout(size: area.size, system: system, face: face, large: store.profile.largeTouchButtons == true)
            TouchLayout(system: system, face: face, step: layout.step, padWidth: layout.diameter,
                        response: store.profile.controlResponse ?? .standard,
                        joypadType: store.profile.touchJoypadType ?? .joystick,
                        dpadMode: dpadMode, shoulders: layout.shoulders,
                        actionsOnLeft: store.profile.actionsOnLeft ?? store.profile.leftHanded)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

private struct TouchLayout: View {
    let system: GameSystem
    let face: [PadButton]
    let step: CGFloat
    let padWidth: CGFloat
    let response: ControlResponse
    let joypadType: TouchJoypadType
    let dpadMode: Bool
    let shoulders: Bool
    let actionsOnLeft: Bool
    private var stickMode: TouchStickMode {
        if system.isArcade { return .arcade }
        return system == .n64 && !dpadMode ? .analogue : .directional
    }
    @EnvironmentObject private var input: ControllerHub

    var body: some View {
        VStack(spacing: 8) {
            if shoulders {
                HStack {
                    SystemKey(label: "L", id: 10, width: 76)
                    Spacer()
                    if system == .n64 { SystemKey(label: "Z", id: 12, width: 64); Spacer() }
                    SystemKey(label: "R", id: 11, width: 76)
                }
            }
            HStack(alignment: .center, spacing: 0) {
                if actionsOnLeft { faceButtons; Spacer(minLength: 8) }
                TouchStick(response: response, mode: stickMode, joypadType: joypadType)
                    .frame(width: padWidth, height: padWidth)
                if !actionsOnLeft { Spacer(minLength: 8); faceButtons }
            }
        }
    }

    private var faceButtons: some View {
        let width = ((face.map(\.column).max() ?? 0) + 1) * step
        let height = ((face.map(\.row).max() ?? 0) + 1) * step
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: width, height: height).allowsHitTesting(false)
            ForEach(face, id: \.input) { button in
                faceKey(button).offset(x: button.column * step, y: button.row * step)
            }
        }
    }

    private func colour(_ button: PadButton) -> Color {
        switch system {
        case .nes, .pce, .pcecd: return .red
        case .gb, .gbc, .gba: return .pink
        case .sms, .sg, .gg: return .blue
        case .amiga, .bbc, .c64: return LightChrome.orange
        case .snes:
            switch button.label { case "X": return .blue; case "Y": return .green; case "A": return .red; default: return .yellow }
        case .n64:
            switch button.label { case "A": return .blue; case "B": return .green; default: return .yellow }
        case .arcade, .fbneo: return .orange
        default: return .gray
        }
    }

    private func faceKey(_ button: PadButton) -> some View {
        let down: Bool
        let change: (Bool) -> Void
        switch button.input {
        case .digital(let id):
            down = input.pressed.contains(id)
            change = { input.setTouch(id, down: $0) }
        case .cDirection(let id):
            down = input.pressedC.contains(id)
            change = { input.setTouchC(id, down: $0) }
        }
        return PadKey(label: button.label, tint: colour(button), down: down,
                      width: step, height: step, fontSize: min(button.label.count > 2 ? 14 : 19, step * 0.4), change: change)
            .accessibilityLabel(system.isArcade ? "Button " + button.label : button.label)
            .accessibilityIdentifier("pad-" + button.label)
    }

}

private struct SystemKey: View {
    let label: String
    let id: Int
    let width: CGFloat
    @EnvironmentObject private var input: ControllerHub
    var body: some View {
        PadKey(label: label, tint: .gray, down: input.pressed.contains(id),
               width: width, height: 44, fontSize: label.count > 2 ? 12 : 17) {
            input.setTouch(id, down: $0)
        }
    }
}

// Every gameplay key uses the same full-cell contact area as the N64 face buttons.
private struct PadKey: View {
    let label: String
    let tint: Color
    let down: Bool
    let width: CGFloat
    let height: CGFloat
    let fontSize: CGFloat
    let change: (Bool) -> Void

    var body: some View {
        Text(label).font(.system(size: fontSize, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white)
            .frame(width: max(1, width - 4), height: max(1, height - 4))
            .background {
                Capsule().fill(LightChrome.key.opacity(0.92))
                Capsule().fill(tint.opacity(down ? 0.89 : 0.16))
                Capsule().strokeBorder(tint.opacity(down ? 1 : 0.82), lineWidth: down ? 3 : 1.5)
            }
            .frame(width: width, height: height)
            .overlay { TouchButtonSurface(change: change) }
            .accessibilityElement(children: .ignore)
            .accessibilityAction { change(true); change(false) }
            .accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .onDisappear { change(false) }
    }
}

struct TouchButtonSurface: UIViewRepresentable {
    let change: (Bool) -> Void

    final class Surface: UIView {
        var change: ((Bool) -> Void)?
        private var contacts = Set<UITouch>()

        private func setContacts(_ next: Set<UITouch>) {
            let wasDown = !contacts.isEmpty
            contacts = next
            let isDown = !next.isEmpty
            if wasDown != isDown { change?(isDown) }
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            setContacts(contacts.union(touches))
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            let inside = touches.filter { bounds.contains($0.location(in: self)) }
            setContacts(contacts.subtracting(touches).union(inside))
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            setContacts(contacts.subtracting(touches))
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            setContacts(contacts.subtracting(touches))
        }
        func reset() { setContacts([]) }
    }
    func makeUIView(context: Context) -> Surface {
        let surface = Surface()
        surface.isAccessibilityElement = false
        surface.isMultipleTouchEnabled = true
        surface.isExclusiveTouch = false
        return surface
    }
    func updateUIView(_ surface: Surface, context: Context) { surface.change = change }
    static func dismantleUIView(_ surface: Surface, coordinator: ()) { surface.reset(); surface.change = nil }
}

struct TouchStick: View {
    let response: ControlResponse
    let mode: TouchStickMode
    var joypadType: TouchJoypadType = .joystick
    @EnvironmentObject private var input: ControllerHub
    @State private var offset = CGSize.zero
    @State private var movement = FingerMovement()
    @GestureState private var stickDown = false
    var body: some View {
        GeometryReader { proxy in
            let radius = min(proxy.size.width,proxy.size.height) / 2
            ZStack {
                if joypadType == .dpad {
                    let arm = radius * 0.72
                    RoundedRectangle(cornerRadius: 10).fill(LightChrome.key).frame(height: arm)
                    RoundedRectangle(cornerRadius: 10).fill(LightChrome.key).frame(width: arm)
                    arrow("up", dx: 0, dy: -1, radius: radius)
                    arrow("down", dx: 0, dy: 1, radius: radius)
                    arrow("left", dx: -1, dy: 0, radius: radius)
                    arrow("right", dx: 1, dy: 0, radius: radius)
                } else {
                    Circle().fill(LightChrome.key.opacity(0.78))
                    Circle().strokeBorder(.white.opacity(0.26),lineWidth: 1)
                    Circle().strokeBorder(.white.opacity(0.12),lineWidth: 1).padding(radius * 0.25)
                    Circle().fill(.white.opacity(0.38)).frame(width: 56,height: 56)
                        .overlay(Circle().fill(LightChrome.orange).frame(width: 6,height: 6)).offset(offset)
                }
            }.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($stickDown) { _, down, _ in down = true }
                    .onChanged { value in
                        input.setStickContact(true)
                        if joypadType == .dpad {
                            let direction = PadLayout.direction(x: value.location.x / max(radius, 1) - 1,
                                                                y: value.location.y / max(radius, 1) - 1)
                            offset = CGSize(width: CGFloat(direction.0), height: CGFloat(direction.1))
                            input.moveTouchStick(x: direction.0, y: direction.1, mode: mode, response: response)
                            return
                        }
                        if joypadType == .continuous {
                            let direction = movement.move(x: Float(value.location.x), y: Float(value.location.y))
                            offset = CGSize(width: CGFloat(direction.0) * radius * 0.55,
                                            height: CGFloat(direction.1) * radius * 0.55)
                            input.moveTouchStick(x: direction.0, y: direction.1, mode: mode, response: response)
                            return
                        }
                        let dx = value.location.x-radius, dy = value.location.y-radius
                        let distance = sqrt(dx*dx+dy*dy), travel = max(1,radius-28)
                        let scale = max(1,distance/travel)
                        offset = CGSize(width: dx/scale,height: dy/scale)
                        input.moveTouchStick(x: Float(offset.width / travel), y: Float(offset.height / travel),
                                             mode: mode, response: response)
                    }.onEnded { _ in centre() })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(joypadType == .dpad ? "D-pad" : joypadType == .continuous ? "Continuous finger movement" : (mode == .analogue ? "N64 analogue stick" : "Directional joystick"))
                .accessibilityIdentifier("pad-stick")
                .onChange(of: stickDown) { down in if !down { centre() } }
                .onChange(of: mode) { _ in centre() }
                .onChange(of: joypadType) { _ in centre() }
                .onDisappear { centre() }
        }
    }

    private func arrow(_ name: String, dx: CGFloat, dy: CGFloat, radius: CGFloat) -> some View {
        let active = offset.width * dx + offset.height * dy > 0
        return Image(systemName: "chevron." + name)
            .font(.system(size: radius * 0.26, weight: .bold))
            .foregroundStyle(active ? LightChrome.orange : .white)
            .offset(x: dx * radius * 0.68, y: dy * radius * 0.68)
    }

    private func centre() {
        offset = .zero
        movement.reset()
        input.setStickContact(false)
        input.moveTouchStick(x: 0, y: 0, mode: mode, response: response)
    }
}
