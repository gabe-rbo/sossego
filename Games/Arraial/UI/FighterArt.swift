import ArraialRules
import SwiftUI

/// Quem defende o arraial, virado para a direita.
enum FighterArt {
    enum Look: Hashable {
        case caipora, jaci, villager, guardsman(level: Int), cowhand, capoeira
    }

    static func draw(_ look: Look, step: Int, with pen: Pen) {
        switch look {
        case .caipora: caipora(step, pen)
        case .jaci: jaci(step, pen)
        case .villager:
            person(step, pen, shirt: Ink.hex(0xD9A441), trousers: Ink.hex(0x5B6B82))
            strawHat(pen, band: Ink.red)
            pen.line([(0.24, -0.06), (0.24, -0.74)], 0.045, Ink.wood)
            for x in [0.17, 0.24, 0.31] { pen.line([(x, -0.72), (x, -0.86)], 0.03, Ink.iron) }
        case .guardsman(let level):
            person(step, pen, shirt: Ink.blue, trousers: Ink.hex(0x39424E))
            strawHat(pen, band: level >= 3 ? Ink.gold : Ink.dark)
            if level >= 2 { pen.oval(-0.14, -0.33, 0.22, 0.26, level >= 3 ? Ink.stone : Ink.wood) }
            pen.line([(0.16, -0.36), (0.4, -0.52)], 0.05, Ink.hex(0xDDE2E6))
        case .cowhand:
            person(step, pen, shirt: Ink.hex(0x8A5C30), trousers: Ink.hex(0x6B4526))
            pen.oval(0.02, -0.68, 0.46, 0.12, Ink.darkWood)
            pen.oval(0.02, -0.74, 0.25, 0.18, Ink.wood)
            pen.curve((0.16, -0.36), (0.46, -0.72), (0.5, -0.4), 0.03, Ink.straw)
            pen.oval(0.5, -0.36, 0.16, 0.1, Ink.straw.opacity(0.5))
        case .capoeira:
            person(step, pen, shirt: Ink.skin, trousers: Ink.lime)
            pen.line([(-0.12, -0.24), (0.12, -0.24)], 0.05, Ink.hex(0xE0B23E))
            pen.oval(0.02, -0.68, 0.24, 0.1, Ink.dark)
            pen.line([(0.1, -0.38), (0.32, step == 0 ? -0.54 : -0.3)], 0.07, Ink.skin)
            pen.line([(-0.1, -0.38), (-0.3, step == 0 ? -0.28 : -0.52)], 0.07, Ink.skin)
        }
    }

    private static func person(_ step: Int, _ pen: Pen, shirt: Color, trousers: Color) {
        pen.shadow(0.4)
        let stride = step == 0 ? 0.07 : -0.03
        pen.line([(-0.05, -0.2), (-0.06 - stride, -0.02)], 0.09, trousers)
        pen.line([(0.05, -0.2), (0.06 + stride, -0.02)], 0.09, trousers)
        pen.box(0, -0.34, 0.27, 0.28, shirt, round: 0.08)
        pen.oval(0.02, -0.58, 0.24, 0.25, Ink.skin)
        pen.oval(0.08, -0.58, 0.035, 0.05, Ink.dark)
    }

    private static func strawHat(_ pen: Pen, band: Color) {
        pen.oval(0.02, -0.67, 0.44, 0.12, Ink.straw)
        pen.oval(0.02, -0.73, 0.23, 0.17, Ink.straw)
        pen.line([(-0.08, -0.69), (0.12, -0.69)], 0.035, band)
    }

    /// Guardião da mata, montado em um caititu.
    private static func caipora(_ step: Int, _ pen: Pen) {
        pen.shadow(0.85)
        let hide = Ink.hex(0x5A4A42), dark = Ink.hex(0x41352F)
        let stride = step == 0 ? 0.08 : -0.05
        for (x, sign) in [(-0.24, -1.0), (-0.12, 1.0), (0.14, -1.0), (0.26, 1.0)] {
            pen.line([(x, -0.2), (x + stride * sign, -0.02)], 0.08, dark)
        }
        pen.oval(-0.02, -0.34, 0.74, 0.4, hide)
        pen.oval(0.36, -0.36, 0.36, 0.3, hide)
        pen.oval(0.53, -0.32, 0.13, 0.13, dark)
        pen.shape([(0.26, -0.46), (0.28, -0.62), (0.38, -0.49)], dark)
        pen.oval(0.42, -0.4, 0.045, 0.05, .white)
        pen.line([(0.5, -0.26), (0.55, -0.34)], 0.035, Ink.lime)
        pen.line([(-0.3, -0.5), (0.16, -0.5)], 0.06, Ink.hex(0x8D7B70))
        // Cavaleiro de cabelo de fogo e roupa de folhas.
        pen.line([(-0.02, -0.52), (0.1, -0.24)], 0.1, Ink.paleSkin)
        pen.shape([(-0.18, -0.46), (-0.12, -0.8), (0.12, -0.8), (0.16, -0.46), (0.0, -0.4)], Ink.hex(0x3E8E4E))
        pen.shape([(-0.06, -0.46), (0, -0.8), (0.12, -0.8), (0.16, -0.46)], Ink.hex(0x2F7040))
        pen.oval(0.02, -0.95, 0.27, 0.28, Ink.paleSkin)
        pen.shape([(0.14, -1.05), (0.1, -1.18), (-0.08, -1.16), (-0.24, -1.26), (-0.22, -1.1), (-0.38, -1.02),
                   (-0.22, -0.94), (-0.26, -0.8), (-0.08, -0.86), (-0.04, -1.02)], Ink.hex(0xE2622B))
        pen.oval(0.1, -0.95, 0.04, 0.055, Ink.dark)
        pen.line([(-0.1, -0.5), (0.5, -1.02)], 0.045, Ink.wood)
        pen.shape([(0.46, -1.06), (0.66, -1.16), (0.54, -0.96)], Ink.hex(0xDDE2E6))
        pen.line([(0.08, -0.72), (0.22, -0.78)], 0.08, Ink.paleSkin)
    }

    /// Arqueira de manto claro.
    private static func jaci(_ step: Int, _ pen: Pen) {
        pen.shadow(0.5)
        let stride = step == 0 ? 0.08 : -0.03
        pen.shape([(-0.1, -0.72), (-0.34 - stride / 2, -0.1), (0.02, -0.14), (0.08, -0.7)], Ink.hex(0xC9D4EA))
        pen.line([(-0.05, -0.3), (-0.06 - stride, -0.02)], 0.09, Ink.hex(0x5C4A7A))
        pen.line([(0.06, -0.3), (0.07 + stride, -0.02)], 0.09, Ink.hex(0x5C4A7A))
        pen.box(0.02, -0.5, 0.26, 0.4, Ink.hex(0x6C5A94), round: 0.09)
        pen.line([(-0.1, -0.36), (0.14, -0.36)], 0.045, Ink.gold)
        pen.oval(-0.05, -0.84, 0.34, 0.38, Ink.dark)
        pen.line([(-0.14, -0.86), (-0.2, -0.5)], 0.14, Ink.dark)
        pen.oval(0.05, -0.82, 0.24, 0.27, Ink.skin)
        pen.oval(0.11, -0.82, 0.04, 0.055, Ink.dark)
        pen.line([(-0.06, -0.94), (0.16, -0.92)], 0.05, Ink.hex(0xDDE7F2))
        pen.curve((0.3, -0.98), (0.58, -0.58), (0.3, -0.18), 0.055, Ink.wood)
        pen.line([(0.3, -0.98), (0.3, -0.18)], 0.018, Ink.lime)
        pen.line([(0.04, -0.58), (0.4, -0.58)], 0.07, Ink.skin)
        pen.line([(0.18, -0.58), (0.62, -0.58)], 0.03, Ink.hex(0xDDE2E6))
    }
}
