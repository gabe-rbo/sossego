import ArraialRules
import SwiftUI

/// O desenho das construções. A base fica na origem e a torre sobe.
enum TowerArt {
    static func draw(_ kind: TowerKind, level: Int, path: TowerPath?, with pen: Pen) {
        pen.oval(0, 0.06, 1.35, 0.56, .black.opacity(0.2))
        switch kind {
        case .watch: watch(level, path, pen)
        case .barracks: barracks(level, path, pen)
        case .healer: healer(level, path, pen)
        case .mortar: mortar(level, path, pen)
        }
        // Os pontos do nível, para não depender só do tamanho.
        let count = min(level, 3)
        for index in 0..<count {
            let x = (Double(index) - Double(count - 1) / 2) * 0.2
            pen.oval(x, 0.3, 0.15, 0.15, Ink.dark)
            pen.oval(x, 0.3, 0.1, 0.1, level == 5 ? Ink.fire : level == 4 ? Ink.gold : Ink.lime)
        }
    }

    private static func flag(_ x: Double, _ y: Double, _ color: Color, _ pen: Pen) {
        pen.line([(x, y), (x, y - 0.42)], 0.04, Ink.darkWood)
        pen.shape([(x, y - 0.42), (x + 0.3, y - 0.33), (x, y - 0.22)], color)
    }

    private static func watch(_ level: Int, _ path: TowerPath?, _ pen: Pen) {
        let top = -0.72 - 0.1 * Double(min(level, 4))
        pen.line([(-0.4, 0.08), (-0.27, top)], 0.1, Ink.darkWood)
        pen.line([(0.4, 0.08), (0.27, top)], 0.1, Ink.darkWood)
        pen.line([(-0.36, -0.12), (0.3, top + 0.22)], 0.05, Ink.wood)
        pen.line([(0.36, -0.12), (-0.3, top + 0.22)], 0.05, Ink.wood)
        if level >= 3 { pen.box(0, 0.02, 0.92, 0.16, Ink.stone, round: 0.06) }
        pen.box(0, top, 0.86, 0.12, Ink.wood)
        // O vigia, atrás do parapeito.
        pen.oval(0, top - 0.33, 0.2, 0.22, Ink.skin)
        pen.box(0, top - 0.16, 0.26, 0.2, path == .hunters ? Ink.green : path == .blowpipes ? Ink.red : Ink.blue)
        pen.box(0, top - 0.09, 0.82, 0.15, Ink.paleWood, round: 0.03)
        for x in [-0.36, -0.12, 0.12, 0.36] { pen.line([(x, top - 0.15), (x, top - 0.03)], 0.025, Ink.wood) }
        pen.line([(-0.36, top - 0.1), (-0.36, top - 0.5)], 0.05, Ink.darkWood)
        pen.line([(0.36, top - 0.1), (0.36, top - 0.5)], 0.05, Ink.darkWood)
        let roof = top - 0.46
        switch path {
        case .hunters:
            pen.shape([(-0.58, roof), (0, roof - 0.52), (0.58, roof)], Ink.hex(0x3F7150))
            pen.shape([(0, roof - 0.52), (0.58, roof), (0.12, roof)], Ink.hex(0x2F583D))
            pen.curve((0.5, top - 0.42), (0.86, top - 0.2), (0.5, top + 0.06), 0.06, Ink.darkWood)
            pen.line([(0.5, top - 0.42), (0.5, top + 0.06)], 0.02, Ink.lime)
            pen.line([(0.3, top - 0.18), (0.82, top - 0.18)], 0.035, Ink.iron)
        case .blowpipes:
            for x in stride(from: -0.56, through: 0.56, by: 0.16) {
                pen.shape([(x - 0.13, roof + 0.08), (x * 0.25, roof - 0.42), (x + 0.13, roof + 0.08)],
                          Int((x + 0.56) / 0.16).isMultiple(of: 2) ? Ink.hex(0x6FA052) : Ink.hex(0x53803C))
            }
            pen.line([(0.12, top - 0.24), (0.78, top - 0.36)], 0.07, Ink.straw)
            pen.line([(0.14, top - 0.1), (0.76, top - 0.16)], 0.07, Ink.darkStraw)
        case nil:
            pen.shape([(-0.56, roof), (0, roof - 0.44), (0.56, roof)], Ink.straw)
            pen.shape([(0, roof - 0.44), (0.56, roof), (0.14, roof)], Ink.darkStraw)
            if level >= 2 { flag(0, roof - 0.38, Ink.red, pen) }
        default: break
        }
        if level == 5 { flag(0, roof - 0.44, Ink.gold, pen) }
    }

    private static func barracks(_ level: Int, _ path: TowerPath?, _ pen: Pen) {
        let height = 0.42 + 0.07 * Double(min(level, 4))
        pen.box(0, 0.1 - height / 2, 1.06, height, Ink.lime, round: 0.03)
        pen.box(0.36, 0.1 - height / 2, 0.34, height, Ink.limeShade, round: 0.03)
        pen.box(0, 0.05, 1.08, 0.1, level >= 3 ? Ink.stone : Ink.hex(0xB9855A), round: 0.02)
        pen.box(0, -0.08, 0.27, 0.38, Ink.darkWood, round: 0.1)
        for x in [-0.34, 0.34] where level >= 2 {
            pen.box(x, -0.18, 0.18, 0.18, Ink.blue, round: 0.02)
            pen.line([(x, -0.27), (x, -0.09)], 0.025, Ink.lime)
        }
        let eave = 0.1 - height
        let roof: (Color, Color) = switch path {
        case .cowhands: (Ink.hex(0xB07A45), Ink.hex(0x8A5C30))
        case .capoeira: (Ink.hex(0xE0B23E), Ink.hex(0xB98A22))
        default: (Ink.tile, Ink.darkTile)
        }
        pen.shape([(-0.68, eave + 0.05), (-0.42, eave - 0.42), (0.42, eave - 0.42), (0.68, eave + 0.05)], roof.0)
        for x in [-0.36, -0.12, 0.12, 0.36] {
            pen.line([(x * 1.35, eave), (x, eave - 0.38)], 0.035, roof.1)
        }
        pen.line([(-0.42, eave - 0.42), (0.42, eave - 0.42)], 0.08, roof.1)
        switch path {
        case .cowhands:
            // Chapéu de couro.
            pen.oval(0, eave - 0.5, 0.7, 0.2, Ink.darkWood)
            pen.oval(0, eave - 0.6, 0.36, 0.28, Ink.wood)
            pen.line([(-0.17, eave - 0.54), (0.17, eave - 0.54)], 0.04, Ink.gold)
        case .capoeira:
            // Berimbau.
            pen.curve((-0.3, eave - 0.32), (-0.02, eave - 1.0), (0.42, eave - 1.0), 0.06, Ink.darkWood)
            pen.line([(-0.3, eave - 0.32), (0.42, eave - 1.0)], 0.02, Ink.iron)
            pen.oval(-0.12, eave - 0.48, 0.26, 0.26, Ink.fire)
        case nil:
            flag(-0.3, eave - 0.38, level >= 3 ? Ink.gold : Ink.blue, pen)
        default: break
        }
        if level == 5 { flag(0.46, eave - 0.36, Ink.gold, pen) }
    }

    private static func healer(_ level: Int, _ path: TowerPath?, _ pen: Pen) {
        let height = 0.62 + 0.09 * Double(min(level, 4))
        pen.shape([(-0.4, 0.1), (-0.32, 0.1 - height), (0.32, 0.1 - height), (0.4, 0.1)], Ink.lime)
        pen.shape([(0.12, 0.1), (0.1, 0.1 - height), (0.32, 0.1 - height), (0.4, 0.1)], Ink.limeShade)
        pen.box(0, -0.06, 0.24, 0.36, Ink.blue, round: 0.12)
        pen.oval(0, -0.38, 0.16, 0.16, Ink.hex(0xFFE9A8))
        // Ervas penduradas.
        for x in [-0.28, 0.28] where level >= 2 {
            pen.line([(x, -0.42), (x, -0.32)], 0.025, Ink.darkWood)
            pen.oval(x, -0.27, 0.12, 0.17, Ink.green)
        }
        let top = 0.1 - height
        let color: Color = path == .prayer ? Ink.purple : path == .thunder ? Ink.hex(0x3D5A80) : Ink.hex(0x4F86C6)
        pen.shape([(-0.48, top + 0.03), (0, top - 0.5), (0.48, top + 0.03)], color)
        pen.shape([(0, top - 0.5), (0.48, top + 0.03), (0.14, top + 0.03)], .black.opacity(0.18))
        let light = top - 0.62
        switch path {
        case .thunder:
            pen.line([(0, top - 0.45), (0, light - 0.12)], 0.05, Ink.iron)
            pen.glow(0, light - 0.08, 0.4, Ink.spark)
            pen.shape([(0.06, light - 0.34), (-0.14, light - 0.04), (0, light - 0.04), (-0.07, light + 0.18),
                       (0.15, light - 0.12), (0.02, light - 0.12)], Ink.gold)
        case .prayer:
            pen.glow(0, light, 0.42, Ink.hex(0xC9A8F0))
            for step in 0..<9 {
                let angle = Double(step) / 9 * 2 * .pi
                pen.oval(cos(angle) * 0.22, light + sin(angle) * 0.17, 0.08, 0.08, Ink.lime)
            }
            pen.oval(0, light, 0.15, 0.15, Ink.hex(0xEBDCFF))
        default:
            pen.glow(0, light, 0.2 + 0.06 * Double(level), Ink.hex(0x9ED3FF))
            pen.oval(0, light, 0.13 + 0.03 * Double(level), 0.13 + 0.03 * Double(level), Ink.hex(0xE2F3FF))
        }
        if level == 5 { flag(0.36, top + 0.02, Ink.gold, pen) }
    }

    private static func mortar(_ level: Int, _ path: TowerPath?, _ pen: Pen) {
        let height = 0.32 + 0.06 * Double(min(level, 4))
        pen.oval(0, 0.04, 1.14, 0.44, Ink.darkStone)
        pen.box(0, 0.04 - height / 2, 1.14, height, Ink.stone, round: 0.02)
        pen.oval(0, 0.04 - height, 1.14, 0.44, Ink.hex(0xB6BBC0))
        for (x, y) in [(-0.38, -0.04), (0.02, 0.06), (0.36, -0.06), (-0.16, -0.12), (0.2, -0.14)] {
            pen.line([(x - 0.08, y - 0.02), (x + 0.08, y - 0.02)], 0.03, Ink.darkStone)
        }
        let top = 0.02 - height
        switch path {
        case .fireworks:
            pen.box(0, top - 0.12, 0.8, 0.2, Ink.wood, round: 0.03)
            for (index, x) in [-0.26, 0.0, 0.26].enumerated() {
                let color = [Ink.red, Ink.gold, Ink.blue][index]
                pen.box(x, top - 0.42, 0.18, 0.5, color, round: 0.03)
                pen.shape([(x - 0.12, top - 0.66), (x, top - 0.88), (x + 0.12, top - 0.66)], Ink.lime)
                pen.line([(x - 0.08, top - 0.42), (x + 0.08, top - 0.42)], 0.05, Ink.lime)
            }
        case .pestle:
            pen.shape([(-0.4, top - 0.5), (-0.22, top + 0.02), (0.22, top + 0.02), (0.4, top - 0.5)], Ink.wood)
            pen.oval(0, top - 0.5, 0.8, 0.26, Ink.paleWood)
            pen.oval(0, top - 0.5, 0.6, 0.17, Ink.darkWood)
            pen.line([(0.02, top - 0.5), (0.2, top - 1.22)], 0.16, Ink.paleWood)
            pen.line([(0.18, top - 1.12), (0.22, top - 1.28)], 0.24, Ink.darkWood)
        default:
            pen.oval(-0.02, top - 0.12, 0.62, 0.42, Ink.iron)
            pen.line([(-0.06, top - 0.14), (0.22, top - 0.5)], 0.34 + 0.03 * Double(level), Ink.iron)
            pen.line([(0.14, top - 0.4), (0.24, top - 0.52)], 0.42 + 0.03 * Double(level), Ink.hex(0x565F69))
            pen.oval(0.27, top - 0.56, 0.26, 0.2, Ink.dark)
            if level >= 2 { pen.line([(-0.2, top - 0.02), (0.08, top - 0.02)], 0.07, Ink.gold) }
            if level >= 3 { pen.oval(-0.38, top + 0.04, 0.2, 0.2, Ink.dark); pen.oval(-0.44, top - 0.1, 0.18, 0.18, Ink.dark) }
        }
        if level == 5 { flag(-0.46, top + 0.04, Ink.gold, pen) }
    }
}
