import GamaoRules
import SuiteUI
import SwiftUI

enum GamaoStyle {
    static let frame = Color(light: 0x7A5A43, dark: 0x4A382B)
    static let surface = Color(light: 0xEFE3C8, dark: 0x39322B)
    static let bar = Color(light: 0x6A4D39, dark: 0x57402F)
    static let pointA = Color(light: 0xB9714C, dark: 0x8A5238)
    static let pointB = Color(light: 0x86A399, dark: 0x4E6A62)
    static let lightPiece = Color(light: 0xFCF8EF, dark: 0xEDE7D9)
    static let lightEdge = Color(light: 0x8F8068, dark: 0xA89A80)
    static let darkPiece = Color(light: 0x34302F, dark: 0x1A1817)
    static let darkEdge = Color(light: 0x7C7371, dark: 0x8E8481)
    /// Marcas de destino e de peça que pode andar, sempre com contorno escuro.
    static let marker = Color(light: 0xFFD84D, dark: 0xF2CB45)
    static let label = Color(light: 0xF8EFDD, dark: 0xE8DCC6)

    static func fill(_ player: GamaoPlayer) -> Color { player == .light ? lightPiece : darkPiece }
    static func edge(_ player: GamaoPlayer) -> Color { player == .light ? lightEdge : darkEdge }
}

/// Uma peça deitada no tabuleiro ou de lado, na bandeja. As escuras têm um anel a mais.
struct GamaoChecker: View {
    let player: GamaoPlayer
    var isFlat = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            // O retângulo arredondado não vira um círculo perfeito.
            let shape = isFlat ? AnyShape(RoundedRectangle(cornerRadius: side * 0.35)) : AnyShape(Circle())
            ZStack {
                shape.fill(GamaoStyle.fill(player))
                shape.stroke(GamaoStyle.edge(player), lineWidth: max(1, isFlat ? 1 : side * 0.07))
                if !isFlat {
                    Circle().stroke(GamaoStyle.edge(player), lineWidth: max(1, side * 0.045)).padding(side * 0.23)
                    if player == .dark {
                        Circle().stroke(GamaoStyle.edge(player), lineWidth: max(1, side * 0.045)).padding(side * 0.35)
                    }
                }
            }
            .shadow(color: .black.opacity(0.35), radius: isFlat ? 0 : 1, y: isFlat ? 0 : 1.5)
        }
    }
}

struct GamaoDie: View {
    let value: Int
    let player: GamaoPlayer
    var isUsed = false

    private static let pips: [[(Int, Int)]] = [
        [(1, 1)], [(0, 0), (2, 2)], [(0, 0), (1, 1), (2, 2)], [(0, 0), (0, 2), (2, 0), (2, 2)],
        [(0, 0), (0, 2), (1, 1), (2, 0), (2, 2)], [(0, 0), (0, 1), (0, 2), (2, 0), (2, 1), (2, 2)],
    ]

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let body = Path(roundedRect: CGRect(x: 1, y: 1, width: side - 2, height: side - 2), cornerRadius: side * 0.2)
            context.fill(body, with: .color(GamaoStyle.fill(player)))
            context.stroke(body, with: .color(GamaoStyle.edge(player)), lineWidth: max(1, side * 0.05))
            let ink = player == .light ? GamaoStyle.darkPiece : GamaoStyle.lightPiece
            for (column, row) in Self.pips[max(1, min(6, value)) - 1] {
                let center = CGPoint(x: side * (0.26 + 0.24 * CGFloat(column)), y: side * (0.26 + 0.24 * CGFloat(row)))
                let radius = side * 0.09
                context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                    width: radius * 2, height: radius * 2)), with: .color(ink))
            }
        }
        .opacity(isUsed ? 0.3 : 1)
        .accessibilityElement()
        .accessibilityLabel("Dado das \(player.name.lowercased()): \(value)\(isUsed ? ", usado" : "")")
    }
}

/// Um pedaço do tabuleiro com peças e dados, para o cartão da biblioteca.
struct GamaoArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let u = proxy.size.height / 4.4
            let columns = Int((proxy.size.width / u).rounded(.up)) + 1
            let left = (proxy.size.width - CGFloat(columns) * u) / 2
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(GamaoStyle.surface))
                    for column in 0..<columns {
                        let x = left + CGFloat(column) * u
                        for isTop in [true, false] {
                            let base = isTop ? 0 : size.height
                            var triangle = Path()
                            triangle.move(to: CGPoint(x: x + u * 0.06, y: base))
                            triangle.addLine(to: CGPoint(x: x + u / 2, y: isTop ? u * 1.9 : size.height - u * 1.9))
                            triangle.addLine(to: CGPoint(x: x + u * 0.94, y: base))
                            triangle.closeSubpath()
                            context.fill(triangle, with: .color((column + (isTop ? 0 : 1)) % 2 == 0
                                ? GamaoStyle.pointA : GamaoStyle.pointB))
                        }
                    }
                }
                let middle = CGFloat(columns / 2)
                ForEach(0..<3, id: \.self) { index in
                    checker(.dark, x: left + (middle - 1.5) * u, y: u * (0.55 + CGFloat(index) * 0.92), u: u)
                }
                ForEach(0..<2, id: \.self) { index in
                    checker(.light, x: left + (middle + 2.5) * u,
                            y: proxy.size.height - u * (0.55 + CGFloat(index) * 0.92), u: u)
                }
                checker(.light, x: left + (middle - 0.5) * u, y: proxy.size.height - u * 0.55, u: u)
                GamaoDie(value: 6, player: .light).frame(width: u, height: u)
                    .rotationEffect(.degrees(-9))
                    .position(x: left + (middle + 0.1) * u, y: proxy.size.height * 0.46)
                GamaoDie(value: 5, player: .light).frame(width: u, height: u)
                    .rotationEffect(.degrees(11))
                    .position(x: left + (middle + 1.35) * u, y: proxy.size.height * 0.49)
            }
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private func checker(_ player: GamaoPlayer, x: CGFloat, y: CGFloat, u: CGFloat) -> some View {
        GamaoChecker(player: player).frame(width: u * 0.9, height: u * 0.9).position(x: x, y: y)
    }
}
