import MahjongRules
import SuiteUI
import SwiftUI

/// Onde cada peça fica na tela. As camadas sobem para cima e para a esquerda, mostrando a lateral.
struct MahjongMetrics {
    /// Largura e altura da face de uma peça.
    let tile: CGSize
    /// Quanto cada camada se desloca: a espessura da peça.
    let depth: CGFloat
    let spots: [MahjongSpot]
    /// A ordem de desenho: camada por camada, de modo que a lateral de uma peça não cubra a face da vizinha.
    let order: [Int]
    private let origin: CGPoint
    private let top: Int

    init(spots: [MahjongSpot], fitting size: CGSize) {
        self.spots = spots
        order = spots.indices.sorted {
            let (a, b) = (spots[$0], spots[$1])
            return (a.z, a.x + a.y, a.x) < (b.z, b.x + b.y, b.x)
        }
        let minX = spots.map(\.x).min() ?? 0
        let minY = spots.map(\.y).min() ?? 0
        let columns = CGFloat((spots.map(\.x).max() ?? 0) + 2 - minX) / 2
        let rows = CGFloat((spots.map(\.y).max() ?? 0) + 2 - minY) / 2
        top = spots.map(\.z).max() ?? 0
        let layers = CGFloat(top + 1)
        let (ratio, thickness): (CGFloat, CGFloat) = (1.3, 0.08)
        // A folga de 8 pontos é do contorno da peça escolhida.
        let width = max(8, min(
            (size.width - 8) / (columns + layers * thickness),
            (size.height - 8) / (rows * ratio + layers * thickness), 150))
        tile = CGSize(width: width, height: width * ratio)
        depth = width * thickness
        let board = CGSize(width: columns * width + layers * depth, height: rows * tile.height + layers * depth)
        origin = CGPoint(
            x: (size.width - board.width) / 2 - CGFloat(minX) / 2 * width,
            y: (size.height - board.height) / 2 - CGFloat(minY) / 2 * tile.height)
    }

    func face(_ index: Int) -> CGRect {
        let spot = spots[index]
        let lift = CGFloat(top - spot.z) * depth
        return CGRect(x: origin.x + CGFloat(spot.x) / 2 * tile.width + lift,
                      y: origin.y + CGFloat(spot.y) / 2 * tile.height + lift,
                      width: tile.width, height: tile.height)
    }

    /// A peça desenhada por cima no ponto, entre as que continuam na mesa.
    func tile(at point: CGPoint, present: (Int) -> Bool) -> Int? {
        order.reversed().first { present($0) && (face($0).contains(point) || face($0).offsetBy(dx: depth, dy: depth).contains(point)) }
    }
}

/// Como uma peça aparece.
enum MahjongLook {
    case free, blocked, selected, hinted
}

enum MahjongPaint {
    static let free = Color(light: 0xFFFDF5, dark: 0xF2EDDE)
    static let blocked = Color(light: 0xCBC4AE, dark: 0xB2AB97)
    static let selected = Color(light: 0xBFDDF8, dark: 0xB4D4F2)
    static let hinted = Color(light: 0xFFE07A, dark: 0xF5D66E)
    static let side = Color(light: 0xA98F5C, dark: 0x8A7446)
    static let edge = Color(light: 0x5C5138, dark: 0x1F1B12)
    static let mark = Color(light: 0x1D5C93, dark: 0x0F4C81)

    /// A lateral, a face e a figura de uma peça.
    static func draw(face figure: Int, in rect: CGRect, depth: CGFloat, look: MahjongLook, context: inout GraphicsContext) {
        let corner = rect.width * 0.12
        let shape = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner)
        let below = Path(roundedRect: rect.offsetBy(dx: depth, dy: depth).insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner)
        context.fill(below, with: .color(side))
        context.stroke(below, with: .color(edge), lineWidth: 1)

        let paper = switch look {
        case .free: free
        case .blocked: blocked
        case .selected: selected
        case .hinted: hinted
        }
        context.fill(shape, with: .color(paper))
        context.stroke(shape, with: .color(edge), lineWidth: 1)

        // A margem cobre o avanço de duas camadas (duas vezes a espessura), para peça alta não cortar a figura vizinha.
        let size = rect.width * 0.68
        MahjongFace(index: figure, rect: CGRect(x: rect.midX - size / 2, y: rect.midY - size / 2, width: size, height: size),
                    paper: paper)
            .draw(in: &context)
    }

    /// A sombra de uma camada inteira. É um desenho só, para não escurecer duas vezes onde duas peças se encontram.
    static func shadow(under tiles: [Int], _ metrics: MahjongMetrics, context: inout GraphicsContext) {
        var path = Path()
        for index in tiles {
            path.addRect(metrics.face(index).offsetBy(dx: metrics.depth * 2.6, dy: metrics.depth * 2.6))
        }
        context.fill(path, with: .color(.black.opacity(0.2)))
    }

    /// O contorno grosso da peça escolhida, da dica e do cursor do teclado.
    static func outline(_ rect: CGRect, dashed: Bool = false, color: Color = mark, context: inout GraphicsContext) {
        let shape = Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: rect.width * 0.12)
        let width = max(2.5, rect.width * 0.075)
        context.stroke(shape, with: .color(color),
                       style: StrokeStyle(lineWidth: width, dash: dashed ? [width * 2, width] : []))
    }
}
