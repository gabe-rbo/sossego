import LudoRules
import SuiteCore
import SuiteUI
import SwiftUI

enum LudoStyle {
    static let paper = Color(light: 0xFBF7EC, dark: 0x35322C)
    static let line = Color(light: 0x8F8468, dark: 0x6F6755)
    static let star = Color(light: 0x8F8468, dark: 0xA2977F)
    static let die = Color(light: 0xFFFEFA, dark: 0xF1EDE2)
    static let dieEdge = Color(light: 0x8F8468, dark: 0x3E382C)
    static let pip = Color(light: 0x33302A, dark: 0x2B2822)

    /// Uma cor e um desenho por lugar: a cor nunca é a única pista.
    struct Look {
        /// No feminino plural: "as azuis".
        let name: String
        let color, dark: Color
        /// O fundo da base e da reta final.
        let field: Color
        let ink: Color
        let mark: Mark
    }

    enum Mark { case ring, cross, triangle, square }

    static let looks: [Look] = [
        Look(name: "vermelhas", color: Color(light: 0xD8503F, dark: 0xDB5C4C), dark: Color(light: 0x7E2418, dark: 0x4F150D),
             field: Color(light: 0xE88A7C, dark: 0x8E3528), ink: .white, mark: .ring),
        Look(name: "azuis", color: Color(light: 0x3C7CC0, dark: 0x4F8FD3), dark: Color(light: 0x1B4371, dark: 0x122E50),
             field: Color(light: 0x7FAEDC, dark: 0x2A5688), ink: .white, mark: .cross),
        Look(name: "verdes", color: Color(light: 0x3F9560, dark: 0x4AA36C), dark: Color(light: 0x1C5231, dark: 0x113720),
             field: Color(light: 0x83C09A, dark: 0x2A6440), ink: .white, mark: .triangle),
        Look(name: "amarelas", color: Color(light: 0xF0BE3E, dark: 0xEBBB45), dark: Color(light: 0x8E6A10, dark: 0x5B430A),
             field: Color(light: 0xF4D683, dark: 0x8A6A1C), ink: Color(light: 0x4A3606, dark: 0x4A3606), mark: .square),
    ]

    /// A cor de cada lugar. A dois, vermelhas e verdes ficam frente a frente.
    static func look(_ seat: Int, players: Int) -> Look { looks[LudoBoard.arm(of: seat, players: players)] }

    static func drawPiece(_ context: inout GraphicsContext, _ look: Look, in rect: CGRect) {
        let side = rect.width
        let disc = Path(ellipseIn: rect.insetBy(dx: side * 0.07, dy: side * 0.07))
        context.fill(disc.offsetBy(dx: 0, dy: side * 0.06), with: .color(.black.opacity(0.3)))
        context.fill(disc, with: .color(look.color))
        context.stroke(disc, with: .color(look.dark), lineWidth: max(1, side * 0.06))
        let center = CGPoint(x: rect.midX, y: rect.midY), reach = side * 0.19
        var path = Path()
        switch look.mark {
        case .ring: path.addEllipse(in: CGRect(x: center.x - reach, y: center.y - reach, width: 2 * reach, height: 2 * reach))
        case .cross:
            for sign in [CGFloat(1), -1] {
                path.move(to: CGPoint(x: center.x - reach, y: center.y - sign * reach))
                path.addLine(to: CGPoint(x: center.x + reach, y: center.y + sign * reach))
            }
        case .triangle:
            path.addLines([CGPoint(x: center.x, y: center.y - reach * 1.2), CGPoint(x: center.x + reach * 1.15, y: center.y + reach * 0.8),
                           CGPoint(x: center.x - reach * 1.15, y: center.y + reach * 0.8)])
            path.closeSubpath()
        case .square: path.addRect(CGRect(x: center.x - reach, y: center.y - reach, width: 2 * reach, height: 2 * reach))
        }
        context.stroke(path, with: .color(look.ink), style: StrokeStyle(lineWidth: max(1.2, side * 0.09), lineCap: .round, lineJoin: .round))
    }

    static func drawDie(_ context: inout GraphicsContext, _ value: Int, in rect: CGRect) {
        let side = rect.width
        let face = Path(roundedRect: rect.insetBy(dx: side * 0.05, dy: side * 0.05), cornerRadius: side * 0.2)
        context.fill(face.offsetBy(dx: 0, dy: side * 0.05), with: .color(.black.opacity(0.25)))
        context.fill(face, with: .color(die))
        context.stroke(face, with: .color(dieEdge), lineWidth: max(1, side * 0.035))
        let spots: [(CGFloat, CGFloat)] = switch value {
        case 1: [(0, 0)]
        case 2: [(-1, -1), (1, 1)]
        case 3: [(-1, -1), (0, 0), (1, 1)]
        case 4: [(-1, -1), (1, 1), (-1, 1), (1, -1)]
        case 5: [(-1, -1), (1, 1), (-1, 1), (1, -1), (0, 0)]
        default: [(-1, -1), (1, 1), (-1, 1), (1, -1), (-1, 0), (1, 0)]
        }
        let radius = side * 0.085
        for (x, y) in spots {
            let center = CGPoint(x: rect.midX + x * side * 0.23, y: rect.midY + y * side * 0.23)
            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(pip))
        }
    }

    static func star(_ center: CGPoint, _ radius: CGFloat) -> Path {
        var path = Path()
        path.addLines((0..<10).map { index in
            let angle = CGFloat(index) * .pi / 5 - .pi / 2, reach = index.isMultiple(of: 2) ? radius : radius * 0.45
            return CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
        })
        path.closeSubpath()
        return path
    }
}

struct LudoPieceView: View {
    let look: LudoStyle.Look

    var body: some View {
        Canvas { context, size in LudoStyle.drawPiece(&context, look, in: CGRect(origin: .zero, size: size)) }
            .accessibilityHidden(true)
    }
}

/// O dado. Ao mudar `roll`, ele rola por um instante antes de mostrar o valor.
struct LudoDie: View {
    let value: Int
    let roll: Int
    @State private var shown: Int?
    @State private var tilt = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { context, size in LudoStyle.drawDie(&context, shown ?? value, in: CGRect(origin: .zero, size: size)) }
            .rotationEffect(.degrees(tilt))
            .accessibilityHidden(true)
            .onChange(of: roll) { old, new in
                guard new == old + 1, !reduceMotion else { return shown = nil }
                shown = value % 6 + 1
            }
            .task(id: roll) {
                guard shown != nil else { return }
                // Faces quaisquer: o valor já foi sorteado pelas regras.
                for turn in 1...4 {
                    withAnimation(.linear(duration: 0.07)) { tilt = [0, 14, -12, 8, 0][turn] }
                    shown = turn == 4 ? value : (value + turn * 2) % 6 + 1
                    do { try await Task.sleep(for: .milliseconds(70)) } catch { break }
                }
                shown = nil
                tilt = 0
            }
    }
}

/// Do caminho de cada cor para o papel de quinze por quinze casas, com a base de quem olha embaixo à esquerda.
struct LudoGeometry: Equatable {
    static let side = 15
    let cell: CGFloat
    /// O braço de quem olha.
    let viewer: Int
    /// Peças de cada cor.
    var pieces = 4

    var length: CGFloat { cell * CGFloat(Self.side) }

    /// Um quarto de volta no sentido do relógio por braço, a partir de quem olha.
    private func turned(_ row: CGFloat, _ column: CGFloat, _ arm: Int) -> CGPoint {
        var (x, y) = (column - 7, row - 7)
        for _ in 0..<(arm - viewer + 4) % 4 { (x, y) = (-y, x) }
        return CGPoint(x: (x + 7.5) * cell, y: (y + 7.5) * cell)
    }

    /// O centro de uma casa do caminho de um braço, de 1 a 56.
    private func center(arm: Int, step: Int) -> CGPoint {
        if step > LudoBoard.turnOff { return turned(CGFloat(14 - (step - LudoBoard.turnOff)), 7, arm) }
        let index = (step - 1) % 13, owner = arm + (step - 1) / 13
        // Subir a coluna, percorrer a linha do braço seguinte e virar a ponta.
        let (row, column): (Int, Int) = index < 5 ? (13 - index, 6) : index < 11 ? (8, 10 - index) : index == 11 ? (7, 0) : (6, 0)
        return turned(CGFloat(row), CGFloat(column), owner)
    }

    func center(square: Int) -> CGPoint { center(arm: 0, step: square + 1) }

    /// O centro de uma peça, sem dividir a casa com outras.
    func center(arm: Int, piece: Int, step: Int) -> CGPoint {
        let left = CGFloat(piece % 2), down = CGFloat(piece / 2)
        switch step {
        // Cada peça tem o seu canto na base e o seu lugar na chegada. Duas ficam lado a lado.
        case 0:
            let yard = yard(arm)
            return CGPoint(x: yard.midX + (2.3 * left - 1.15) * cell, y: yard.midY + (pieces == 2 ? 0 : 2.3 * down - 1.15) * cell)
        case LudoBoard.goal: return turned(7.62 + 0.42 * down, 6.72 + 0.56 * left, arm)
        default: return center(arm: arm, step: step)
        }
    }

    func rect(square: Int) -> CGRect { rect(center(square: square)) }
    func rect(arm: Int, step: Int) -> CGRect { rect(center(arm: arm, step: step)) }
    private func rect(_ center: CGPoint) -> CGRect { CGRect(x: center.x - cell / 2, y: center.y - cell / 2, width: cell, height: cell) }

    /// O quadrado de seis casas da base.
    func yard(_ arm: Int) -> CGRect {
        let center = turned(11.5, 2.5, arm)
        return CGRect(x: center.x - 3 * cell, y: center.y - 3 * cell, width: 6 * cell, height: 6 * cell)
    }

    /// O triângulo da chegada.
    func gate(_ arm: Int) -> Path {
        var path = Path()
        path.addLines([turned(7, 7, arm), turned(8.5, 5.5, arm), turned(8.5, 8.5, arm)])
        path.closeSubpath()
        return path
    }
}

/// O papel do tabuleiro: só muda com o tamanho e as regras.
struct LudoPaper: View, Equatable {
    let geometry: LudoGeometry
    let players: Int
    let hasStars: Bool

    var body: some View {
        Canvas { context, _ in
            LudoPaper.draw(&context, geometry, players: players, hasStars: hasStars)
        }
        .accessibilityHidden(true)
    }

    static func draw(_ context: inout GraphicsContext, _ geometry: LudoGeometry, players: Int, hasStars: Bool) {
        let cell = geometry.cell, thin = max(0.75, cell * 0.03)
        let sheet = Path(roundedRect: CGRect(x: 0, y: 0, width: geometry.length, height: geometry.length), cornerRadius: cell * 0.5)
        context.fill(sheet, with: .color(LudoStyle.paper))
        for arm in 0..<4 {
            let isUsed = (0..<players).contains { LudoBoard.arm(of: $0, players: players) == arm }
            let look = LudoStyle.looks[arm], strength = isUsed ? 1 : 0.25
            let yard = geometry.yard(arm).insetBy(dx: cell * 0.18, dy: cell * 0.18)
            context.fill(Path(roundedRect: yard, cornerRadius: cell * 0.5), with: .color(look.field.opacity(strength)))
            for step in LudoBoard.turnOff + 1..<LudoBoard.goal {
                context.fill(Path(geometry.rect(arm: arm, step: step)), with: .color(look.field.opacity(strength)))
            }
            context.fill(Path(geometry.rect(arm: arm, step: 1)), with: .color(look.field.opacity(strength)))
            context.fill(geometry.gate(arm), with: .color(look.field.opacity(strength)))
        }
        var lines = Path()
        for square in 0..<LudoBoard.track { lines.addRect(geometry.rect(square: square)) }
        for arm in 0..<4 {
            for step in LudoBoard.turnOff + 1..<LudoBoard.goal { lines.addRect(geometry.rect(arm: arm, step: step)) }
            lines.addPath(geometry.gate(arm))
        }
        context.stroke(lines, with: .color(LudoStyle.line), lineWidth: thin)
        for arm in 0..<4 {
            // Os abrigos: um círculo na saída e uma estrela oito casas depois.
            let start = geometry.rect(arm: arm, step: 1)
            context.stroke(Path(ellipseIn: start.insetBy(dx: cell * 0.14, dy: cell * 0.14)), with: .color(LudoStyle.paper), lineWidth: max(1.5, cell * 0.07))
            if hasStars {
                let square = geometry.rect(arm: arm, step: 9)
                context.stroke(LudoStyle.star(CGPoint(x: square.midX, y: square.midY), cell * 0.36), with: .color(LudoStyle.star),
                               style: StrokeStyle(lineWidth: max(1.2, cell * 0.05), lineJoin: .round))
            }
        }
        context.stroke(sheet, with: .color(LudoStyle.line), lineWidth: 1.5)
    }
}

struct LudoArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(LudoStyle.paper))
            // O miolo do tabuleiro, maior que o cartão.
            let cell = size.height / 7.2
            let geometry = LudoGeometry(cell: cell, viewer: 0)
            context.translateBy(x: (size.width - geometry.length) / 2, y: (size.height - geometry.length) / 2)
            LudoPaper.draw(&context, geometry, players: 4, hasStars: true)
            for (arm, step) in [(0, 53), (0, 5), (1, 3), (2, 55), (2, 6), (3, 4), (3, 52)] {
                let center = geometry.center(arm: arm, piece: 0, step: step), side = cell * 0.82
                LudoStyle.drawPiece(&context, LudoStyle.looks[arm], in: CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side))
            }
            let die = cell * 1.9
            LudoStyle.drawDie(&context, 6, in: CGRect(x: 7.5 * cell - die / 2, y: 7.5 * cell - die / 2, width: die, height: die))
        }
    }
}
