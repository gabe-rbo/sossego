import CoreGraphics
import DominoRules

/// Divisão da tela: o jogador de cima, os lados, a mesa, a barra de avisos e a mão. As alturas não mudam
/// com a fase da rodada, para a mesa não se rearrumar.
struct DominoScreenLayout {
    /// Lado curto das peças da mão, quando cabem folgadas.
    let hand: CGFloat
    /// Lado curto das peças dos outros.
    let small: CGFloat
    let top: CGRect
    let left: CGRect
    let right: CGRect
    let table: CGRect
    let bar: CGRect
    let handArea: CGRect

    static let badgeHeight: CGFloat = 22
    /// Quanto a peça escolhida sobe.
    static let lift: CGFloat = 8
    private static let barHeight: CGFloat = 36
    private static let spacing: CGFloat = 6

    init(size: CGSize, table seats: DominoOptions.Table) {
        hand = max(24, min(90, size.height / 13, size.width / 15))
        small = max(14, min(46, hand * 0.55))
        let gap = Self.spacing
        let side = max(74, 2 * small + 18)
        let topHeight = Self.badgeHeight + 4 + 2 * small
        let handHeight = 2 * hand + Self.lift
        top = CGRect(x: 0, y: 0, width: size.width, height: topHeight)
        handArea = CGRect(x: 0, y: size.height - handHeight, width: size.width, height: handHeight)
        bar = CGRect(x: 0, y: handArea.minY - gap - Self.barHeight, width: size.width, height: Self.barHeight)
        let middle = CGRect(x: 0, y: topHeight + gap, width: size.width, height: max(40, bar.minY - topHeight - 2 * gap))
        left = CGRect(x: 0, y: middle.minY, width: side, height: middle.height)
        right = CGRect(x: size.width - side, y: middle.minY, width: side, height: middle.height)
        // No um contra um não há ninguém à esquerda; a direita é do monte.
        let start = seats == .duel ? 0 : side + gap
        table = CGRect(x: start, y: middle.minY, width: max(80, right.minX - gap - start), height: middle.height)
    }

    /// O ponto de onde sai a peça de cada lugar.
    func source(of seat: Int, seats: DominoOptions.Table) -> CGPoint {
        let frame = switch (seats, seat) {
        case (_, 0): handArea
        case (.duel, _), (_, 2): top
        case (_, 1): right
        default: left
        }
        return CGPoint(x: frame.midX, y: frame.midY)
    }
}
