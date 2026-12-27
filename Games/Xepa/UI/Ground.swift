import SwiftUI
import XepaRules

/// O chão de cada lugar, em ladrilhos que se repetem com pequenas diferenças.
enum Ground {
    /// Lado de um ladrilho, em casas.
    static let side = 8.0
    static let variants = 4

    struct Palette {
        var base: UInt32, joint: UInt32, stone: UInt32, stain: UInt32
    }

    static func palette(_ venue: Venue, isDark: Bool) -> Palette {
        switch venue {
        case .square: isDark ? Palette(base: 0x3A3D45, joint: 0x31343B, stone: 0x3E4149, stain: 0x34373F)
            : Palette(base: 0xD9D2C3, joint: 0xC8BFAE, stone: 0xE3DDCF, stain: 0xCDC5B5)
        case .alley: isDark ? Palette(base: 0x3B3733, joint: 0x302C29, stone: 0x413C37, stain: 0x332F2C)
            : Palette(base: 0xD3C0A6, joint: 0xBFA98C, stone: 0xDFCEB6, stain: 0xC4AF93)
        case .shed: isDark ? Palette(base: 0x33403F, joint: 0x2A3534, stone: 0x374544, stain: 0x2D3938)
            : Palette(base: 0xC9D5CF, joint: 0xB4C3BC, stone: 0xD5DFDA, stain: 0xBACAC2)
        }
    }

    static func draw(_ venue: Venue, variant: Int, isDark: Bool, with pen: Pen) {
        let colors = palette(venue, isDark: isDark)
        let half = side / 2
        // Um pouco maior que o ladrilho, para não aparecer emenda.
        pen.box(0, 0, side + 0.1, side + 0.1, Ink.hex(colors.base), round: 0)
        let joint = Ink.hex(colors.joint), stone = Ink.hex(colors.stone), stain = Ink.hex(colors.stain)
        switch venue {
        case .square, .alley:
            // Paralelepípedos em fiadas desencontradas.
            let (width, height) = venue == .square ? (2.0, 1.0) : (1.0, 1.0)
            for row in 0..<Int(side / height) {
                let y = -half + (Double(row) + 0.5) * height
                pen.line([(-half, y - height / 2), (half, y - height / 2)], 0.05, joint)
                let shift = row.isMultiple(of: 2) ? 0 : width / 2
                for column in 0..<Int(side / width) {
                    let x = -half + Double(column) * width + shift
                    pen.line([(x, y - height / 2), (x, y + height / 2)], 0.05, joint)
                    if (row * 7 + column * 5 + variant * 3) % 9 == 0, x + width <= half {
                        pen.box(x + width / 2, y, width - 0.14, height - 0.14, stone, round: 0.08)
                    }
                }
            }
        case .shed:
            for step in 0..<Int(side / 2) {
                let place = -half + Double(step) * 2
                pen.line([(place, -half), (place, half)], 0.05, joint)
                pen.line([(-half, place), (half, place)], 0.05, joint)
            }
            for step in 0..<4 {
                let (x, y) = (-half + 1 + Double((step * 3 + variant) % 4) * 2, -half + 1 + Double(step) * 2)
                pen.box(x, y, 1.9, 1.9, stone, round: 0.02)
            }
        }
        // O que ficou da feira: folhas, papel, manchas.
        switch variant {
        case 0:
            pen.oval(1.6, 2.2, 1.5, 0.8, stain)
        case 1:
            pen.oval(-2.2, -1.4, 0.44, 0.22, Ink.leaf.opacity(isDark ? 0.45 : 0.6))
            pen.oval(-1.9, -1.2, 0.3, 0.16, Ink.darkLeaf.opacity(isDark ? 0.45 : 0.5))
        case 2:
            pen.turned(24, at: 2.4, -2.1).box(0, 0, 0.62, 0.46, Ink.white.opacity(isDark ? 0.22 : 0.75), round: 0.02)
            pen.oval(-2.6, 2.4, 1.0, 0.6, stain)
        default:
            pen.turned(-15, at: -1.2, 1.4).line([(-0.3, 0), (0.3, 0)], 0.07, Ink.wood.opacity(0.5))
            pen.oval(2.8, 0.7, 0.3, 0.18, Ink.orange.opacity(0.4))
        }
    }

    /// O que há além da beirada: tijolos no beco, tábuas no galpão.
    static func drawWall(_ venue: Venue, isDark: Bool, with pen: Pen) {
        let isBrick = venue == .alley
        let base = Ink.hex(isBrick ? (isDark ? 0x4A2F2A : 0xB5705A) : (isDark ? 0x3A2F27 : 0xA98A68))
        let line = Ink.hex(isBrick ? (isDark ? 0x382420 : 0x9A5A47) : (isDark ? 0x2C231D : 0x8E7152))
        let half = side / 2
        pen.box(0, 0, side + 0.1, side + 0.1, base, round: 0)
        for row in 0..<Int(side) {
            let y = -half + Double(row)
            pen.line([(-half, y), (half, y)], 0.07, line)
            let (width, shift) = isBrick ? (2.0, row.isMultiple(of: 2) ? 0.0 : 1.0) : (8.0, Double(row * 3 % 8))
            for column in 0..<Int(side / width) {
                let x = -half + Double(column) * width + shift
                pen.line([(x, y), (x, y + 1)], 0.07, line)
            }
        }
    }

    /// Qual versão do ladrilho fica em cada posição.
    static func variant(_ column: Int, _ row: Int) -> Int {
        var value = UInt32(bitPattern: Int32(truncatingIfNeeded: column &* 73_856_093 ^ row &* 19_349_663))
        value ^= value >> 13
        value = value &* 0x5BD1_E995
        return Int((value ^ value >> 15) % UInt32(variants))
    }
}
