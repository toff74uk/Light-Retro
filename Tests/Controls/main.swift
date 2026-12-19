import Foundation

let sizes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
    (320, 568, 0, 0), (375, 667, 0, 0), (375, 812, 44, 34),
    (390, 844, 47, 34), (393, 852, 59, 34), (402, 874, 62, 34),
    (430, 932, 59, 34), (440, 956, 62, 34), (768, 1024, 24, 20)
]
var checks = 0
for (w, h, top, bottom) in sizes {
    for system in GameSystem.playable {
        let face = TouchPad.face(system: system, count: 6, fbneoInputs: [])
        precondition(!face.isEmpty && face.count == Set(face.map(\.input)).count)
        for ratio in [0.55, 0.75, 1.0, 4.0/3, 1.5, 16.0/9] {
            for raised in [true, false] {
                let rect = CGSize(width: w, height: h - top - bottom)
                let layout = PlayLayout(size: rect, aspect: ratio, raised: raised, computer: system.isComputer)
                precondition(layout.top > 0 && layout.videoHeight > 0 && layout.portrait)
                let controlTop = h - bottom - layout.bottom - layout.padHeight
                precondition(controlTop >= top + layout.top + layout.videoHeight + 52)
                for large in [true, false] {
                    let size = CGSize(width: w - 20, height: layout.padHeight)
                    let pad = PadLayout(size: size, system: system, face: face, large: large)
                    precondition(pad.step >= 44)
                    precondition(pad.diameter + pad.columns * pad.step + 8 <= size.width)
                    precondition(max(pad.rows * pad.step, pad.diameter) + (pad.shoulders ? 52 : 0) <= size.height + 0.001)
                    for (i,a) in face.enumerated() {
                        for b in face.dropFirst(i + 1) {
                            precondition(abs(a.row - b.row) > 0.999 || abs(a.column - b.column) > 0.999)
                        }
                    }
                    checks += 1
                }
            }
        }
    }
}
for x in -1...1 {
    for y in -1...1 {
        let delta = PadLayout.direction(x: CGFloat(x), y: CGFloat(y))
        precondition(delta.0 == Float(x) && delta.1 == Float(y))
    }
}
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }
for system in [GameSystem.c64, .bbc] {
    precondition(Firmware.problem(for: system, in: directory) != nil)
    for file in Firmware.files where file.system == system && file.required {
        let url = directory.appendingPathComponent(file.name)
        try Data([1]).write(to: url)
        precondition(file.status(in: directory) == .wrongSize)
        try Data(count: file.bytes).write(to: url)
    }
    precondition(Firmware.problem(for: system, in: directory) == nil)
}
precondition(Firmware.problem(for: .amiga, in: directory) == nil)
print("Passed \(checks) portrait layout combinations, eight-way D-pad and firmware checks")
