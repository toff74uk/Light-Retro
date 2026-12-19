import Foundation

/// The parent proposes the usable rectangle after iOS has removed the sensor housing
/// and home indicator. Only the black background can extend beyond it in portrait.
struct PlayLayout {
    let portrait: Bool
    let videoHeight: CGFloat
    let padHeight: CGFloat
    let bottom: CGFloat
    let top: CGFloat

    init(size: CGSize, aspect: Double, raised: Bool, computer: Bool) {
        portrait = size.height > size.width
        top = portrait ? 6 : 0
        bottom = raised ? (portrait ? 46 : 24) : (portrait ? 12 : 6)
        let available = max(1, size.height - top - bottom - 56)
        // Reserve the same height when a keyboard replaces a joystick, or controls fade.
        let preferred: CGFloat = computer ? 240 : 224
        padHeight = min(preferred, portrait ? max(188, available * 0.36) : available)
        let ratio = aspect.isFinite && aspect > 0 ? CGFloat(aspect) : 4 / 3
        videoHeight = portrait ? min(size.width / ratio, max(1, available - padHeight)) : size.height
    }
}

struct PadLayout {
    let diameter: CGFloat
    let step: CGFloat
    let columns: CGFloat
    let rows: CGFloat
    let shoulders: Bool

    init(size: CGSize, system: GameSystem, face: [PadButton], large: Bool) {
        shoulders = [.snes, .n64, .gba].contains(system)
        let width = max(1, size.width - 10)
        let height = max(1, size.height - (shoulders ? 52 : 0))
        columns = (face.map(\.column).max() ?? 0) + 1
        rows = (face.map(\.row).max() ?? 0) + 1
        let target: CGFloat = large ? 72 : 60
        let minimum = min(44, width / (columns + 2.5))
        diameter = max(1, min(large ? 178 : 156, height, width * 0.43, width - columns * minimum))
        step = max(1, min(target, (width - diameter) / columns, height / rows))
    }

    static func direction(x: CGFloat, y: CGFloat) -> (Float, Float) {
        guard x.isFinite, y.isFinite, max(abs(x), abs(y)) > 0.18 else { return (0, 0) }
        let angle = atan2(y, x)
        // Eight equally sized sectors make corner presses intentional and repeatable.
        let sector = Int((angle * 4 / .pi).rounded())
        let dx: Float = abs(sector) == 2 ? 0 : (abs(sector) < 2 ? 1 : -1)
        let dy: Float = sector == 0 || abs(sector) == 4 ? 0 : (sector > 0 ? 1 : -1)
        return (dx, dy)
    }
}
