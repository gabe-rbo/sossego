import QuintalRules
import SwiftUI

/// As torres vistas de cima. Cada uma cabe em duas por duas casas, com a origem no meio.
enum TowerArt {
    /// O caixote com terra, igual para todas: é a parede do labirinto. As contas douradas contam os níveis.
    static func base(_ kind: TowerKind, level: Int, with pen: Pen) {
        pen.box(0.04, 0.07, 1.92, 1.9, .black.opacity(0.22), round: 0.26)
        let rim = [Ink.wood, Ink.wood, Ink.hex(0xC9925A), Ink.hex(0xD9A35F), Ink.gold][level - 1]
        pen.box(0, 0, 1.88, 1.88, Ink.darkWood, round: 0.24)
        pen.box(0, -0.03, 1.84, 1.8, rim, round: 0.22)
        for x in [-0.46, 0, 0.46] { pen.line([(x, -0.86), (x, -0.74)], 0.03, Ink.darkWood.opacity(0.55)) }
        pen.box(0, -0.03, 1.44, 1.4, floor(kind), round: 0.16)
        guard level > 1 else { return }
        for step in 0..<(level - 1) {
            let x = (Double(step) - Double(level - 2) / 2) * 0.26
            pen.oval(x, 0.79, 0.2, 0.2, Ink.darkWood)
            pen.oval(x, 0.78, 0.14, 0.14, Ink.spark)
        }
    }

    private static func floor(_ kind: TowerKind) -> Color {
        switch kind {
        case .slingshot: Ink.paleWood
        case .sprinkler: Ink.hex(0x6FA85E)
        case .slipper: Ink.hex(0xE8DCC2)
        case .jackfruit, .herb: Ink.soil
        case .popsicle: Ink.hex(0xBFE3F1)
        case .racket: Ink.hex(0x4D5A66)
        }
    }

    /// A parte de cima. As que miram apontam para a direita e são giradas na hora.
    static func head(_ kind: TowerKind, level: Int, with pen: Pen) {
        let size = 1 + Double(level - 1) * 0.05
        switch kind {
        case .slingshot:
            pen.line([(-0.62 * size, 0), (-0.08, 0)], 0.2 * size, Ink.darkWood)
            pen.curve((-0.08, 0), (0.3, -0.06), (0.4 * size, -0.42 * size), 0.17 * size, Ink.darkWood)
            pen.curve((-0.08, 0), (0.3, 0.06), (0.4 * size, 0.42 * size), 0.17 * size, Ink.darkWood)
            pen.line([(-0.6 * size, 0), (-0.1, 0)], 0.08, Ink.wood)
            pen.line([(0.4 * size, -0.42 * size), (-0.2, 0), (0.4 * size, 0.42 * size)], 0.06, Ink.red)
            pen.oval(-0.18, 0, 0.24 * size, 0.24 * size, level > 3 ? Ink.gold : Ink.darkSteel)
        case .sprinkler:
            for ring in [1.0, 0.72] {
                pen.context.stroke(Path(ellipseIn: pen.rect(-0.12, 0, ring, ring)), with: .color(Ink.hose), lineWidth: 0.11 * pen.unit)
            }
            pen.line([(-0.12, 0), (0.42 * size, 0)], 0.22 * size, Ink.darkSteel)
            pen.line([(-0.12, -0.03), (0.4 * size, -0.03)], 0.1, Ink.steel)
            pen.box(0.55 * size, 0, 0.2, 0.32 * size, Ink.yellow, round: 0.06)
            pen.oval(-0.12, 0, 0.34, 0.34, Ink.yellow)
            pen.oval(-0.12, 0, 0.16, 0.16, Ink.darkSteel)
        case .slipper:
            let sole = [0x2E9E8F, 0x2E9E8F, 0x3478C0, 0x7B59B5, 0xD8493F][level - 1]
            for side in [-1.0, 1.0] {
                let foot = pen.turned(side * 9, at: side * 0.3, 0)
                foot.box(0, 0.02, 0.48 * size, 1.2, Ink.dark.opacity(0.35), round: 0.24)
                foot.box(0, 0, 0.46 * size, 1.16, Ink.hex(UInt32(sole)), round: 0.23)
                foot.box(0, 0, 0.34 * size, 1.02, Ink.cream, round: 0.17)
                foot.line([(-0.16, 0.04), (0, -0.3), (0.16, 0.04)], 0.09, Ink.hex(UInt32(sole)))
            }
        case .jackfruit:
            for step in 0..<7 {
                let angle = Double(step) * 0.898
                pen.oval(cos(angle) * 0.4, sin(angle) * 0.4 - 0.04, 0.62 * size, 0.62 * size, step.isMultiple(of: 2) ? Ink.darkLeaf : Ink.leaf)
            }
            pen.oval(0, -0.04, 0.8, 0.8, Ink.leaf)
            pen.oval(-0.16, -0.24, 0.32, 0.24, Ink.paleLeaf.opacity(0.6))
            let spots = [(0.24, 0.2), (-0.32, 0.12), (0.12, -0.36), (-0.12, 0.42), (0.46, -0.18)]
            for spot in spots.prefix(max(2, level)) { jackfruit(spot.0, spot.1, 0.34, with: pen) }
        case .popsicle:
            pen.box(0, 0, 1.16 * size, 0.92 * size, Ink.hex(0x3C7FA8), round: 0.14)
            pen.box(0, -0.03, 1.08 * size, 0.82 * size, .white, round: 0.12)
            pen.box(0, 0, 0.9 * size, 0.62 * size, Ink.hex(0x9FD3E8), round: 0.08)
            let colors: [UInt32] = [0xE8505B, 0xF5A742, 0x8BC34A, 0xA06CD5]
            for (index, color) in colors.enumerated() {
                let x = (Double(index) - 1.5) * 0.215 * size
                pen.box(x, 0.01, 0.15 * size, 0.56 * size, Ink.hex(color), round: 0.07)
                pen.box(x - 0.03, -0.04, 0.035, 0.36, .white.opacity(0.6), round: 0.02)
                pen.box(x, -0.31 * size, 0.09, 0.09, Ink.cream, round: 0.02)
            }
        case .racket:
            pen.line([(-0.72 * size, 0), (-0.2, 0)], 0.22, Ink.dark)
            pen.line([(-0.68 * size, 0), (-0.42, 0)], 0.12, Ink.yellow)
            let net = Path(ellipseIn: pen.rect(0.24, 0, 0.98 * size, 0.86 * size))
            pen.context.fill(net, with: .color(Ink.hex(0x9FB4C4).opacity(0.55)))
            var strings = pen.context
            strings.clip(to: net)
            let grid = Pen(context: strings, unit: pen.unit)
            for step in -3...3 {
                grid.line([(0.24 + Double(step) * 0.15, -0.5), (0.24 + Double(step) * 0.15, 0.5)], 0.025, .white.opacity(0.85))
                grid.line([(-0.3, Double(step) * 0.14), (0.8, Double(step) * 0.14)], 0.025, .white.opacity(0.85))
            }
            pen.context.stroke(net, with: .color(level > 3 ? Ink.gold : Ink.yellow), lineWidth: 0.1 * pen.unit)
        case .herb:
            pen.oval(0.02, 0.04, 1.16, 1.16, .black.opacity(0.25))
            pen.oval(0, 0, 1.12, 1.12, Ink.darkClay)
            pen.oval(0, -0.02, 1.06, 1.04, Ink.clay)
            pen.oval(0, 0, 0.84, 0.82, Ink.soil)
            for step in 0..<(5 + level) {
                let sprig = pen.turned(Double(step) * 360 / Double(5 + level))
                sprig.line([(0, 0), (0.42 * size, 0)], 0.05, Ink.darkLeaf)
                for leaf in 1...3 {
                    let x = Double(leaf) * 0.15 * size
                    sprig.oval(x, -0.07, 0.15, 0.11, Ink.hex(0x86B79A))
                    sprig.oval(x, 0.07, 0.15, 0.11, Ink.hex(0x6FA587))
                }
            }
            pen.oval(0, 0, 0.16, 0.16, Ink.yellow)
        }
    }

    static func jackfruit(_ x: Double, _ y: Double, _ size: Double, with pen: Pen) {
        pen.oval(x + 0.02, y + 0.03, size * 1.25, size, .black.opacity(0.25))
        pen.oval(x, y, size * 1.25, size, Ink.darkJack)
        pen.oval(x, y - 0.02, size * 1.12, size * 0.86, Ink.jack)
        for dot in [(-0.3, -0.1), (0, -0.22), (0.3, -0.1), (-0.15, 0.15), (0.18, 0.15)] {
            pen.oval(x + dot.0 * size, y + dot.1 * size, size * 0.12, size * 0.12, Ink.darkJack.opacity(0.7))
        }
    }

    /// Quais acompanham o alvo com o corpo.
    static func turns(_ kind: TowerKind) -> Bool { kind == .slingshot || kind == .sprinkler || kind == .racket }
}

/// Os bichos vistos de cima, virados para a direita, com a origem no meio do corpo.
enum CritterArt {
    static func draw(_ kind: CritterKind, step: Int, with pen: Pen) {
        let sway = step == 0 ? 1.0 : -1.0
        switch kind {
        case .ant: ant(pen, sway, Ink.hex(0x8E3B2A), Ink.hex(0xB4523B), 1)
        case .termite: ant(pen, sway, Ink.hex(0xC9A46A), Ink.hex(0xF0DDB0), 0.8)
        case .roach:
            legs(pen, sway, reach: 0.36, spread: 0.2, Ink.hex(0x5A2E1A), 0.045)
            feelers(pen, 0.34, 0.42, Ink.hex(0x5A2E1A))
            pen.oval(-0.04, 0, 0.82, 0.44, Ink.hex(0x6E3820))
            pen.oval(-0.08, 0, 0.7, 0.34, Ink.hex(0x9A5430))
            pen.line([(-0.4, 0), (0.16, 0)], 0.025, Ink.hex(0x5A2E1A))
            pen.oval(0.26, 0, 0.24, 0.34, Ink.hex(0xC98B54))
            pen.oval(-0.16, -0.08, 0.3, 0.07, .white.opacity(0.3))
        case .pillbug:
            legs(pen, sway, reach: 0.34, spread: 0.18, Ink.hex(0x4A5058), 0.04)
            feelers(pen, 0.36, 0.2, Ink.hex(0x4A5058))
            pen.oval(0, 0, 0.84, 0.58, Ink.hex(0x505862))
            pen.oval(0, -0.02, 0.76, 0.5, Ink.hex(0x8A95A1))
            for band in -2...2 {
                let x = Double(band) * 0.13
                let height = 0.23 * (1 - abs(Double(band)) * 0.16)
                pen.curve((x, -height), (x + 0.07, 0), (x, height), 0.04, Ink.hex(0x505862))
            }
            pen.oval(-0.04, -0.12, 0.34, 0.08, .white.opacity(0.35))
        case .mosquito:
            legs(pen, 1, reach: 0.36, spread: 0.12, Ink.dark, 0.025)
            let wing = pen.turned(step == 0 ? 0 : 14)
            wing.oval(-0.12, -0.28, 0.5, 0.2, Ink.hex(0xDCEBF5).opacity(0.85))
            let other = pen.turned(step == 0 ? 0 : -14)
            other.oval(-0.12, 0.28, 0.5, 0.2, Ink.hex(0xDCEBF5).opacity(0.85))
            pen.oval(-0.2, 0, 0.5, 0.15, Ink.hex(0x4B4F63))
            for x in [-0.34, -0.22, -0.1] { pen.line([(x, -0.05), (x, 0.05)], 0.035, .white.opacity(0.7)) }
            pen.oval(0.08, 0, 0.24, 0.22, Ink.hex(0x5E637B))
            pen.oval(0.24, 0, 0.15, 0.15, Ink.dark)
            pen.line([(0.3, 0), (0.54, 0)], 0.03, Ink.dark)
        case .slug:
            let bend = 0.05 * sway
            pen.curve((-0.56, 0), (-0.1, bend * 2), (0.3, 0), 0.36, Ink.hex(0x8C6B4A))
            pen.curve((-0.5, 0), (-0.1, bend * 2), (0.3, 0), 0.25, Ink.hex(0xC79F6E))
            for dot in [(-0.34, 0.04), (-0.16, -0.05), (0.02, 0.05)] { pen.oval(dot.0, dot.1 + bend, 0.09, 0.07, Ink.hex(0x8C6B4A)) }
            for side in [-1.0, 1.0] {
                pen.line([(0.4, side * 0.07), (0.6, side * 0.15)], 0.045, Ink.hex(0xC79F6E))
                pen.oval(0.62, side * 0.16, 0.08, 0.08, Ink.dark)
            }
        case .spider: spider(pen, sway, 1, Ink.hex(0x4A3A55), Ink.hex(0x7A5F8C))
        case .spiderling: spider(pen, sway, 0.55, Ink.hex(0x4A3A55), Ink.hex(0xA98BBB))
        case .beetle:
            legs(pen, sway, reach: 0.82, spread: 0.36, Ink.hex(0x1F2D2A), 0.1)
            pen.curve((0.6, 0), (0.95, 0.04), (1.05, -0.02 + 0.03 * sway), 0.13, Ink.hex(0x1F2D2A))
            for side in [-1.0, 1.0] { pen.curve((0.6, side * 0.16), (0.82, side * 0.34), (0.94, side * 0.16), 0.07, Ink.hex(0x1F2D2A)) }
            pen.oval(-0.14, 0, 1.36, 1.08, Ink.hex(0x1F3B36))
            pen.oval(-0.16, 0, 1.24, 0.96, Ink.hex(0x2F6B5E))
            pen.line([(-0.76, 0), (0.3, 0)], 0.04, Ink.hex(0x1F3B36))
            pen.oval(-0.2, -0.24, 0.8, 0.24, Ink.hex(0x6FC2A8).opacity(0.55))
            pen.oval(0.46, 0, 0.44, 0.74, Ink.hex(0x1F3B36))
            pen.oval(0.45, 0, 0.36, 0.64, Ink.hex(0x3F8474))
            for side in [-1.0, 1.0] { pen.oval(0.62, side * 0.2, 0.1, 0.1, Ink.yellow) }
        }
    }

    private static func legs(_ pen: Pen, _ sway: Double, reach: Double, spread: Double, _ color: Color, _ width: Double) {
        for side in [-1.0, 1.0] {
            for index in -1...1 {
                let x = Double(index) * spread
                let swing = 0.07 * sway * (index == 0 ? -1 : 1) * side * (reach / 0.36)
                pen.line([(x, 0), (x + Double(index) * 0.07 + swing, side * reach)], width, color)
            }
        }
    }

    private static func feelers(_ pen: Pen, _ x: Double, _ length: Double, _ color: Color) {
        for side in [-1.0, 1.0] { pen.curve((x, side * 0.05), (x + length * 0.5, side * 0.08), (x + length * 0.8, side * length * 0.6), 0.03, color) }
    }

    private static func ant(_ pen: Pen, _ sway: Double, _ dark: Color, _ pale: Color, _ size: Double) {
        let small = Pen(context: pen.context, unit: pen.unit * size)
        legs(small, sway, reach: 0.32, spread: 0.12, dark, 0.045)
        feelers(small, 0.34, 0.24, dark)
        small.oval(-0.26, 0, 0.42, 0.34, dark)
        small.oval(-0.27, -0.02, 0.32, 0.24, pale)
        small.oval(0.03, 0, 0.24, 0.2, dark)
        small.oval(0.27, 0, 0.26, 0.25, dark)
        small.oval(0.27, -0.02, 0.18, 0.16, pale)
    }

    private static func spider(_ pen: Pen, _ sway: Double, _ size: Double, _ dark: Color, _ pale: Color) {
        let small = Pen(context: pen.context, unit: pen.unit * size)
        for side in [-1.0, 1.0] {
            for (index, angle) in [-0.95, -0.35, 0.3, 0.9].enumerated() {
                let lean = angle + 0.1 * sway * (index.isMultiple(of: 2) ? 1 : -1) * side
                let (x, y) = (sin(lean), cos(lean) * side)
                small.line([(0.05, 0), (x * 0.36 + 0.05, y * 0.36), (x * 0.62 + 0.05, y * 0.5)], 0.05, dark)
            }
        }
        small.oval(-0.2, 0, 0.56, 0.5, dark)
        small.oval(-0.21, -0.02, 0.44, 0.38, pale)
        small.shape([(-0.34, 0), (-0.2, -0.1), (-0.06, 0), (-0.2, 0.1)], Ink.cream.opacity(0.85))
        small.oval(0.18, 0, 0.32, 0.3, dark)
        for side in [-1.0, 1.0] { small.oval(0.27, side * 0.07, 0.07, 0.07, Ink.red) }
    }
}
