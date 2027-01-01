import DamasChinesasRules
import SuiteCore
import SuiteUI
import SwiftUI

enum StarStyle {
    static let board = Color(light: 0xE9DCC3, dark: 0x453B30)
    static let edge = Color(light: 0xB79F78, dark: 0x625443)
    static let hole = Color(light: 0xCDB98F, dark: 0x2C251D)
    static let holeEdge = Color(light: 0x9F8759, dark: 0x6E5E4A)
    static let trace = Color(light: 0x5A4726, dark: 0xF0DFBF)

    /// Uma cor e um desenho por lugar: a cor nunca é a única pista.
    struct Look {
        /// No feminino plural: "as azuis".
        let name: String
        let color, dark: Color
        let ink: Color
        let mark: Mark
    }

    enum Mark { case ring, bar, dot, cross, triangle, square }

    static let looks: [Look] = [
        Look(name: "vermelhas", color: Color(light: 0xD8503F, dark: 0xD9594A), dark: Color(light: 0x7E2418, dark: 0x4F150D), ink: .white, mark: .ring),
        Look(name: "azuis", color: Color(light: 0x3C7CC0, dark: 0x4A8BD0), dark: Color(light: 0x1B4371, dark: 0x122E50), ink: .white, mark: .bar),
        Look(name: "verdes", color: Color(light: 0x3F9560, dark: 0x4AA36C), dark: Color(light: 0x1C5231, dark: 0x113720), ink: .white, mark: .triangle),
        Look(name: "amarelas", color: Color(light: 0xF0BE3E, dark: 0xEBBB45), dark: Color(light: 0x8E6A10, dark: 0x5B430A), ink: Color(light: 0x4A3606, dark: 0x4A3606), mark: .square),
        Look(name: "roxas", color: Color(light: 0x8E5BB5, dark: 0x9C6AC2), dark: Color(light: 0x4E2A6B, dark: 0x351A4B), ink: .white, mark: .cross),
        Look(name: "brancas", color: Color(light: 0xFAF8F2, dark: 0xF0ECE2), dark: Color(light: 0x7D7666, dark: 0x4A443A), ink: Color(light: 0x4B463B, dark: 0x4B463B), mark: .dot),
    ]

    /// Uma bola com o desenho do lugar, no quadrado `rect`.
    static func draw(_ context: inout GraphicsContext, seat: Int, in rect: CGRect) {
        let look = looks[seat], side = rect.width
        let ball = Path(ellipseIn: rect.insetBy(dx: side * 0.04, dy: side * 0.04))
        context.fill(ball.offsetBy(dx: 0, dy: side * 0.05), with: .color(.black.opacity(0.28)))
        context.fill(ball, with: .color(look.color))
        context.stroke(ball, with: .color(look.dark), lineWidth: max(1, side * 0.05))
        let center = CGPoint(x: rect.midX, y: rect.midY), reach = side * 0.19
        var path = Path()
        switch look.mark {
        case .ring: path.addEllipse(in: CGRect(x: center.x - reach, y: center.y - reach, width: 2 * reach, height: 2 * reach))
        case .bar:
            path.move(to: CGPoint(x: center.x, y: center.y - reach * 1.2))
            path.addLine(to: CGPoint(x: center.x, y: center.y + reach * 1.2))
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
        case .dot:
            let dot = reach * 0.75
            path.addEllipse(in: CGRect(x: center.x - dot, y: center.y - dot, width: 2 * dot, height: 2 * dot))
            return context.fill(path, with: .color(look.ink))
        }
        context.stroke(path, with: .color(look.ink), style: StrokeStyle(lineWidth: max(1.2, side * 0.08), lineCap: .round, lineJoin: .round))
    }
}

/// Uma bola avulsa, para o painel e para a peça que se move.
struct StarBall: View {
    let seat: Int

    var body: some View {
        Canvas { context, size in StarStyle.draw(&context, seat: seat, in: CGRect(origin: .zero, size: size)) }
            .accessibilityHidden(true)
    }
}

/// Da estrela para a tela, com a ponta de quem olha embaixo.
struct StarGeometry: Equatable {
    /// Distância entre casas vizinhas.
    let spacing: CGFloat
    /// O quanto a estrela passa das casas da borda.
    let margin: CGFloat
    let turns: Int

    init(fitting size: CGSize, point: Int) {
        // Doze intervalos de largura e dezesseis linhas de altura, mais a margem dos dois lados.
        spacing = max(6, min(120, min(size.width / 13.7, size.height / (16 * 0.866 + 1.9))))
        margin = spacing * 0.85
        turns = (Star.points - point) % Star.points
    }

    var size: CGSize { CGSize(width: spacing * 12 + 2 * margin, height: spacing * 16 * 0.866 + 2 * margin) }
    var ball: CGFloat { spacing * 0.8 }

    private func position(_ place: Star.Place) -> CGPoint {
        CGPoint(x: size.width / 2 + CGFloat(place.column) * spacing / 2, y: size.height / 2 + CGFloat(place.row) * spacing * 0.866)
    }

    func center(_ hole: Int) -> CGPoint { position(place(hole)) }

    /// A casa como se vê: linha e coluna já giradas.
    func place(_ hole: Int) -> Star.Place { Star.places[Star.turns[turns][hole]] }

    func rect(_ hole: Int, side: CGFloat) -> CGRect {
        let center = center(hole)
        return CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    func hole(at location: CGPoint) -> Int? {
        let nearest = (0..<Star.count).min { distance(location, center($0)) < distance(location, center($1)) }
        return nearest.flatMap { distance(location, center($0)) <= spacing * 0.56 ? $0 : nil }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// Um triângulo de casas com `reach` de folga em volta e cantos redondos.
    private func triangle(_ corners: [CGPoint], reach: CGFloat) -> CGPath {
        var path = Path()
        path.addLines(corners)
        path.closeSubpath()
        return path.cgPath.union(path.strokedPath(StrokeStyle(lineWidth: 2 * reach, lineJoin: .round)).cgPath)
    }

    /// A estrela inteira: dois triângulos grandes.
    var outline: Path {
        let up = [(4, 4, -8), (-8, 4, 4), (4, -8, 4)], down = up.map { (-$0.0, -$0.1, -$0.2) }
        let paths = [up, down].map { corners in
            triangle(corners.map { position(Star.Place(x: $0.0, y: $0.1, z: $0.2)) }, reach: margin * 0.94)
        }
        return Path(paths[0].union(paths[1]))
    }

    /// Uma ponta e a folga em volta das casas dela.
    func tip(_ point: Int) -> Path {
        let ends = Star.corner(point).filter { Star.places[$0].isTip }
        return Path(triangle(ends.map(center), reach: spacing * 0.5))
    }
}

extension Star.Place {
    /// Um dos três cantos de uma ponta de dez casas.
    fileprivate var isTip: Bool {
        let sizes = [abs(x), abs(y), abs(z)].sorted()
        return sizes == [4, 4, 8] || sizes == [1, 4, 5]
    }
}

struct StarArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(StarStyle.board))
            let spacing = size.height / 4.6
            let pieces: [(CGFloat, CGFloat, Int)] = [
                (-3.5, 1, 0), (-2.5, 1, 0), (-3, 0, 0), (-1, 0, 1), (0.5, -1, 0), (1, 0, 1), (2.5, 1, 1), (2.5, -1, 3), (3.5, -1, 3), (3, 0, 3),
                (-0.5, 1, 1), (-1.5, -1, 0),
            ]
            for row in -3...3 {
                for column in -6...6 {
                    let x = CGFloat(column) + (row.isMultiple(of: 2) ? 0 : 0.5)
                    let center = CGPoint(x: size.width / 2 + x * spacing, y: size.height / 2 + CGFloat(row) * spacing * 0.866)
                    let hole = spacing * 0.16
                    context.fill(Path(ellipseIn: CGRect(x: center.x - hole, y: center.y - hole, width: 2 * hole, height: 2 * hole)),
                                 with: .color(StarStyle.hole))
                }
            }
            func center(_ x: CGFloat, _ row: CGFloat) -> CGPoint {
                CGPoint(x: size.width / 2 + x * spacing, y: size.height / 2 + row * spacing * 0.866)
            }
            let ball = spacing * 0.8
            for (x, row, seat) in pieces {
                let middle = center(x, row)
                StarStyle.draw(&context, seat: seat, in: CGRect(x: middle.x - ball / 2, y: middle.y - ball / 2, width: ball, height: ball))
            }
        }
    }
}
