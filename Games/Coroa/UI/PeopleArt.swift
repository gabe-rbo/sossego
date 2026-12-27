import CoroaRules
import SuiteCore
import SwiftUI

/// Heróis e moradores, com os pés perto do pé da casa.
enum PeopleArt {
    private struct Outfit {
        var skin = Ink.skin
        var hair = Ink.darkWood
        var shirt = Ink.blue
        var trim = Ink.darkBlue
        var legs = Ink.darkWood
        var isLong = false
        var hat: Hat = .none
    }

    private enum Hat { case none, helmet, witch, hood, bandana, scarf, straw, bald, bun, cap }

    private static func outfit(_ look: Person.Look) -> Outfit {
        switch look {
        case .hero(.tome):
            Outfit(shirt: Ink.blue, trim: Ink.steel, legs: Ink.hex(0x4A4F5E), hat: .helmet)
        case .hero(.lia):
            Outfit(skin: Ink.brown, hair: Ink.dark, shirt: Ink.purple, trim: Ink.gold, isLong: true, hat: .witch)
        case .hero(.bento):
            Outfit(skin: Ink.paleSkin, hair: Ink.hex(0xC98F4A), shirt: Ink.white, trim: Ink.gold, isLong: true)
        case .hero(.nina):
            Outfit(skin: Ink.brown, hair: Ink.hex(0x7A2F2A), shirt: Ink.hex(0x3F7F55), trim: Ink.darkGreen, legs: Ink.dark,
                   hat: .bandana)
        case .elder: Outfit(hair: Ink.white, shirt: Ink.hex(0x8C6A4F), trim: Ink.gold, isLong: true, hat: .bald)
        case .innkeeper: Outfit(hair: Ink.hex(0x8A8178), shirt: Ink.hex(0xB65C50), trim: Ink.white, isLong: true, hat: .bun)
        case .merchant: Outfit(skin: Ink.brown, hair: Ink.dark, shirt: Ink.hex(0x4F9A6B), trim: Ink.gold, hat: .straw)
        case .smith: Outfit(hair: Ink.darkRed, shirt: Ink.hex(0x6B5A50), trim: Ink.darkWood, legs: Ink.dark, hat: .bald)
        case .child: Outfit(hair: Ink.hex(0xD9A441), shirt: Ink.orange, trim: Ink.red)
        case .woman: Outfit(skin: Ink.brown, hair: Ink.dark, shirt: Ink.hex(0xC96F9A), trim: Ink.white, isLong: true, hat: .scarf)
        case .guardian: Outfit(shirt: Ink.red, trim: Ink.steel, legs: Ink.dark, hat: .helmet)
        case .sailor: Outfit(skin: Ink.brown, hair: Ink.dark, shirt: Ink.white, trim: Ink.blue, legs: Ink.darkBlue, hat: .cap)
        case .miner: Outfit(hair: Ink.dark, shirt: Ink.hex(0x8A7B52), trim: Ink.darkWood, legs: Ink.hex(0x4A4F5E), hat: .hood)
        }
    }

    /// - Parameter step: 0 parado, 1 e 2 os dois passos.
    static func draw(_ look: Person.Look, facing: GridDirection, step: Int = 0, with base: Pen) {
        if facing == .left { return figure(look, facing: .right, step: step, with: base.moved(0, 0, isMirrored: true)) }
        figure(look, facing: facing, step: step, with: base)
    }

    private static func figure(_ look: Person.Look, facing: GridDirection, step: Int, with base: Pen) {
        var isChild = false
        if case .child = look { isChild = true }
        let pen = isChild ? base.moved(0, 0.1, scale: 0.8) : base
        let outfit = outfit(look)
        let isSide = facing == .right, isBack = facing == .up
        let left = step == 1 ? 0.06 : 0.0, right = step == 2 ? 0.06 : 0.0
        pen.oval(0, 0.42, 0.56, 0.14, .black.opacity(0.22))
        // Pernas.
        let spread = isSide ? 0.05 : 0.1
        pen.box(-spread - (isSide ? left - right : 0), 0.32 - left / 2, 0.13, 0.2, outfit.legs, round: 0.04)
        pen.box(spread + (isSide ? left - right : 0), 0.32 - right / 2, 0.13, 0.2, outfit.legs, round: 0.04)
        // Corpo.
        if outfit.isLong {
            pen.shape([(-0.15, -0.04), (0.15, -0.04), (0.24, 0.38), (-0.24, 0.38)], outfit.shirt)
            pen.line([(-0.22, 0.36), (0.22, 0.36)], 0.045, outfit.trim)
        } else {
            pen.box(0, 0.11, 0.36, 0.32, outfit.shirt, round: 0.08)
            pen.box(0, 0.22, 0.36, 0.06, outfit.trim)
        }
        // Braços.
        let swing = (left - right) * 0.8
        if isSide {
            pen.line([(0, 0.04), (0.06 + swing, 0.2)], 0.1, outfit.shirt)
            pen.oval(0.07 + swing, 0.22, 0.09, 0.09, outfit.skin)
        } else {
            for side in [-1.0, 1.0] {
                pen.line([(0.17 * side, 0.03), (0.22 * side, 0.18 + swing * side)], 0.09, outfit.shirt)
                pen.oval(0.22 * side, 0.22 + swing * side, 0.09, 0.09, outfit.skin)
            }
        }
        if case .hero(.bento) = look, !isBack {
            // Um sol no peito.
            pen.oval(isSide ? 0.06 : 0, 0.11, 0.12, 0.12, Ink.gold)
        }
        if case .smith = look, !isBack { pen.box(0, 0.16, 0.24, 0.26, outfit.trim, round: 0.03) }
        // Cabeça.
        pen.oval(0, -0.2, 0.4, 0.4, outfit.skin)
        if outfit.hat != .bald || isBack {
            let hair = outfit.hair
            if isBack {
                pen.oval(0, -0.21, 0.42, 0.42, hair)
            } else if isSide {
                pen.shape([(0.14, -0.36), (-0.02, -0.42), (-0.2, -0.32), (-0.22, -0.12), (-0.1, -0.06), (-0.08, -0.24), (0.06, -0.28)], hair)
            } else {
                pen.shape([(-0.21, -0.14), (-0.2, -0.32), (0, -0.43), (0.2, -0.32), (0.21, -0.14), (0.13, -0.28), (-0.1, -0.29)], hair)
            }
        }
        if !isBack {
            for x in isSide ? [0.1] : [-0.075, 0.075] { pen.oval(x, -0.18, 0.045, 0.07, Ink.dark) }
        }
        if case .elder = look, !isBack {
            pen.shape(isSide ? [(0.02, -0.1), (0.2, -0.12), (0.12, 0.08)] : [(-0.14, -0.1), (0.14, -0.1), (0, 0.12)], Ink.white)
        }
        if case .smith = look, !isBack { pen.oval(isSide ? 0.08 : 0, -0.07, 0.24, 0.12, outfit.hair) }
        hat(outfit, isSide: isSide, isBack: isBack, pen)
    }

    private static func hat(_ outfit: Outfit, isSide: Bool, isBack: Bool, _ pen: Pen) {
        switch outfit.hat {
        case .none: break
        case .bald:
            guard !isBack else { return }
            for side in isSide ? [-1.0] : [-1, 1] { pen.oval(0.18 * side, -0.18, 0.08, 0.16, outfit.hair) }
        case .helmet:
            pen.shape([(-0.22, -0.2), (-0.2, -0.36), (0, -0.46), (0.2, -0.36), (0.22, -0.2), (0.12, -0.28), (-0.12, -0.28)], Ink.steel)
            pen.line([(-0.2, -0.27), (0.2, -0.27)], 0.04, Ink.darkSteel)
            pen.line([(0, -0.46), (0, -0.54)], 0.07, outfit.shirt)
        case .witch:
            pen.oval(0, -0.3, 0.62, 0.15, Ink.darkPurple)
            pen.shape([(-0.2, -0.32), (0.2, -0.32), (0.06, -0.56), (-0.12, -0.7)], outfit.shirt)
            pen.line([(-0.18, -0.35), (0.18, -0.35)], 0.05, outfit.trim)
        case .hood:
            pen.shape([(-0.23, -0.2), (-0.2, -0.38), (0, -0.44), (0.2, -0.38), (0.23, -0.2)], Ink.gold)
            if !isBack { pen.oval(isSide ? 0.16 : 0, -0.33, 0.1, 0.1, Ink.white) }
        case .bandana:
            pen.shape([(-0.21, -0.24), (-0.18, -0.38), (0, -0.43), (0.18, -0.38), (0.21, -0.24)], Ink.red)
            pen.shape([(-0.18, -0.3), (-0.34, -0.26), (-0.3, -0.14)], Ink.darkRed)
        case .scarf:
            pen.shape([(-0.23, -0.12), (-0.21, -0.34), (0, -0.45), (0.21, -0.34), (0.23, -0.12), (0.14, -0.3), (-0.14, -0.3)], Ink.white)
        case .straw:
            pen.oval(0, -0.32, 0.62, 0.15, Ink.darkGold)
            pen.box(0, -0.4, 0.32, 0.16, Ink.gold, round: 0.07)
        case .bun: pen.oval(isSide ? -0.12 : 0, -0.45, 0.17, 0.15, outfit.hair)
        case .cap:
            pen.box(0, -0.38, 0.34, 0.1, Ink.white, round: 0.04)
            pen.line([(-0.17, -0.33), (0.17, -0.33)], 0.05, Ink.blue)
        }
    }

    /// Um herói na batalha, virado para a esquerda, com a arma na mão.
    static func fighter(_ kind: HeroKind, isActing: Bool, isDown: Bool, with base: Pen) {
        if isDown {
            var pen = base.moved(0, 0.3)
            pen.context.rotate(by: .degrees(80))
            draw(.hero(kind), facing: .down, with: pen)
            return
        }
        let pen = base.moved(isActing ? -0.25 : 0, 0)
        draw(.hero(kind), facing: .left, with: pen)
        switch kind {
        case .tome:
            pen.line([(-0.16, 0.22), (-0.5, -0.2)], 0.075, Ink.steel)
            pen.line([(-0.12, 0.1), (-0.27, 0.2)], 0.05, Ink.darkGold)
        case .lia:
            pen.line([(-0.22, 0.4), (-0.32, -0.32)], 0.05, Ink.wood)
            pen.oval(-0.33, -0.38, 0.15, 0.15, Ink.ice)
        case .bento:
            pen.line([(-0.14, 0.22), (-0.36, -0.1)], 0.055, Ink.darkWood)
            pen.oval(-0.38, -0.14, 0.2, 0.2, Ink.gold)
        case .nina:
            pen.line([(-0.14, 0.22), (-0.36, 0.1)], 0.06, Ink.steel)
            pen.line([(0.02, 0.26), (-0.18, 0.34)], 0.06, Ink.steel)
        }
    }
}
