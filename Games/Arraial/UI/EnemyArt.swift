import ArraialRules
import SwiftUI

/// O desenho de cada criatura, virada para a direita. `step` alterna os dois quadros do andar.
enum EnemyArt {
    static func draw(_ kind: EnemyKind, step: Int, with pen: Pen) {
        switch kind {
        case .visagem: visagem(step, pen)
        case .saci: saci(step, pen)
        case .corpoSeco: corpoSeco(step, pen)
        case .morcego: morcego(step, pen)
        case .lobisomem: lobisomem(step, pen)
        case .feiticeira: feiticeira(step, pen)
        case .mula: mula(step, pen)
        case .maeDoOuro: maeDoOuro(step, pen)
        case .mapinguari: mapinguari(step, pen)
        case .cuca: cuca(step, pen)
        case .boitata: boitata(step, pen)
        }
    }

    private static func visagem(_ step: Int, _ pen: Pen) {
        pen.shadow(0.5)
        let sway = step == 0 ? 0.04 : -0.04
        var sheet = Path()
        sheet.move(to: pen.point(-0.27, -0.08))
        sheet.addLine(to: pen.point(-0.27, -0.5))
        sheet.addCurve(to: pen.point(0.27, -0.5), control1: pen.point(-0.27, -0.93), control2: pen.point(0.27, -0.93))
        sheet.addLine(to: pen.point(0.27, -0.08))
        for (index, x) in [0.18, 0.09, 0, -0.09, -0.18, -0.27].enumerated() {
            sheet.addLine(to: pen.point(x + sway, index.isMultiple(of: 2) ? -0.18 : -0.06))
        }
        sheet.closeSubpath()
        pen.context.fill(sheet, with: .color(Ink.hex(0xDDE7F2)))
        pen.context.stroke(sheet, with: .color(Ink.hex(0x8FA3BC)), lineWidth: pen.unit * 0.035)
        pen.oval(0.02, -0.55, 0.1, 0.15, Ink.dark)
        pen.oval(0.19, -0.55, 0.09, 0.14, Ink.dark)
        pen.oval(0.11, -0.37, 0.1, 0.08, Ink.dark)
    }

    /// O redemoinho em que ele viaja, com o gorro por cima.
    private static func saci(_ step: Int, _ pen: Pen) {
        pen.shadow(0.4)
        let lean = step == 0 ? 0.05 : -0.05
        let dust = [Ink.hex(0xA98B62), Ink.hex(0xC6A97D), Ink.hex(0xDCC49C)]
        for (index, row) in [(-0.06, 0.18), (-0.17, 0.3), (-0.29, 0.42), (-0.41, 0.52)].enumerated() {
            pen.oval(index.isMultiple(of: 2) ? lean : -lean, row.0, row.1, 0.17, dust[index % 3])
        }
        pen.curve((-0.3, -0.36), (0, -0.2), (0.26, -0.38), 0.03, Ink.hex(0x8A6E48))
        pen.oval(0.02, -0.54, 0.38, 0.32, Ink.hex(0x7A5138))
        pen.oval(0.07, -0.56, 0.045, 0.065, Ink.dark)
        pen.oval(0.17, -0.56, 0.045, 0.065, Ink.dark)
        pen.curve((0.04, -0.47), (0.12, -0.41), (0.19, -0.48), 0.025, Ink.dark)
        pen.shape([(-0.2, -0.64), (-0.08, -0.92), (-0.28, -0.98 + lean), (0.1, -0.98), (0.24, -0.64)], Ink.red)
        pen.box(0.02, -0.65, 0.46, 0.08, Ink.hex(0x9E2C28), round: 0.04)
    }

    private static func corpoSeco(_ step: Int, _ pen: Pen) {
        pen.shadow(0.5)
        let bark = Ink.hex(0x8A7358), dark = Ink.hex(0x5C4A37)
        let stride = step == 0 ? 0.1 : -0.06
        pen.line([(-0.05, -0.38), (-0.06 - stride, -0.02)], 0.1, dark)
        pen.line([(0.05, -0.38), (0.06 + stride, -0.02)], 0.1, bark)
        pen.box(0, -0.52, 0.32, 0.42, bark, round: 0.1)
        for y in [-0.62, -0.53, -0.44] { pen.line([(-0.1, y), (0.1, y + 0.02)], 0.03, dark) }
        pen.line([(-0.1, -0.66), (0.2, -0.6), (0.4, -0.64)], 0.08, dark)
        pen.line([(0.1, -0.64), (0.3, -0.52), (0.46, -0.54)], 0.08, bark)
        pen.oval(0.03, -0.85, 0.32, 0.34, bark)
        pen.oval(0.0, -0.87, 0.1, 0.11, Ink.dark)
        pen.oval(0.14, -0.87, 0.09, 0.11, Ink.dark)
        pen.oval(0.01, -0.86, 0.035, 0.035, Ink.fire)
        pen.oval(0.15, -0.86, 0.035, 0.035, Ink.fire)
        pen.line([(-0.02, -1.0), (-0.08, -1.14)], 0.035, dark)
        pen.line([(0.06, -1.01), (0.1, -1.13)], 0.035, dark)
        pen.line([(0.0, -0.74), (0.14, -0.75)], 0.03, Ink.dark)
    }

    private static func morcego(_ step: Int, _ pen: Pen) {
        let wing = Ink.hex(0x4A3D63), body = Ink.hex(0x6A5788)
        let y = step == 0 ? -0.2 : 0.14
        for side in [-1.0, 1.0] {
            pen.shape([(0, -0.04), (side * 0.3, y - 0.1), (side * 0.6, y), (side * 0.46, y * 0.4 + 0.1),
                       (side * 0.3, y * 0.2 + 0.09), (side * 0.16, 0.13)], wing)
        }
        pen.oval(0, 0, 0.27, 0.34, body)
        pen.shape([(-0.12, -0.1), (-0.13, -0.28), (-0.01, -0.15)], body)
        pen.shape([(0.12, -0.1), (0.13, -0.28), (0.01, -0.15)], body)
        pen.oval(-0.05, -0.05, 0.06, 0.07, Ink.gold)
        pen.oval(0.06, -0.05, 0.06, 0.07, Ink.gold)
        pen.shape([(-0.04, 0.05), (0, 0.05), (-0.02, 0.11)], .white)
        pen.shape([(0.02, 0.05), (0.06, 0.05), (0.04, 0.11)], .white)
    }

    private static func lobisomem(_ step: Int, _ pen: Pen) {
        pen.shadow(0.72)
        let fur = Ink.hex(0x6C727B), dark = Ink.hex(0x4A4F58), pale = Ink.hex(0x9AA1AB)
        let stride = step == 0 ? 0.12 : -0.05
        pen.curve((-0.28, -0.5), (-0.55, -0.55), (-0.52, -0.25), 0.12, dark)
        pen.line([(-0.16, -0.36), (-0.22 - stride, -0.03)], 0.14, dark)
        pen.line([(0.02, -0.36), (0.02 + stride, -0.03)], 0.14, fur)
        pen.oval(-0.04, -0.56, 0.56, 0.5, fur)
        pen.oval(0.06, -0.5, 0.26, 0.32, pale)
        pen.line([(0.06, -0.66), (0.3, -0.46), (0.42, -0.36)], 0.12, dark)
        for x in [0.38, 0.44, 0.5] { pen.line([(x, -0.34), (x + 0.03, -0.27)], 0.025, .white) }
        pen.oval(0.2, -0.86, 0.38, 0.34, fur)
        pen.shape([(0.28, -0.88), (0.56, -0.8), (0.52, -0.71), (0.26, -0.71)], pale)
        pen.oval(0.54, -0.81, 0.07, 0.06, Ink.dark)
        pen.shape([(0.04, -0.95), (0.03, -1.18), (0.18, -1.0)], dark)
        pen.shape([(0.2, -1.0), (0.24, -1.2), (0.34, -0.96)], fur)
        pen.oval(0.27, -0.88, 0.075, 0.065, Ink.red)
        pen.shape([(0.4, -0.72), (0.45, -0.72), (0.425, -0.65)], .white)
    }

    private static func feiticeira(_ step: Int, _ pen: Pen) {
        pen.shadow(0.56)
        let robe = Ink.hex(0x4D3B73), dark = Ink.hex(0x35284F)
        let sway = step == 0 ? 0.03 : -0.03
        pen.shape([(-0.3 + sway, -0.02), (-0.16, -0.7), (0.16, -0.7), (0.3 + sway, -0.02)], robe)
        pen.shape([(-0.3 + sway, -0.02), (-0.16, -0.7), (-0.04, -0.7), (-0.12 + sway, -0.02)], dark)
        pen.oval(0.03, -0.76, 0.3, 0.3, Ink.hex(0xB9C7A0))
        pen.oval(0.08, -0.77, 0.06, 0.07, Ink.dark)
        pen.oval(0.17, -0.77, 0.055, 0.07, Ink.dark)
        pen.line([(0.08, -0.67), (0.17, -0.69)], 0.025, Ink.dark)
        pen.shape([(-0.24, -0.82), (0.26, -0.86), (0.1, -1.02), (-0.1, -1.34), (-0.12, -1.0)], dark)
        pen.line([(-0.26, -0.82), (0.3, -0.87)], 0.06, robe)
        pen.line([(0.36, -0.05), (0.38, -0.95)], 0.05, Ink.wood)
        pen.glow(0.38, -1.0, 0.24, Ink.hex(0x8BE07A))
        pen.oval(0.38, -1.0, 0.13, 0.13, Ink.hex(0xC8F7B4))
        pen.line([(0.12, -0.55), (0.36, -0.5)], 0.08, robe)
    }

    /// Corpo de mula com fogo no lugar da cabeça.
    private static func mula(_ step: Int, _ pen: Pen) {
        pen.shadow(0.95)
        let coat = Ink.hex(0x7B4A32), dark = Ink.hex(0x553022)
        let reach = step == 0 ? 0.16 : -0.08
        pen.line([(-0.28, -0.42), (-0.32 - reach, -0.03)], 0.1, dark)
        pen.line([(0.2, -0.42), (0.18 + reach, -0.03)], 0.1, dark)
        pen.line([(-0.2, -0.42), (-0.2 + reach, -0.03)], 0.1, coat)
        pen.line([(0.28, -0.42), (0.32 - reach, -0.03)], 0.1, coat)
        for x in [-0.32 - reach, 0.18 + reach, -0.2 + reach, 0.32 - reach] { pen.box(x, -0.03, 0.12, 0.07, Ink.dark) }
        pen.curve((-0.4, -0.6), (-0.62, -0.62), (-0.6, -0.32), 0.07, Ink.dark)
        pen.oval(0, -0.56, 0.86, 0.42, coat)
        pen.oval(-0.02, -0.48, 0.6, 0.2, dark.opacity(0.5))
        pen.line([(0.3, -0.62), (0.46, -0.84)], 0.22, coat)
        pen.box(0.47, -0.88, 0.26, 0.06, Ink.stone, round: 0.02)
        pen.glow(0.5, -1.08, 0.42, Ink.fire.opacity(0.7))
        let tip = step == 0 ? 0.0 : 0.07
        pen.shape([(0.32, -0.9), (0.3, -1.14), (0.4, -1.05), (0.46 - tip, -1.42), (0.56, -1.1),
                   (0.68, -1.24 + tip), (0.64, -0.9)], Ink.ember)
        pen.shape([(0.38, -0.9), (0.4, -1.06), (0.48, -1.24 + tip), (0.55, -1.04), (0.59, -0.9)], Ink.gold)
    }

    private static func maeDoOuro(_ step: Int, _ pen: Pen) {
        let flick = step == 0 ? 0.06 : -0.04
        pen.glow(0, 0, 0.62, Ink.gold.opacity(0.6))
        pen.shape([(0.05, -0.26), (-0.36, -0.2 + flick), (-0.28, -0.08), (-0.66, 0.02 - flick), (-0.28, 0.1),
                   (-0.4, 0.24 + flick), (0.05, 0.26)], Ink.fire)
        pen.oval(0.04, 0, 0.52, 0.52, Ink.gold)
        pen.oval(0.08, 0, 0.36, 0.36, Ink.hex(0xFFF1B8))
        pen.oval(0.08, -0.03, 0.06, 0.09, Ink.hex(0x9A5A14))
        pen.oval(0.2, -0.03, 0.055, 0.09, Ink.hex(0x9A5A14))
    }

    /// Um olho só e a boca na barriga.
    private static func mapinguari(_ step: Int, _ pen: Pen) {
        pen.shadow(1.2)
        let fur = Ink.hex(0x7A4B2A), dark = Ink.hex(0x55321B), pale = Ink.hex(0xA06B41)
        let stride = step == 0 ? 0.08 : -0.06
        pen.box(-0.24 - stride, -0.2, 0.32, 0.42, dark, round: 0.12)
        pen.box(0.22 + stride, -0.2, 0.32, 0.42, fur, round: 0.12)
        pen.oval(0, -0.8, 1.1, 1.12, fur)
        for x in stride_(-0.45, 0.45, 0.15) { pen.shape([(x - 0.08, -0.36), (x + 0.08, -0.36), (x, -0.18)], fur) }
        pen.line([(-0.46, -1.05), (-0.68, -0.6), (-0.6, -0.32)], 0.24, dark)
        pen.line([(0.46, -1.05), (0.72, -0.66), (0.66, -0.36)], 0.24, pale)
        for x in [0.58, 0.67, 0.76] { pen.line([(x, -0.3), (x + 0.02, -0.18)], 0.045, Ink.lime) }
        pen.oval(0.06, -0.68, 0.62, 0.4, Ink.hex(0x3A1512))
        for x in [-0.12, 0, 0.12, 0.24] {
            pen.shape([(x - 0.06, -0.83), (x + 0.06, -0.83), (x, -0.7)], Ink.lime)
            pen.shape([(x - 0.06, -0.52), (x + 0.06, -0.52), (x, -0.64)], Ink.lime)
        }
        pen.oval(0.1, -1.34, 0.62, 0.52, fur)
        pen.oval(0.2, -1.36, 0.27, 0.25, .white)
        pen.oval(0.24, -1.35, 0.13, 0.15, Ink.red)
        pen.oval(0.25, -1.35, 0.06, 0.08, Ink.dark)
        pen.line([(0.02, -1.54), (0.36, -1.48)], 0.07, dark)
    }

    private static func cuca(_ step: Int, _ pen: Pen) {
        pen.shadow(1.3)
        let shawl = Ink.hex(0x2F5D50), dark = Ink.hex(0x1F4038), skin = Ink.hex(0xA8B58A)
        let sway = step == 0 ? 0.04 : -0.04
        pen.shape([(-0.62 + sway, -0.02), (-0.44, -0.95), (0.36, -1.05), (0.6 + sway, -0.02)], shawl)
        pen.shape([(-0.62 + sway, -0.02), (-0.44, -0.95), (-0.14, -0.98), (-0.26 + sway, -0.02)], dark)
        for x in [-0.45, -0.15, 0.15, 0.45] { pen.oval(x + sway, -0.1, 0.12, 0.12, Ink.gold) }
        for x in stride_(-0.34, 0.2, 0.09) {
            pen.curve((x + 0.12, -1.5), (x - 0.22, -1.35), (x - 0.24 + sway, -0.9), 0.1, Ink.hex(0xCFD3D6))
        }
        pen.oval(0.16, -1.28, 0.58, 0.56, skin)
        pen.shape([(0.38, -1.34), (0.64, -1.16), (0.36, -1.18)], Ink.hex(0x8D9B70))
        pen.oval(0.2, -1.36, 0.14, 0.12, Ink.gold)
        pen.oval(0.38, -1.36, 0.12, 0.11, Ink.gold)
        pen.oval(0.22, -1.36, 0.05, 0.1, Ink.dark)
        pen.oval(0.4, -1.36, 0.045, 0.09, Ink.dark)
        pen.curve((0.16, -1.1), (0.3, -1.0), (0.42, -1.12), 0.04, Ink.dark)
        pen.shape([(-0.16, -1.42), (0.5, -1.52), (0.3, -1.68), (0.02, -1.68)], Ink.hex(0xCFD3D6))
        pen.line([(0.28, -0.85), (0.62, -0.72), (0.78, -0.86)], 0.14, skin)
        for y in [-0.98, -0.9, -0.82] { pen.line([(0.8, y + 0.04), (0.96, y - 0.02)], 0.035, Ink.lime) }
    }

    /// Só a cabeça: o corpo é desenhado ao longo do caminho.
    private static func boitata(_ step: Int, _ pen: Pen) {
        pen.glow(0.05, 0, 1.1, Ink.fire.opacity(0.65))
        let flick = step == 0 ? 0.08 : -0.06
        pen.shape([(-0.1, -0.42), (-0.5, -0.62 + flick), (-0.34, -0.3), (-0.72, -0.2 - flick), (-0.4, 0),
                   (-0.72, 0.22 + flick), (-0.34, 0.3), (-0.5, 0.6 - flick), (-0.1, 0.42)], Ink.ember)
        pen.oval(0.06, 0, 1.0, 0.86, Ink.fire)
        pen.shape([(0.2, -0.4), (0.82, -0.16), (0.82, 0.16), (0.2, 0.4)], Ink.fire)
        pen.oval(0.0, 0, 0.6, 0.5, Ink.gold.opacity(0.6))
        for y in [-0.24, 0.24] {
            pen.glow(0.3, y, 0.3, Ink.spark)
            pen.oval(0.3, y, 0.26, 0.2, .white)
            pen.oval(0.34, y, 0.08, 0.16, Ink.dark)
        }
        pen.line([(0.8, 0), (1.02, 0), (1.12, -0.08)], 0.04, Ink.red)
        pen.line([(1.02, 0), (1.12, 0.08)], 0.04, Ink.red)
    }

    private static func stride_(_ from: Double, _ to: Double, _ by: Double) -> [Double] {
        Array(stride(from: from, through: to, by: by))
    }
}
