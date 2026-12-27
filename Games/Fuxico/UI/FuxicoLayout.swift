import FuxicoRules
import SwiftUI

/// Onde fica cada coisa, em um desenho de tamanho fixo que é esticado até caber na janela.
struct FuxicoLayout: Equatable {
    let players: Int
    /// Na janela larga, os adversários vão para a direita.
    let wide: Bool
    let scale: CGFloat
    private let offset: CGPoint

    init(size: CGSize, players: Int) {
        self.players = players
        func fit(_ design: CGSize) -> CGFloat { min(2, max(0.3, min(size.width / design.width, size.height / design.height))) }
        let tall = CGSize(width: 500, height: 464), broad = CGSize(width: 812, height: 430)
        let a = fit(tall), b = fit(broad)
        wide = b * b * broad.width * broad.height > a * a * tall.width * tall.height
        scale = wide ? b : a
        let design = wide ? broad : tall
        offset = CGPoint(x: (size.width - design.width * scale) / 2, y: (size.height - design.height * scale) / 2)
    }

    var design: CGSize { wide ? CGSize(width: 812, height: 430) : CGSize(width: 500, height: 464) }
    var basketCount: Int { 2 * players + 1 }

    /// Do desenho para a tela.
    func screen(_ p: CGPoint) -> CGPoint { CGPoint(x: offset.x + p.x * scale, y: offset.y + p.y * scale) }
    func screen(_ r: CGRect) -> CGRect {
        CGRect(origin: screen(r.origin), size: CGSize(width: r.width * scale, height: r.height * scale))
    }
    func designPoint(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - offset.x) / scale, y: (p.y - offset.y) / scale) }
    func apply(to context: inout GraphicsContext) {
        context.translateBy(x: offset.x, y: offset.y)
        context.scaleBy(x: scale, y: scale)
    }

    // MARK: Divisão

    private var leftWidth: CGFloat { wide ? 586 : 500 }
    /// Diâmetro de um fuxico na mesa.
    var piece: CGFloat {
        switch players {
        case 2: wide ? 34 : 28
        case 3: wide ? 31 : 27
        default: wide ? 27 : 23
        }
    }
    /// Lado de uma casa da sua colcha.
    var cell: CGFloat { wide ? 40 : 30 }
    /// Lado de uma casa na colcha dos outros.
    var small: CGFloat { wide ? [19, 18, 16][players - 2] : [17, 16, 14][players - 2] }
    private var cardHeight: CGFloat { 6 * small + 40 }
    private var basketSide: CGFloat { 2 * piece + 8 }
    private var marketHeight: CGFloat { basketSide + 6 + centerHeight }
    private var centerHeight: CGFloat { piece + 12 }
    private var mineHeight: CGFloat { 5 * cell + 8 + cell * 0.9 + 12 }
    private var marketTop: CGFloat {
        wide ? (design.height - marketHeight - mineHeight) / 3
            : cardHeight + (design.height - cardHeight - marketHeight - mineHeight) / 2
    }
    private var mineTop: CGFloat { design.height - mineHeight - (wide ? marketTop : 0) }

    // MARK: Mesa

    /// Onde ficam os cestos e o centro; no fim, o placar.
    var market: CGRect { CGRect(x: 0, y: marketTop, width: leftWidth, height: marketHeight) }

    func basket(_ index: Int) -> CGRect {
        let gap = min(14, (leftWidth - CGFloat(basketCount) * basketSide) / CGFloat(basketCount - 1))
        let total = CGFloat(basketCount) * basketSide + CGFloat(basketCount - 1) * gap
        return CGRect(x: (leftWidth - total) / 2 + CGFloat(index) * (basketSide + gap), y: marketTop,
                      width: basketSide, height: basketSide)
    }

    var center: CGRect {
        let width = 48 + 5 * centerStep + piece
        return CGRect(x: (leftWidth - width) / 2, y: marketTop + basketSide + 6, width: width, height: centerHeight)
    }
    private var centerStep: CGFloat { piece + 30 }
    /// O lugar de uma cor no centro; o dedal usa o sexto.
    func centerSlot(_ color: Int) -> CGRect {
        CGRect(x: center.minX + 48 + CGFloat(color) * centerStep, y: center.minY,
               width: color == 5 ? piece : centerStep, height: centerHeight)
    }

    /// Os fuxicos de um cesto, juntos por cor.
    func spots(basket index: Int, table: FuxicoTable) -> [(color: Int, center: CGPoint)] {
        let box = basket(index), half = piece / 2
        var colors: [Int] = []
        for color in 0..<5 { colors += Array(repeating: color, count: table.count(index, color)) }
        return colors.enumerated().map { i, color in
            (color, CGPoint(x: box.midX + (i % 2 == 0 ? -half : half), y: box.midY + (i < 2 ? -half : half)))
        }
    }

    func centerPiece(_ color: Int) -> CGPoint {
        CGPoint(x: centerSlot(color).minX + piece / 2, y: center.midY)
    }

    // MARK: A sua colcha

    private var boardWidth: CGFloat { 10 * cell + 14 }
    private var boardLeft: CGFloat { leftWidth - boardWidth }
    /// Pontos e avisos, à esquerda.
    var panel: CGRect { CGRect(x: 0, y: mineTop, width: boardLeft - 10, height: 5 * cell + 3) }

    /// A casa `index` da linha, contada da direita para a esquerda.
    func lineSlot(_ row: Int, _ index: Int) -> CGRect {
        CGRect(x: boardLeft + CGFloat(4 - index) * cell, y: mineTop + CGFloat(row) * cell, width: cell, height: cell)
    }
    /// A linha inteira, com o vazio à esquerda, para acertar fácil.
    func line(_ row: Int) -> CGRect {
        CGRect(x: boardLeft, y: mineTop + CGFloat(row) * cell, width: 5 * cell, height: cell)
    }
    func quilt(_ row: Int, _ column: Int) -> CGRect {
        CGRect(x: boardLeft + 5 * cell + 14 + CGFloat(column) * cell, y: mineTop + CGFloat(row) * cell,
               width: cell, height: cell)
    }
    var floorTop: CGFloat { mineTop + 5 * cell + 8 }
    func floorSlot(_ index: Int) -> CGRect {
        CGRect(x: boardLeft + CGFloat(index) * cell, y: floorTop, width: cell * 0.9, height: cell * 0.9)
    }
    var floor: CGRect { CGRect(x: boardLeft, y: floorTop - 2, width: 7 * cell, height: cell * 0.9 + 14) }
    var quiltArea: CGRect { quilt(0, 0).union(quilt(4, 4)) }

    // MARK: Adversários

    func card(_ seat: Int) -> CGRect {
        let width = 10 * small + 18, others = players - 1, index = CGFloat(seat - 1)
        if wide {
            let gap: CGFloat = 5
            let total = CGFloat(others) * cardHeight + CGFloat(others - 1) * gap
            return CGRect(x: design.width - width - 4, y: (design.height - total) / 2 + index * (cardHeight + gap),
                          width: width, height: cardHeight)
        }
        let gap = others == 1 ? 0 : min(20, (design.width - CGFloat(others) * width) / CGFloat(others - 1))
        let total = CGFloat(others) * width + CGFloat(others - 1) * gap
        return CGRect(x: (design.width - total) / 2 + index * (width + gap), y: 0, width: width, height: cardHeight)
    }
    private func cardOrigin(_ seat: Int) -> CGPoint { CGPoint(x: card(seat).minX + 6, y: card(seat).minY + 33) }
    func smallLineSlot(_ seat: Int, _ row: Int, _ index: Int) -> CGRect {
        let o = cardOrigin(seat)
        return CGRect(x: o.x + CGFloat(4 - index) * small, y: o.y + CGFloat(row) * small, width: small, height: small)
    }
    func smallQuilt(_ seat: Int, _ row: Int, _ column: Int) -> CGRect {
        let o = cardOrigin(seat)
        return CGRect(x: o.x + 5 * small + 6 + CGFloat(column) * small, y: o.y + CGFloat(row) * small,
                      width: small, height: small)
    }
    func smallFloorSlot(_ seat: Int, _ index: Int) -> CGRect {
        let o = cardOrigin(seat)
        return CGRect(x: o.x + CGFloat(index) * (small + 1), y: o.y + 5 * small + 2, width: small, height: small)
    }
}
