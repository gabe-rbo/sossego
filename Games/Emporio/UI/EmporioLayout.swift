import SwiftUI

/// Um desenho de altura fixa e largura conforme a janela, esticado até caber.
struct EmporioLayout: Equatable {
    static let height: CGFloat = 466
    let players: Int
    let width: CGFloat
    let scale: CGFloat
    private let offset: CGPoint

    init(size: CGSize, players: Int) {
        self.players = players
        let h = Self.height
        width = min(760, max(500, h * size.width / max(1, size.height)))
        scale = min(2.2, max(0.3, min(size.width / width, size.height / h)))
        offset = CGPoint(x: (size.width - width * scale) / 2, y: (size.height - h * scale) / 2)
    }

    func screen(_ r: CGRect) -> CGRect {
        CGRect(x: offset.x + r.minX * scale, y: offset.y + r.minY * scale,
               width: r.width * scale, height: r.height * scale)
    }
    func designPoint(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - offset.x) / scale, y: (p.y - offset.y) / scale) }
    func apply(to context: inout GraphicsContext) {
        context.translateBy(x: offset.x, y: offset.y)
        context.scaleBy(x: scale, y: scale)
    }

    // MARK: Divisão

    var cardWidth: CGFloat { 72 + (width - 500) * 0.12 }
    /// Largura da mesa: montes, cartas, pilhas e faixa de ação.
    var left: CGFloat { 44 + 4 * cardWidth + 12 }

    var all: CGRect { CGRect(x: 0, y: 0, width: width, height: Self.height) }

    func guest(_ index: Int, of count: Int) -> CGRect {
        let w = min(96, (left - CGFloat(count - 1) * 4) / CGFloat(count))
        return CGRect(x: CGFloat(index) * (w + 4), y: 0, width: w, height: 42)
    }

    /// A vitrine fica em cima e a banca embaixo.
    private func rowY(_ tier: Int) -> CGFloat { 46 + CGFloat(2 - tier) * 82 }
    func deck(_ tier: Int) -> CGRect { CGRect(x: 0, y: rowY(tier), width: 40, height: 78) }
    func card(_ slot: Int) -> CGRect {
        CGRect(x: 44 + CGFloat(slot % 4) * (cardWidth + 4), y: rowY(slot / 4), width: cardWidth, height: 78)
    }

    func pile(_ good: Int) -> CGRect {
        let w = (left + 4) / 6
        return CGRect(x: CGFloat(good) * w, y: 292, width: w - 4, height: 46)
    }

    var strip: CGRect { CGRect(x: 0, y: 342, width: left, height: 34) }
    var mine: CGRect { CGRect(x: 0, y: 380, width: width, height: 86) }

    func mineGood(_ good: Int) -> CGRect {
        let w = min(50, (width - 78 - 219 - 4) / 6)
        return CGRect(x: 76 + CGFloat(good) * w, y: mine.minY + 6, width: w - 2, height: 74)
    }

    func order(_ index: Int) -> CGRect {
        CGRect(x: width - 4 - CGFloat(3 - index) * 73 + 4, y: mine.minY + 4, width: 69, height: 78)
    }

    func opponent(_ seat: Int) -> CGRect {
        let count = CGFloat(players - 1)
        let h = min(160, (376 - (count - 1) * 4) / count)
        return CGRect(x: left + 8, y: CGFloat(seat - 1) * (h + 4), width: width - left - 8, height: h)
    }
}
