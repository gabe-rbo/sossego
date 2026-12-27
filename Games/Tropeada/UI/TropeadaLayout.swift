import SwiftUI

/// Onde fica cada parte: empilhado na janela estreita, com uma coluna ao lado na larga.
struct TropeadaLayout: Equatable {
    let size: CGSize
    let isWide: Bool
    /// Quanto os painéis em volta do mapa crescem.
    let scale: CGFloat
    let players: CGRect
    let map: CGRect
    let market: CGRect
    let hand: CGRect
    /// Mensagem, escolhas e encomendas.
    let panel: CGRect

    init(size: CGSize, players count: Int) {
        self.size = size
        let w = size.width, h = size.height
        let k = min(1.45, max(1, min(w / 540, h / 500)))
        scale = k
        let side = 240 * k
        let stacked = min(w / 500, (h - 153 * k) / 320), beside = min((w - side - 10) / 500, h / 320)
        isWide = beside > stacked
        if isWide {
            let x = w - side
            map = CGRect(x: 0, y: 0, width: x - 10, height: h)
            let top = CGFloat(count) * 38 * k
            players = CGRect(x: x, y: 0, width: side, height: top - 3 * k)
            market = CGRect(x: x, y: top + 4 * k, width: side, height: 52 * k)
            hand = CGRect(x: x, y: market.maxY + 6 * k, width: side, height: 52 * k)
            panel = CGRect(x: x, y: hand.maxY + 6 * k, width: side, height: max(60 * k, h - hand.maxY - 6 * k))
        } else {
            players = CGRect(x: 0, y: 0, width: w, height: 33 * k)
            let cards = h - 52 * k
            market = CGRect(x: 0, y: cards, width: 236 * k, height: 52 * k)
            hand = CGRect(x: market.maxX + 6 * k, y: cards, width: w - market.width - 6 * k, height: 52 * k)
            panel = CGRect(x: 0, y: cards - 64 * k, width: w, height: 61 * k)
            map = CGRect(x: 0, y: players.maxY + 3 * k, width: w, height: panel.minY - players.maxY - 6 * k)
        }
    }
}

/// Põe um painel desenhado em tamanho natural no seu lugar, ampliado.
struct TropeadaPlaced: ViewModifier {
    let rect: CGRect
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(width: rect.width / scale, height: rect.height / scale)
            .scaleEffect(scale)
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }
}
