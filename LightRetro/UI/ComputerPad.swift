import SwiftUI

enum ComputerMode: String { case joystick = "Pad", keyboard = "Keys", pointer = "Mouse" }

/// A fixed input surface, separate from the video. Holding a modifier while
/// another finger presses a key sends a real chord to the emulated machine.
struct ComputerPad: View {
    let engine: RetroEngine
    let system: GameSystem
    let mode: ComputerMode
    @State private var functions = false
    @State private var held = Set<Int>()
    @State private var previous: CGPoint?

    private struct Key: Identifiable {
        let title: String
        let id: Int
        let units: CGFloat
        init(_ title: String, _ id: Int, _ units: CGFloat = 1) {
            self.title = title; self.id = id; self.units = units
        }
    }

    private func characters(_ text: String) -> [Key] {
        text.utf8.map { Key(String(UnicodeScalar($0)).uppercased(), Int($0)) }
    }
    private var keys: [[Key]] {
        if functions {
            let bbc = system == .bbc
            return [
                (1...5).map { Key("F\($0)", 281 + $0) },
                (6...10).map { Key(bbc && $0 == 10 ? "F0" : "F\($0)", 281 + $0) },
                [Key("Esc", 27), Key("Tab", 9), Key("Ctrl", 306), Key("Shift", 304),
                 bbc ? Key("Break", 292) : Key("Del", 127)],
                [Key("−", 45), Key(bbc ? "^" : "=", 61), Key(";", 59), Key(bbc ? ":" : "'", 39),
                 Key(bbc ? "@" : "[", 91), Key(bbc ? "[" : "]", 93), Key(bbc ? "]" : "∖", 92), Key("/", 47)],
                [Key("ABC", -1), Key("←", 276), Key("↑", 273), Key("↓", 274), Key("→", 275), Key("Enter", 13, 1.4)]
            ]
        }
        return [
            characters("1234567890"),
            characters("qwertyuiop"),
            characters("asdfghjkl") + [Key("⌫", 8)],
            [Key("Shift", 304, 1.4)] + characters("zxcvbnm") + [Key(",", 44), Key(".", 46)],
            [Key("Fn", -1), Key("Esc", 27), Key("Space", 32, 3.4), Key("Enter", 13, 1.7)]
        ]
    }
    var body: some View {
        Group {
            if mode == .pointer { mouse } else { keyboard }
        }
        .frame(maxWidth: 600)
        .onDisappear { engine.clearButtons() }
    }
    private var keyboard: some View {
        GeometryReader { area in
            let rows = keys
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    let row = rows[i]
                    let unit = area.size.width / row.reduce(CGFloat.zero) { $0 + $1.units }
                    HStack(spacing: 0) {
                        ForEach(row) { key in
                            keyView(key, width: unit * key.units, height: area.size.height / 5)
                        }
                    }
                }
            }
        }
    }

    private func press(_ key: Key, down: Bool) {
        if key.id == -1 {
            if down { held.removeAll(); engine.clearButtons(); functions.toggle() }
            return
        }
        if down { held.insert(key.id) } else { held.remove(key.id) }
        if key.id < 0 { engine.setMouseButton(-key.id - 2, pressed: down) }
        else { engine.setKey(key.id, pressed: down) }
    }

    private func keyView(_ key: Key, width: CGFloat, height: CGFloat) -> some View {
        let pressed = held.contains(key.id)
        return Text(key.title)
            .font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65)
            .foregroundStyle(key.id == -1 ? Color.orange : .white)
            .frame(width: max(1, width - 4), height: max(1, height - 4))
            .background(pressed ? Color.orange : LightChrome.key, in: RoundedRectangle(cornerRadius: 7))
            .frame(width: width, height: height)
            .overlay { TouchButtonSurface { down in press(key, down: down) } }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { press(key, down: true); press(key, down: false) }
    }

    private var mouse: some View {
        GeometryReader { area in
            VStack(spacing: 4) {
                Text("Drag to move   ·   Tap to click")
                    .font(.footnote).foregroundStyle(.white.opacity(0.72))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LightChrome.key, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        let last = previous ?? value.startLocation
                        engine.moveMouse(dx: Int(((value.location.x - last.x) * 1.6).rounded()),
                                         dy: Int(((value.location.y - last.y) * 1.6).rounded()))
                        previous = value.location
                    }.onEnded { value in
                        previous = nil
                        if hypot(value.translation.width, value.translation.height) < 3 {
                            engine.setMouseButton(0, pressed: true)
                            engine.setMouseButton(0, pressed: false)
                        }
                    })
                HStack(spacing: 0) {
                    keyView(Key("Left", -2), width: area.size.width / 2, height: 48)
                    keyView(Key("Right", -3), width: area.size.width / 2, height: 48)
                }
            }
        }
    }
}
