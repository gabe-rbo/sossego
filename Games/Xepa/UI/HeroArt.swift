import SwiftUI
import XepaRules

/// Os feirantes e tudo o que eles jogam. Centro na origem, virados para a direita.
enum HeroArt {
    static func draw(_ kind: HeroKind, step: Int, with pen: Pen) {
        let index = HeroKind.allCases.firstIndex(of: kind)!
        let skin = Ink.skin[index]
        let shirt = [Ink.hex(0xF2A7B5), Ink.hex(0xF4E9CF), Ink.hex(0xFAFAF5), Ink.hex(0x55B7A6)][index]
        let lift = step == 1 ? 0.07 : 0.0
        pen.oval(0, 0.56, 0.74, 0.2, .black.opacity(0.25))
        // Pernas e chinelos.
        for (x, up) in [(-0.13, lift), (0.13, 0.07 - lift)] {
            pen.line([(x, 0.26), (x, 0.48 - up)], 0.13, kind == .nair ? skin : Ink.hex(0x46618C))
            pen.oval(x + 0.03, 0.53 - up, 0.2, 0.1, kind == .tiao ? Ink.blue : Ink.red)
        }
        // Corpo e avental.
        pen.box(0, 0.1, 0.52, 0.48, shirt, round: 0.14)
        if kind == .nair { pen.shape([(-0.26, 0.2), (0.26, 0.2), (0.34, 0.4), (-0.34, 0.4)], Ink.hex(0x7C5BA6)) }
        pen.box(0.04, 0.16, 0.34, 0.36, [Ink.leaf, Ink.blue, Ink.red, Ink.yellow][index], round: 0.06)
        pen.line([(-0.24, 0), (-0.34, 0.2 + lift)], 0.12, skin)
        pen.line([(0.24, 0), (0.38, 0.14 - lift)], 0.12, skin)
        // Cabeça.
        pen.oval(0, -0.3, 0.48, 0.48, skin)
        switch kind {
        case .nair:
            pen.shape([(-0.27, -0.28), (-0.2, -0.54), (0, -0.62), (0.2, -0.54), (0.27, -0.34), (0, -0.44)], Ink.red)
            for (x, y) in [(-0.12, -0.5), (0.06, -0.54), (0.16, -0.44)] { pen.oval(x, y, 0.06, 0.06, Ink.white) }
            pen.shape([(-0.24, -0.34), (-0.42, -0.4), (-0.38, -0.2)], Ink.red)
        case .tiao:
            pen.oval(0, -0.44, 0.86, 0.2, Ink.darkStraw)
            pen.oval(0, -0.47, 0.8, 0.16, Ink.straw)
            pen.box(0, -0.58, 0.42, 0.22, Ink.straw, round: 0.1)
            pen.line([(-0.2, -0.5), (0.2, -0.5)], 0.05, Ink.red)
            pen.curve((0, -0.2), (0.1, -0.24), (0.2, -0.19), 0.07, Ink.white)
        case .juca:
            pen.box(0, -0.52, 0.4, 0.14, Ink.white, round: 0.03)
            for x in [-0.14, 0.0, 0.14] { pen.oval(x, -0.63, 0.24, 0.22, Ink.white) }
        case .bibi:
            pen.oval(-0.04, -0.44, 0.52, 0.32, Ink.dark)
            pen.oval(-0.3, -0.4, 0.26, 0.28, Ink.dark)
            pen.oval(-0.2, -0.46, 0.1, 0.1, Ink.yellow)
        }
        for x in [0.02, 0.17] { pen.oval(x, -0.29, 0.055, 0.08, Ink.dark) }
        if kind != .tiao { pen.curve((0.03, -0.18), (0.11, -0.13), (0.18, -0.19), 0.035, Ink.dark) }
    }

    static func tomato(_ pen: Pen) {
        pen.oval(0, 0.02, 0.46, 0.42, Ink.darkRed)
        pen.oval(-0.01, 0, 0.4, 0.36, Ink.red)
        pen.oval(-0.08, -0.07, 0.1, 0.07, Ink.hex(0xF59A86))
        pen.shape([(-0.12, -0.16), (0, -0.1), (0.12, -0.16), (0.03, -0.2), (0, -0.28), (-0.03, -0.2)], Ink.leaf)
    }

    static func coconut(_ pen: Pen) {
        pen.oval(0, 0, 0.78, 0.78, Ink.darkLeaf)
        pen.oval(-0.02, -0.02, 0.68, 0.68, Ink.greenCoconut)
        pen.oval(-0.12, -0.16, 0.2, 0.14, Ink.paleLeaf)
        pen.shape([(0.06, -0.3), (0.26, -0.2), (0.3, 0.02)], Ink.white)
    }

    static func pineapple(_ pen: Pen) {
        pen.oval(0, 0.1, 0.52, 0.66, Ink.darkOrange)
        pen.oval(0, 0.1, 0.44, 0.58, Ink.straw)
        for offset in [-0.2, 0.0, 0.2] {
            pen.line([(-0.18, 0.1 + offset), (0.18, 0.24 + offset)], 0.025, Ink.darkStraw)
            pen.line([(0.18, 0.1 + offset), (-0.18, 0.24 + offset)], 0.025, Ink.darkStraw)
        }
        pen.shape([(-0.1, -0.18), (-0.26, -0.42), (-0.06, -0.32), (0, -0.56), (0.06, -0.32), (0.26, -0.42), (0.1, -0.18)], Ink.leaf)
    }

    static func thorn(_ pen: Pen) { pen.shape([(-0.24, -0.09), (0.28, 0), (-0.24, 0.09)], Ink.leaf) }

    static func fish(_ pen: Pen) {
        pen.shape([(-0.32, 0), (-0.62, -0.24), (-0.54, 0), (-0.62, 0.24)], Ink.darkSteel)
        pen.oval(0, 0, 0.92, 0.42, Ink.darkSteel)
        pen.oval(0, 0.03, 0.84, 0.32, Ink.steel)
        pen.curve((-0.3, -0.04), (0, -0.14), (0.28, -0.05), 0.04, Ink.blue)
        pen.oval(0.3, -0.03, 0.09, 0.09, Ink.dark)
    }

    static func pigeon(_ pen: Pen) {
        pen.shape([(-0.2, 0), (-0.62, -0.1), (-0.58, 0.12)], Ink.darkSteel)
        pen.oval(0, 0, 0.62, 0.36, Ink.darkSteel)
        pen.shape([(-0.16, -0.04), (0.16, -0.04), (-0.1, -0.5), (-0.3, -0.44)], Ink.steel)
        pen.oval(0.3, -0.12, 0.26, 0.24, Ink.hex(0x4F8F7F))
        pen.shape([(0.4, -0.16), (0.58, -0.09), (0.4, -0.06)], Ink.orange)
        pen.oval(0.34, -0.15, 0.06, 0.06, Ink.red)
    }

    static func broom(_ pen: Pen) {
        pen.line([(-0.36, -0.5), (0.12, 0.1)], 0.1, Ink.darkWood)
        pen.shape([(-0.06, 0.14), (0.18, -0.06), (0.54, 0.34), (0.14, 0.6)], Ink.straw)
        pen.line([(0.0, 0.18), (0.24, -0.02)], 0.08, Ink.red)
        pen.line([(0.18, 0.18), (0.32, 0.44)], 0.03, Ink.darkStraw)
        pen.line([(0.26, 0.1), (0.44, 0.34)], 0.03, Ink.darkStraw)
    }

    static func oil(_ pen: Pen) {
        pen.box(0.1, 0.1, 0.62, 0.6, Ink.oil, round: 0.1)
        pen.box(0.1, 0.18, 0.62, 0.24, Ink.white, round: 0.02)
        pen.box(0.1, -0.32, 0.2, 0.24, Ink.darkStraw, round: 0.04)
        pen.box(0.1, -0.46, 0.26, 0.12, Ink.red, round: 0.03)
        pen.oval(0.1, 0.18, 0.18, 0.2, Ink.oil)
        pen.oval(-0.38, 0.4, 0.22, 0.14, Ink.oil)
    }

    static func shout(_ pen: Pen) {
        pen.shape([(-0.4, -0.12), (0.12, -0.42), (0.12, 0.42), (-0.4, 0.12)], Ink.red)
        pen.oval(0.12, 0, 0.26, 0.86, Ink.darkRed)
        pen.box(-0.42, 0, 0.12, 0.28, Ink.dark)
        pen.line([(-0.26, 0.14), (-0.2, 0.42)], 0.12, Ink.dark)
        pen.curve((0.34, -0.26), (0.5, 0), (0.34, 0.26), 0.06, Ink.yellow)
        pen.curve((0.46, -0.4), (0.7, 0), (0.46, 0.4), 0.06, Ink.yellow)
    }

    static func gear(_ kind: Gear, _ pen: Pen) {
        switch kind {
        case .lunch:
            pen.box(0, 0.08, 0.86, 0.56, Ink.darkSteel, round: 0.1)
            pen.box(0, 0.02, 0.86, 0.44, Ink.steel, round: 0.1)
            pen.oval(-0.18, 0.02, 0.34, 0.26, Ink.white)
            pen.oval(0.2, 0.02, 0.32, 0.26, Ink.hex(0x5A3A2A))
            pen.line([(-0.2, -0.36), (-0.16, -0.5)], 0.05, Ink.steel)
            pen.line([(0.14, -0.36), (0.18, -0.5)], 0.05, Ink.steel)
        case .juice:
            pen.shape([(-0.3, -0.36), (0.3, -0.36), (0.22, 0.48), (-0.22, 0.48)], Ink.white.opacity(0.7))
            pen.shape([(-0.27, -0.16), (0.27, -0.16), (0.2, 0.44), (-0.2, 0.44)], Ink.hex(0xB8CC5A))
            pen.line([(0.06, 0.2), (0.2, -0.6), (0.36, -0.62)], 0.07, Ink.red)
        case .coffee:
            pen.oval(0.32, 0.06, 0.34, 0.32, Ink.white)
            pen.oval(0.32, 0.06, 0.18, 0.16, Ink.darkSteel)
            pen.box(-0.02, 0.1, 0.6, 0.52, Ink.white, round: 0.12)
            pen.oval(-0.02, -0.14, 0.58, 0.16, Ink.hex(0x4B2E20))
            pen.curve((-0.1, -0.3), (-0.2, -0.42), (-0.08, -0.56), 0.05, Ink.steel)
            pen.curve((0.1, -0.3), (0, -0.42), (0.12, -0.56), 0.05, Ink.steel)
        case .apron:
            pen.line([(-0.18, -0.4), (0, -0.56), (0.18, -0.4)], 0.05, Ink.darkRed)
            pen.shape([(-0.2, -0.42), (0.2, -0.42), (0.38, 0), (0.36, 0.52), (-0.36, 0.52), (-0.38, 0)], Ink.red)
            pen.box(0, 0.2, 0.4, 0.24, Ink.darkRed, round: 0.05)
        case .umbrella:
            pen.line([(0, -0.4), (0, 0.56)], 0.07, Ink.darkWood)
            for (index, color) in [Ink.red, Ink.white, Ink.red, Ink.white].enumerated() {
                let x = -0.6 + Double(index) * 0.3
                pen.shape([(0, -0.54), (x, 0), (x + 0.3, 0)], color)
            }
        case .magnet:
            pen.curve((-0.28, 0.3), (0, -0.86), (0.28, 0.3), 0.24, Ink.red)
            pen.line([(-0.27, 0.24), (-0.29, 0.4)], 0.24, Ink.white)
            pen.line([(0.27, 0.24), (0.29, 0.4)], 0.24, Ink.white)
        case .sandals:
            for x in [-0.22, 0.22] {
                pen.oval(x, 0, 0.36, 0.92, Ink.blue)
                pen.oval(x, 0, 0.28, 0.82, Ink.hex(0x8CC3EA))
                pen.line([(x - 0.12, 0.08), (x, -0.22), (x + 0.12, 0.08)], 0.07, Ink.yellow)
            }
        case .clover:
            pen.curve((0, 0), (0.06, 0.3), (0.2, 0.54), 0.07, Ink.darkLeaf)
            for (x, y) in [(-0.2, -0.2), (0.2, -0.2), (-0.2, 0.16), (0.2, 0.16)] { pen.oval(x, y, 0.38, 0.36, Ink.leaf) }
            for (x, y) in [(-0.2, -0.2), (0.2, -0.2), (-0.2, 0.16), (0.2, 0.16)] { pen.line([(0, 0), (x, y)], 0.03, Ink.paleLeaf) }
        }
    }

    static func arm(_ kind: Arm, _ pen: Pen) {
        switch kind {
        case .tomato: tomato(pen.scaled(1.9))
        case .broom: broom(pen)
        case .coconut: coconut(pen.scaled(1.2))
        case .oil: oil(pen)
        case .shout: shout(pen)
        case .pineapple: pineapple(pen.scaled(1.15))
        case .fish: fish(pen)
        case .pigeon: pigeon(pen)
        }
    }

    static func pickup(_ kind: Pickup.Kind, _ pen: Pen) {
        switch kind {
        case .pastel:
            pen.shape([(-0.42, 0.26), (-0.36, -0.2), (0.36, -0.26), (0.42, 0.2)], Ink.darkStraw)
            pen.shape([(-0.36, 0.2), (-0.31, -0.15), (0.31, -0.2), (0.36, 0.15)], Ink.straw)
            pen.oval(-0.1, 0, 0.12, 0.08, Ink.hex(0xF7DF9A))
            pen.oval(0.14, -0.05, 0.12, 0.08, Ink.hex(0xF7DF9A))
        case .whistle:
            pen.oval(-0.12, 0.06, 0.48, 0.44, Ink.blue)
            pen.box(0.18, -0.08, 0.44, 0.18, Ink.blue)
            pen.oval(-0.12, 0.06, 0.2, 0.18, Ink.dark)
        case .firecracker:
            pen.box(0, 0.08, 0.26, 0.56, Ink.red, round: 0.06)
            pen.box(0, 0.08, 0.26, 0.12, Ink.yellow, round: 0)
            pen.line([(0, -0.2), (0.1, -0.36)], 0.05, Ink.dark)
            pen.glow(0.12, -0.42, 0.18, Ink.yellow)
        case .coin:
            pen.oval(0, 0, 0.42, 0.42, Ink.darkStraw)
            pen.oval(0, 0, 0.34, 0.34, Ink.yellow)
            pen.line([(0, -0.08), (0, 0.08)], 0.06, Ink.darkStraw)
        case .crate:
            pen.box(0, 0.06, 1.1, 0.84, Ink.darkWood)
            for y in [-0.2, 0.06, 0.32] { pen.box(0, y, 1.0, 0.2, Ink.wood, round: 0.02) }
            for x in [-0.44, 0.44] { pen.box(x, 0.06, 0.12, 0.84, Ink.darkWood, round: 0.02) }
            pen.oval(-0.22, -0.4, 0.34, 0.3, Ink.red)
            pen.oval(0.12, -0.42, 0.36, 0.32, Ink.orange)
        }
    }

    static func seed(_ tier: Int, _ pen: Pen) {
        let color = [Ink.paleLeaf, Ink.hex(0x7CC7E8), Ink.hex(0xF6A04D)][tier]
        let size = [0.26, 0.32, 0.42][tier]
        pen.oval(0, 0, size * 0.86, size * 1.2, Ink.dark.opacity(0.65))
        pen.oval(0, 0, size * 0.62, size * 0.96, color)
        pen.oval(-size * 0.1, -size * 0.18, size * 0.2, size * 0.28, .white.opacity(0.8))
    }
}
