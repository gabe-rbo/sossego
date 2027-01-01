import CanteiroRules
import CoreGraphics

/// Onde fica cada coisa. Serve ao desenho, aos cliques e ao VoiceOver.
struct CanteiroLayout: Equatable {
    static let gap: CGFloat = 14
    static let titleHeight: CGFloat = 20

    var cell: CGFloat
    var garden: CGRect
    /// O resumo dos jardineiros e os botões.
    var panel: CGRect
    var handTitle: CGRect
    /// Uma vaga para cada uma das 21 formas, na ordem de `CanteiroPiece.all`.
    var slots: [CGRect]
    /// O lado de um quadrado das miniaturas.
    var mini: CGFloat

    var hand: CGRect { slots.dropFirst().reduce(slots[0]) { $0.union($1) } }

    /// Lado a lado quando a janela é larga; senão a mão vai embaixo. Vale o que der o jardim maior.
    init(size: CGSize, side: Int) {
        let count = CGFloat(side), gap = Self.gap, title = Self.titleHeight
        func cellFor(_ length: CGFloat) -> CGFloat { max(4, min(110, length / count).rounded(.down)) }

        let slotWidth = max(20, min(100, size.width / 11).rounded(.down))
        let lowMini = max(3, ((slotWidth - 4) / 5).rounded(.down))
        let lowSlot = lowMini * 3 + 8
        let low = cellFor(min(size.width - 128 - gap, size.height - 2 * lowSlot - title - 8))
        let panelWidth = max(240, min(460, size.width - size.height - gap))
        let beside = cellFor(min(size.height, size.width - panelWidth - gap))

        if beside >= low {
            cell = beside
            let length = beside * count
            let left = max(0, (size.width - length - gap - panelWidth) / 2).rounded()
            let top = max(0, (size.height - length) / 2).rounded()
            garden = CGRect(x: left, y: top, width: length, height: length)
            let x = garden.maxX + gap
            // Cabe o resumo inteiro; quem encolhe é a mão.
            let summary = min(256, length - 130)
            panel = CGRect(x: x, y: top, width: panelWidth, height: summary)
            handTitle = CGRect(x: x, y: panel.maxY + 12, width: panelWidth, height: title)
            let room = max(60, length - summary - title - 12)
            // As colunas que deixam as miniaturas maiores.
            var best = (columns: 6, mini: CGFloat(0))
            for columns in 4...9 {
                let rows = CGFloat((21 + columns - 1) / columns)
                let fit = min((panelWidth / CGFloat(columns) - 4) / 5, (room / rows - 6) / 3, 24).rounded(.down)
                if fit > best.mini { best = (columns, fit) }
            }
            mini = max(3, best.mini)
            let rows = CGFloat((21 + best.columns - 1) / best.columns)
            let width = (panelWidth / CGFloat(best.columns)).rounded(.down)
            let height = min(room / rows, mini * 3 + 18).rounded(.down)
            let origin = CGPoint(x: x, y: handTitle.maxY)
            slots = (0..<21).map {
                CGRect(x: origin.x + CGFloat($0 % best.columns) * width,
                       y: origin.y + CGFloat($0 / best.columns) * height, width: width, height: height)
            }
        } else {
            cell = low
            mini = lowMini
            let length = low * count
            let handWidth = slotWidth * 11
            let side = min(210, size.width - length - gap)
            let total = max(length + gap + side, handWidth)
            let height = length + 8 + title + 2 * lowSlot
            let left = max(0, (size.width - total) / 2).rounded()
            let top = max(0, (size.height - height) / 2).rounded()
            garden = CGRect(x: left + ((total - length - gap - side) / 2).rounded(), y: top,
                            width: length, height: length)
            panel = CGRect(x: garden.maxX + gap, y: top, width: side, height: length)
            let handLeft = left + ((total - handWidth) / 2).rounded()
            handTitle = CGRect(x: handLeft, y: garden.maxY + 8, width: handWidth, height: title)
            let origin = CGPoint(x: handLeft, y: handTitle.maxY)
            // Onze em cima e dez embaixo, centradas.
            slots = (0..<21).map {
                CGRect(x: origin.x + CGFloat($0 % 11) * slotWidth + ($0 < 11 ? 0 : slotWidth / 2),
                       y: origin.y + CGFloat($0 / 11) * lowSlot, width: slotWidth, height: lowSlot)
            }
        }
    }
}
