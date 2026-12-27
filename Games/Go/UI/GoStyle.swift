import GoRules
import SuiteCore
import SuiteUI
import SwiftUI

enum GoStyle {
    static let wood = Color(light: 0xE6C382, dark: 0x80643F)
    static let woodEdge = Color(light: 0xB8945A, dark: 0x57432A)
    static let line = Color(light: 0x6B5128, dark: 0x2A1F10)
    static let onWood = Color(light: 0x4E3A19, dark: 0xF3E7D0)
    static let blackStone = Color(light: 0x17191C, dark: 0x0C0D0F)
    static let blackShine = Color(light: 0x5B6067, dark: 0x4E535A)
    static let blackEdge = Color(light: 0x000000, dark: 0x000000)
    static let whiteStone = Color(light: 0xE4E0D4, dark: 0xD2CDC0)
    static let whiteShine = Color(light: 0xFFFFFF, dark: 0xF6F3EA)
    static let whiteEdge = Color(light: 0x6E6A5E, dark: 0x2F2B23)
    /// Última pedra: vermelho que aparece nas duas cores.
    static let lastMark = Color(light: 0xD9482B, dark: 0xE8583A)
    /// Anel de perigo: a cor acompanha a pedra, não o modo, para contrastar com ela.
    static let dangerOnBlack = Color(light: 0xFF8A70, dark: 0xFF8A70)
    static let dangerOnWhite = Color(light: 0xC62F22, dark: 0xB3261A)
    static let rejected = Color(light: 0xC62F22, dark: 0xFF8A70)

    static func draw(_ context: inout GraphicsContext, _ color: GoColor, in rect: CGRect) {
        let isWhite = color == .white
        let side = rect.width
        let stone = rect.insetBy(dx: side * 0.04, dy: side * 0.04)
        let disc = Path(ellipseIn: stone)
        context.fill(disc.offsetBy(dx: side * 0.02, dy: side * 0.05), with: .color(.black.opacity(0.28)))
        context.fill(disc, with: .radialGradient(
            Gradient(colors: isWhite ? [whiteShine, whiteStone] : [blackShine, blackStone]),
            center: CGPoint(x: stone.minX + stone.width * 0.35, y: stone.minY + stone.height * 0.3),
            startRadius: 0, endRadius: stone.width * 0.62))
        context.stroke(disc, with: .color(isWhite ? whiteEdge : blackEdge), lineWidth: max(0.75, side * 0.025))
    }

    /// Quadrado pequeno de território, com contorno da cor contrária.
    static func drawTerritory(_ context: inout GraphicsContext, _ color: GoColor, at center: CGPoint, cell: CGFloat) {
        let side = max(5, cell * 0.3)
        let square = Path(CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side))
        context.fill(square, with: .color(color == .white ? whiteShine : blackStone))
        context.stroke(square, with: .color(color == .white ? blackStone : whiteShine), lineWidth: 1)
    }
}

struct GoStoneView: View {
    let color: GoColor

    var body: some View {
        Canvas { context, size in GoStyle.draw(&context, color, in: CGRect(origin: .zero, size: size)) }
    }
}

struct GoArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(GoStyle.wood))
            let cell = size.height / 4.6
            // Cruzamentos contados a partir do centro do cartão.
            func center(_ row: Int, _ column: Int) -> CGPoint {
                CGPoint(x: size.width / 2 + CGFloat(column) * cell, y: size.height / 2 + CGFloat(row) * cell)
            }
            let reach = Int((size.width / cell / 2).rounded(.up))
            var lines = Path()
            for index in -reach...reach {
                lines.move(to: CGPoint(x: center(0, index).x, y: 0))
                lines.addLine(to: CGPoint(x: center(0, index).x, y: size.height))
                lines.move(to: CGPoint(x: 0, y: center(index, 0).y))
                lines.addLine(to: CGPoint(x: size.width, y: center(index, 0).y))
            }
            context.stroke(lines, with: .color(GoStyle.line), lineWidth: 1.2)
            let stones: [(Int, Int, GoColor)] = [
                (0, 0, .white), (-1, 0, .black), (0, -1, .black), (1, 0, .black), (0, 1, .white), (1, 1, .white),
                (-1, -2, .black), (-1, 1, .white),
            ]
            for (row, column, color) in stones {
                let middle = center(row, column)
                GoStyle.draw(&context, color, in: CGRect(x: middle.x - cell / 2, y: middle.y - cell / 2,
                                                         width: cell, height: cell))
            }
        }
    }
}
