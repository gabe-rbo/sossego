import CoroaRules
import SwiftUI

/// Monstros virados para a direita, onde fica o grupo. O pé fica em `y` = 0,45.
enum MonsterArt {
    static func draw(_ kind: Monster, with pen: Pen) {
        pen.oval(0, 0.44, kind.isBoss ? 0.9 : 0.66, 0.14, .black.opacity(0.22))
        switch kind {
        case .slime: slime(Ink.green, Ink.darkGreen, pen)
        case .blueSlime: slime(Ink.hex(0x5AA2DE), Ink.darkBlue, pen)
        case .bat: bat(pen)
        case .mushroom: mushroom(pen)
        case .wolf: wolf(Ink.hex(0x7C7671), Ink.hex(0x565049), pen)
        case .snowWolf: wolf(Ink.white, Ink.hex(0xA9BFCB), pen)
        case .skeleton: skeleton(hasCrown: false, pen)
        case .boneGeneral: skeleton(hasCrown: true, pen)
        case .spider: spider(pen)
        case .crab: crab(pen)
        case .bandit: brute(skin: Ink.brown, clothes: Ink.hex(0x5B6B4A), isMasked: true, pen)
        case .goblin: brute(skin: Ink.hex(0x8DB255), clothes: Ink.darkWood, isMasked: false, pen)
        case .jellyfish: jellyfish(pen)
        case .fishman: fishman(pen)
        case .iceShard: crystal(pen)
        case .gargoyle: gargoyle(pen)
        case .acolyte: robe(Ink.darkRed, Ink.hex(0x5E1D22), pen)
        case .nerval: nerval(pen)
        case .livingArmor: armor(Ink.steel, Ink.darkSteel, Ink.blue, pen)
        case .blackKnight: armor(Ink.hex(0x4B4758), Ink.dark, Ink.red, pen)
        case .wraith: wraith(pen)
        case .imp: imp(pen)
        case .golem: golem(pen)
        case .seaSerpent: serpent(pen)
        case .griffin: griffin(pen)
        case .shadowKing: shadow(pen)
        case .dragon: dragon(pen)
        }
    }

    private static func eyes(_ x: Double, _ y: Double, _ gap: Double, _ color: Color = Ink.dark, size: Double = 0.07, _ pen: Pen) {
        pen.oval(x - gap / 2, y, size, size * 1.35, color)
        pen.oval(x + gap / 2, y, size, size * 1.35, color)
    }

    private static func slime(_ body: Color, _ edge: Color, _ pen: Pen) {
        for (color, inset) in [(edge, 0.0), (body, 0.035)] {
            var path = Path()
            path.move(to: pen.point(-0.38 + inset, 0.42 - inset))
            path.addCurve(to: pen.point(0, -0.24 + inset), control1: pen.point(-0.44 + inset, 0.05), control2: pen.point(-0.14, -0.02))
            path.addCurve(to: pen.point(0.38 - inset, 0.42 - inset), control1: pen.point(0.14, -0.02), control2: pen.point(0.44 - inset, 0.05))
            path.closeSubpath()
            pen.context.fill(path, with: .color(color))
        }
        pen.oval(-0.15, 0.1, 0.1, 0.14, .white.opacity(0.45))
        for x in [0.02, 0.2] {
            pen.oval(x, 0.2, 0.13, 0.16, Ink.white)
            pen.oval(x + 0.02, 0.21, 0.06, 0.08, Ink.dark)
        }
        pen.curve((0.03, 0.33), (0.12, 0.38), (0.21, 0.32), 0.03, edge)
    }

    private static func bat(_ pen: Pen) {
        let wing = Ink.hex(0x5D4672)
        for side in [-1.0, 1.0] {
            pen.shape([(0.08 * side, -0.05), (0.3 * side, -0.32), (0.52 * side, -0.2), (0.48 * side, 0.08), (0.36 * side, -0.02),
                       (0.26 * side, 0.12), (0.18 * side, 0.02)], wing)
            pen.shape([(0.04 * side, -0.14), (0.14 * side, -0.34), (0.17 * side, -0.08)], Ink.darkPurple)
        }
        pen.oval(0, 0, 0.34, 0.36, Ink.darkPurple)
        eyes(0.03, -0.04, 0.13, Ink.gold, pen)
        pen.shape([(-0.03, 0.06), (0.01, 0.14), (0.04, 0.06)], Ink.white)
        pen.shape([(0.05, 0.06), (0.09, 0.14), (0.12, 0.06)], Ink.white)
    }

    private static func mushroom(_ pen: Pen) {
        pen.box(0, 0.22, 0.34, 0.42, Ink.bone, round: 0.13)
        pen.shape([(-0.44, 0.06), (-0.34, -0.2), (0, -0.36), (0.34, -0.2), (0.44, 0.06), (0, 0.12)], Ink.red)
        for (x, y, size) in [(-0.2, -0.1, 0.13), (0.06, -0.22, 0.14), (0.24, -0.04, 0.1)] { pen.oval(x, y, size, size * 0.8, Ink.white) }
        eyes(0.05, 0.2, 0.15, Ink.dark, pen)
        pen.curve((-0.01, 0.32), (0.05, 0.28), (0.12, 0.32), 0.03, Ink.dark)
    }

    private static func wolf(_ fur: Color, _ shade: Color, _ pen: Pen) {
        for x in [-0.28, -0.16, 0.12, 0.24] { pen.line([(x, 0.18), (x + 0.02, 0.42)], 0.09, x == -0.16 || x == 0.12 ? shade : fur) }
        pen.curve((-0.32, 0.05), (-0.56, 0), (-0.52, -0.22), 0.13, shade)
        pen.oval(-0.04, 0.08, 0.7, 0.34, fur)
        pen.shape([(0.1, -0.02), (0.18, -0.24), (0.38, -0.2), (0.36, 0.1), (0.16, 0.2)], fur)
        pen.shape([(0.16, -0.18), (0.2, -0.4), (0.3, -0.2)], shade)
        pen.shape([(0.32, -0.18), (0.58, -0.04), (0.54, 0.05), (0.34, 0.08)], fur)
        pen.oval(0.56, -0.02, 0.07, 0.06, Ink.dark)
        pen.oval(0.36, -0.1, 0.06, 0.06, Ink.red)
        pen.shape([(0.42, 0.05), (0.45, 0.13), (0.48, 0.05)], Ink.white)
    }

    private static func skeleton(hasCrown: Bool, _ pen: Pen) {
        if hasCrown { pen.shape([(-0.16, -0.12), (0.12, -0.12), (0.1, 0.42), (-0.42, 0.42)], Ink.darkRed) }
        for x in [-0.09, 0.09] { pen.line([(x * 0.6, 0.18), (x, 0.42)], 0.06, Ink.bone) }
        pen.line([(0, -0.1), (0, 0.18)], 0.06, Ink.boneShade)
        for y in [-0.04, 0.04, 0.12] { pen.line([(-0.13, y), (0.13, y)], 0.045, Ink.bone) }
        pen.line([(-0.13, -0.05), (-0.25, 0.14)], 0.05, Ink.bone)
        pen.line([(0.13, -0.05), (0.3, 0.06)], 0.05, Ink.bone)
        pen.line([(0.26, 0.14), (0.46, -0.32)], hasCrown ? 0.08 : 0.055, Ink.steel)
        pen.line([(0.24, 0.02), (0.38, 0.09)], 0.045, Ink.darkGold)
        pen.oval(0, -0.26, 0.32, 0.3, Ink.bone)
        pen.box(0.03, -0.12, 0.18, 0.09, Ink.bone, round: 0.03)
        eyes(0.04, -0.26, 0.14, Ink.dark, size: 0.08, pen)
        if hasCrown {
            pen.shape([(-0.18, -0.36), (-0.2, -0.54), (-0.08, -0.45), (0, -0.58), (0.08, -0.45), (0.2, -0.54), (0.18, -0.36)], Ink.gold)
            pen.oval(-0.3, 0.12, 0.3, 0.36, Ink.darkSteel)
            pen.oval(-0.3, 0.12, 0.14, 0.18, Ink.gold)
        }
    }

    private static func spider(_ pen: Pen) {
        for side in [-1.0, 1.0] {
            for (knee, foot) in [(-0.22, 0.02), (-0.12, 0.2), (0, 0.32), (0.1, 0.42)] {
                pen.line([(0.08 * side, 0.12), (0.34 * side, knee), (0.5 * side, foot)], 0.045, Ink.dark)
            }
        }
        pen.oval(-0.1, 0.06, 0.46, 0.42, Ink.hex(0x4A3A55))
        pen.shape([(-0.16, -0.06), (-0.04, -0.06), (-0.1, 0.06), (-0.04, 0.18), (-0.16, 0.18), (-0.1, 0.06)], Ink.red)
        pen.oval(0.18, 0.16, 0.26, 0.24, Ink.dark)
        for (x, y) in [(0.16, 0.1), (0.25, 0.1), (0.14, 0.18), (0.27, 0.18)] { pen.oval(x, y, 0.05, 0.05, Ink.gold) }
    }

    private static func crab(_ pen: Pen) {
        for side in [-1.0, 1.0] {
            for y in [0.24, 0.32, 0.4] { pen.line([(0.2 * side, 0.2), (0.44 * side, y - 0.06), (0.46 * side, y + 0.03)], 0.05, Ink.darkRed) }
            pen.line([(0.26 * side, 0.12), (0.42 * side, -0.08)], 0.07, Ink.darkRed)
            pen.oval(0.44 * side, -0.18, 0.24, 0.24, Ink.red)
            pen.shape([(0.44 * side, -0.18), (0.38 * side, -0.34), (0.5 * side, -0.34)], Ink.dark)
            pen.line([(0.09 * side, 0.02), (0.1 * side, -0.12)], 0.035, Ink.darkRed)
            pen.oval(0.1 * side, -0.14, 0.1, 0.1, Ink.white)
            pen.oval(0.1 * side + 0.015, -0.14, 0.05, 0.05, Ink.dark)
        }
        pen.oval(0, 0.18, 0.62, 0.38, Ink.red)
        pen.oval(-0.08, 0.1, 0.24, 0.1, .white.opacity(0.3))
    }

    private static func brute(skin: Color, clothes: Color, isMasked: Bool, _ pen: Pen) {
        for x in [-0.1, 0.1] { pen.box(x, 0.34, 0.14, 0.2, Ink.dark, round: 0.04) }
        pen.box(0, 0.12, 0.38, 0.32, clothes, round: 0.08)
        pen.line([(-0.19, 0.24), (0.19, 0.24)], 0.05, Ink.gold)
        pen.line([(-0.18, 0.04), (-0.28, 0.2)], 0.1, clothes)
        pen.line([(0.18, 0.04), (0.32, 0.1)], 0.1, clothes)
        pen.oval(0.34, 0.1, 0.1, 0.1, skin)
        pen.oval(0, -0.18, 0.4, 0.38, skin)
        if isMasked {
            pen.line([(0.34, 0.1), (0.52, -0.12)], 0.06, Ink.steel)
            pen.shape([(-0.2, -0.22), (-0.16, -0.38), (0.16, -0.38), (0.2, -0.22)], Ink.darkRed)
            pen.shape([(-0.2, -0.12), (0.2, -0.12), (0.06, 0.06), (-0.12, 0.06)], Ink.darkRed)
            eyes(0.05, -0.17, 0.15, Ink.dark, size: 0.055, pen)
        } else {
            pen.line([(0.34, 0.16), (0.42, -0.24)], 0.05, Ink.darkWood)
            pen.oval(0.43, -0.28, 0.17, 0.22, Ink.wood)
            for side in [-1.0, 1.0] { pen.shape([(0.16 * side, -0.24), (0.42 * side, -0.32), (0.18 * side, -0.08)], skin) }
            eyes(0.05, -0.2, 0.16, Ink.red, pen)
            pen.line([(-0.04, -0.06), (0.14, -0.06)], 0.03, Ink.dark)
            pen.shape([(0.08, -0.06), (0.11, -0.13), (0.14, -0.06)], Ink.white)
        }
    }

    private static func jellyfish(_ pen: Pen) {
        for (x, bend) in [(-0.22, -0.1), (-0.08, 0.08), (0.08, -0.08), (0.22, 0.1)] {
            pen.curve((x, 0), (x + bend, 0.2), (x, 0.38), 0.06, Ink.hex(0xC58AD6))
        }
        pen.shape([(-0.34, 0.04), (-0.32, -0.2), (-0.16, -0.36), (0.16, -0.36), (0.32, -0.2), (0.34, 0.04), (0.17, 0), (0, 0.06), (-0.17, 0)],
                  Ink.hex(0xDDB0EA))
        pen.oval(-0.14, -0.2, 0.12, 0.16, .white.opacity(0.5))
        eyes(0.06, -0.12, 0.16, Ink.dark, pen)
    }

    private static func fishman(_ pen: Pen) {
        pen.line([(0.36, 0.42), (0.36, -0.36)], 0.045, Ink.darkGold)
        for x in [0.27, 0.36, 0.45] { pen.line([(0.36, -0.28), (x, -0.32), (x, -0.44)], 0.035, Ink.gold) }
        for x in [-0.1, 0.1] {
            pen.line([(x, 0.2), (x, 0.4)], 0.1, Ink.teal)
            pen.shape([(x - 0.08, 0.44), (x + 0.16, 0.44), (x, 0.34)], Ink.darkGreen)
        }
        pen.oval(0, 0.08, 0.38, 0.4, Ink.teal)
        pen.oval(0.05, 0.12, 0.22, 0.28, Ink.hex(0xCDE6B8))
        pen.line([(0.14, 0.02), (0.36, 0.1)], 0.08, Ink.teal)
        pen.shape([(-0.06, -0.3), (-0.3, -0.48), (-0.26, -0.1), (-0.16, -0.06)], Ink.orange)
        pen.oval(0.02, -0.2, 0.42, 0.34, Ink.teal)
        pen.oval(0.12, -0.26, 0.13, 0.13, Ink.gold)
        pen.oval(0.14, -0.26, 0.05, 0.09, Ink.dark)
        pen.line([(0.06, -0.1), (0.22, -0.12)], 0.03, Ink.dark)
    }

    private static func crystal(_ pen: Pen) {
        pen.shape([(-0.36, 0.3), (-0.3, 0), (-0.18, 0.4)], Ink.darkIce)
        pen.shape([(0.36, 0.3), (0.32, -0.04), (0.16, 0.4)], Ink.darkIce)
        pen.shape([(0, -0.46), (0.22, -0.12), (0.16, 0.42), (-0.16, 0.42), (-0.22, -0.12)], Ink.darkIce)
        pen.shape([(0, -0.46), (0.06, -0.1), (0.02, 0.42), (-0.16, 0.42), (-0.22, -0.12)], Ink.ice)
        pen.shape([(-0.02, -0.38), (-0.04, -0.12), (-0.16, -0.12)], .white.opacity(0.7))
        eyes(0.02, 0.04, 0.16, Ink.darkBlue, pen)
    }

    private static func gargoyle(_ pen: Pen) {
        for side in [-1.0, 1.0] {
            pen.shape([(0.1 * side, 0), (0.32 * side, -0.44), (0.56 * side, -0.3), (0.5 * side, 0.12), (0.34 * side, 0)], Ink.darkStone)
        }
        pen.oval(0, 0.18, 0.42, 0.44, Ink.stone)
        for x in [-0.14, 0.14] { pen.oval(x, 0.38, 0.2, 0.14, Ink.darkStone) }
        pen.line([(-0.16, 0.08), (-0.2, 0.32)], 0.09, Ink.stone)
        pen.line([(0.16, 0.08), (0.24, 0.32)], 0.09, Ink.stone)
        for side in [-1.0, 1.0] { pen.shape([(0.06 * side, -0.26), (0.2 * side, -0.48), (0.18 * side, -0.16)], Ink.darkStone) }
        pen.oval(0.02, -0.14, 0.34, 0.3, Ink.stone)
        eyes(0.06, -0.16, 0.14, Ink.orange, pen)
        pen.line([(0, -0.05), (0.14, -0.05)], 0.03, Ink.dark)
    }

    private static func robe(_ cloth: Color, _ shade: Color, _ pen: Pen) {
        pen.shape([(-0.14, -0.16), (0.14, -0.16), (0.3, 0.42), (-0.3, 0.42)], cloth)
        pen.shape([(-0.02, -0.1), (0.05, -0.1), (0.1, 0.42), (-0.04, 0.42)], shade)
        pen.line([(0.12, 0), (0.34, 0.06)], 0.11, cloth)
        pen.shape([(-0.2, -0.08), (-0.2, -0.3), (0, -0.46), (0.2, -0.3), (0.2, -0.08)], cloth)
        pen.oval(0.04, -0.2, 0.24, 0.26, Ink.dark)
        eyes(0.06, -0.2, 0.1, Ink.gold, size: 0.05, pen)
        pen.glow(0.42, 0, 0.18, Ink.purple)
        pen.oval(0.42, 0, 0.12, 0.12, Ink.hex(0xC9A2EA))
    }

    private static func nerval(_ pen: Pen) {
        pen.shape([(-0.16, -0.12), (-0.5, 0.42), (0.36, 0.42), (0.16, -0.12)], Ink.darkPurple)
        pen.shape([(-0.12, -0.12), (0.12, -0.12), (0.2, 0.42), (-0.2, 0.42)], Ink.purple)
        pen.line([(0, -0.06), (0, 0.4)], 0.05, Ink.gold)
        pen.line([(0.38, 0.42), (0.38, -0.36)], 0.05, Ink.dark)
        pen.glow(0.38, -0.44, 0.22, Ink.red)
        pen.oval(0.38, -0.44, 0.16, 0.16, Ink.red)
        pen.line([(0.12, 0), (0.38, 0.04)], 0.1, Ink.purple)
        for side in [-1.0, 1.0] { pen.shape([(0.04 * side, -0.1), (0.3 * side, -0.3), (0.2 * side, 0)], Ink.darkPurple) }
        pen.oval(0.01, -0.24, 0.28, 0.3, Ink.hex(0xC9BFD6))
        pen.shape([(-0.15, -0.26), (-0.12, -0.44), (0.08, -0.44), (0.16, -0.28), (0.02, -0.34)], Ink.dark)
        pen.shape([(-0.02, -0.12), (0.1, -0.12), (0.06, 0.06)], Ink.dark)
        eyes(0.05, -0.24, 0.11, Ink.red, size: 0.05, pen)
    }

    private static func armor(_ metal: Color, _ shade: Color, _ plume: Color, _ pen: Pen) {
        for x in [-0.11, 0.11] { pen.box(x, 0.32, 0.17, 0.24, shade, round: 0.04) }
        pen.shape([(-0.24, -0.08), (0.24, -0.08), (0.18, 0.24), (-0.18, 0.24)], metal)
        pen.line([(0, -0.06), (0, 0.22)], 0.03, shade)
        for side in [-1.0, 1.0] { pen.oval(0.25 * side, -0.02, 0.2, 0.18, shade) }
        pen.line([(0.26, 0.02), (0.36, 0.16)], 0.1, metal)
        pen.line([(0.36, 0.22), (0.44, -0.4)], 0.08, Ink.steel)
        pen.line([(0.27, 0.1), (0.48, 0.14)], 0.05, Ink.darkGold)
        pen.box(0, -0.24, 0.3, 0.3, metal, round: 0.08)
        pen.box(0.03, -0.24, 0.24, 0.07, Ink.dark)
        eyes(0.05, -0.24, 0.11, plume, size: 0.04, pen)
        pen.curve((0, -0.4), (-0.2, -0.56), (-0.26, -0.26), 0.09, plume)
    }

    private static func wraith(_ pen: Pen) {
        let cloth = Ink.hex(0xB9C4DE)
        pen.shape([(-0.24, -0.1), (-0.16, -0.36), (0, -0.44), (0.16, -0.36), (0.24, -0.1), (0.28, 0.34), (0.14, 0.24), (0.04, 0.4), (-0.08, 0.25),
                   (-0.2, 0.38), (-0.28, 0.2)], cloth.opacity(0.88))
        pen.line([(0.2, -0.02), (0.42, -0.1)], 0.09, cloth)
        pen.line([(-0.2, 0), (-0.38, 0.1)], 0.09, cloth)
        pen.oval(0.03, -0.18, 0.26, 0.28, Ink.hex(0x3A4260))
        eyes(0.05, -0.2, 0.11, Ink.ice, pen)
        pen.oval(0.05, -0.09, 0.06, 0.08, Ink.ice)
    }

    private static func imp(_ pen: Pen) {
        for side in [-1.0, 1.0] { pen.shape([(0.08 * side, 0.02), (0.42 * side, -0.26), (0.36 * side, 0.12)], Ink.darkRed) }
        pen.curve((-0.1, 0.28), (-0.46, 0.4), (-0.4, 0.12), 0.05, Ink.red)
        for x in [-0.08, 0.08] { pen.line([(x, 0.24), (x, 0.42)], 0.08, Ink.darkRed) }
        pen.oval(0, 0.14, 0.28, 0.32, Ink.red)
        for side in [-1.0, 1.0] { pen.shape([(0.05 * side, -0.24), (0.17 * side, -0.46), (0.18 * side, -0.14)], Ink.bone) }
        pen.oval(0, -0.12, 0.38, 0.34, Ink.red)
        eyes(0.05, -0.14, 0.16, Ink.gold, pen)
        pen.shape([(-0.06, -0.04), (0.16, -0.04), (0.05, 0.03)], Ink.dark)
        pen.line([(0.12, 0.1), (0.3, 0.04)], 0.06, Ink.red)
        pen.glow(0.36, 0, 0.16, Ink.orange)
        pen.oval(0.36, 0, 0.1, 0.12, Ink.gold)
    }

    private static func golem(_ pen: Pen) {
        for x in [-0.16, 0.16] { pen.box(x, 0.32, 0.22, 0.26, Ink.darkStone, round: 0.04) }
        pen.box(0, 0.02, 0.6, 0.46, Ink.stone, round: 0.08)
        for side in [-1.0, 1.0] {
            pen.box(0.4 * side, -0.06, 0.22, 0.26, Ink.stone, round: 0.06)
            pen.box(0.42 * side, 0.2, 0.24, 0.24, Ink.darkStone, round: 0.06)
        }
        pen.box(0.02, -0.32, 0.32, 0.26, Ink.stone, round: 0.05)
        eyes(0.06, -0.32, 0.15, Ink.orange, pen)
        pen.shape([(0, -0.1), (0.1, 0), (0, 0.12), (-0.1, 0)], Ink.red)
        pen.line([(-0.24, -0.12), (-0.16, 0), (-0.22, 0.1)], 0.025, Ink.darkStone)
        pen.line([(0.2, 0.06), (0.26, 0.16)], 0.025, Ink.darkStone)
        pen.oval(-0.18, -0.2, 0.2, 0.08, Ink.green)
    }

    private static func serpent(_ pen: Pen) {
        let body = Ink.hex(0x2F8C94), shade = Ink.hex(0x1D5A66)
        pen.curve((-0.5, 0.4), (-0.44, -0.02), (-0.28, 0.4), 0.13, shade)
        pen.curve((-0.3, 0.4), (-0.12, -0.3), (0.06, 0.4), 0.17, body)
        pen.curve((0.02, 0.4), (-0.24, -0.34), (0.16, -0.3), 0.2, body)
        pen.shape([(-0.16, -0.06), (-0.34, -0.3), (-0.06, -0.26), (-0.08, -0.52), (0.12, -0.38)], Ink.orange)
        pen.oval(0.2, -0.28, 0.34, 0.24, body)
        pen.shape([(0.24, -0.38), (0.54, -0.26), (0.3, -0.2)], body)
        pen.shape([(0.24, -0.2), (0.48, -0.14), (0.24, -0.12)], shade)
        for x in [0.36, 0.44] { pen.shape([(x, -0.22), (x + 0.025, -0.13), (x + 0.05, -0.22)], Ink.white) }
        pen.oval(0.24, -0.32, 0.09, 0.09, Ink.gold)
        pen.oval(0.25, -0.32, 0.03, 0.07, Ink.dark)
        pen.oval(0, 0.42, 1.1, 0.12, Ink.hex(0x5AA2DE).opacity(0.7))
    }

    private static func griffin(_ pen: Pen) {
        pen.curve((-0.3, 0.14), (-0.58, 0.1), (-0.5, -0.12), 0.05, Ink.darkGold)
        for x in [-0.28, -0.16, 0.12, 0.22] { pen.line([(x, 0.18), (x, 0.42)], 0.09, x < 0 ? Ink.darkGold : Ink.gold) }
        pen.oval(-0.04, 0.12, 0.62, 0.32, Ink.hex(0xCF9A4C))
        for (tip, base, color) in [(-0.52, -0.36, Ink.boneShade), (-0.28, -0.56, Ink.bone)] {
            pen.shape([(0.06, 0.06), (-0.02, -0.28), (tip, base), (tip + 0.06, -0.14), (-0.22, 0.06)], color)
        }
        pen.shape([(0.02, 0.1), (0.12, -0.32), (0.34, -0.34), (0.36, -0.1), (0.24, 0.2)], Ink.white)
        pen.shape([(0.34, -0.32), (0.54, -0.2), (0.48, -0.1), (0.34, -0.18)], Ink.gold)
        pen.oval(0.29, -0.26, 0.07, 0.07, Ink.dark)
        pen.shape([(0.12, -0.3), (0.06, -0.46), (0.22, -0.36)], Ink.boneShade)
    }

    private static func shadow(_ pen: Pen) {
        pen.glow(0, 0, 0.62, Ink.darkPurple.opacity(0.8))
        for side in [-1.0, 1.0] {
            pen.shape([(0.1 * side, -0.06), (0.36 * side, -0.5), (0.58 * side, -0.24), (0.44 * side, -0.06), (0.5 * side, 0.2), (0.22 * side, 0.14)], Ink.dark)
            for y in [0.12, 0.2, 0.28] { pen.line([(0.24 * side, 0.12), (0.44 * side, y)], 0.04, Ink.darkPurple) }
        }
        pen.shape([(-0.24, -0.14), (0.24, -0.14), (0.3, 0.42), (0.12, 0.32), (0, 0.44), (-0.12, 0.32), (-0.3, 0.42)], Ink.darkPurple)
        pen.oval(0, -0.24, 0.36, 0.36, Ink.dark)
        pen.shape([(-0.18, -0.34), (-0.22, -0.58), (-0.08, -0.46), (0, -0.62), (0.08, -0.46), (0.22, -0.58), (0.18, -0.34)], Ink.purple)
        eyes(0.04, -0.24, 0.16, Ink.red, size: 0.08, pen)
        pen.shape([(-0.06, -0.12), (0, -0.06), (0.05, -0.11), (0.1, -0.06), (0.15, -0.13)], Ink.red)
    }

    private static func dragon(_ pen: Pen) {
        let body = Ink.hex(0xB23A34), shade = Ink.hex(0x7A2426)
        pen.curve((-0.26, 0.26), (-0.66, 0.5), (-0.54, 0), 0.1, shade)
        pen.shape([(-0.02, 0), (-0.2, -0.56), (-0.56, -0.46), (-0.42, -0.24), (-0.5, -0.06), (-0.28, -0.08), (-0.24, 0.1)], shade)
        for x in [-0.2, 0.12] {
            pen.oval(x, 0.28, 0.24, 0.26, body)
            pen.box(x + 0.05, 0.4, 0.24, 0.09, shade, round: 0.04)
        }
        pen.oval(-0.05, 0.12, 0.56, 0.42, body)
        pen.oval(0.06, 0.18, 0.3, 0.28, Ink.gold)
        pen.curve((0.06, 0), (0.06, -0.3), (0.26, -0.34), 0.18, body)
        pen.shape([(0.16, -0.44), (0.34, -0.46), (0.58, -0.3), (0.54, -0.22), (0.24, -0.22)], body)
        pen.shape([(0.26, -0.2), (0.52, -0.17), (0.28, -0.13)], shade)
        pen.shape([(0.2, -0.42), (0.02, -0.58), (0.12, -0.36)], Ink.bone)
        pen.oval(0.34, -0.37, 0.08, 0.08, Ink.gold)
        pen.oval(0.35, -0.37, 0.03, 0.06, Ink.dark)
        for (x, y) in [(-0.06, -0.12), (-0.2, 0), (-0.3, 0.12)] { pen.shape([(x - 0.06, y + 0.06), (x, y - 0.06), (x + 0.06, y + 0.04)], Ink.gold) }
    }
}
