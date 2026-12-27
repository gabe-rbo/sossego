import CoreGraphics
import GamaoRules

/// Um lugar do tabuleiro. As casas são contadas do ponto de vista das claras.
enum GamaoPlace: Hashable {
    case point(Int)
    case bar(GamaoPlayer)
    case off(GamaoPlayer)

    /// O lugar de uma casa contada por `player`: 25 é a barra e 0 são as retiradas.
    init(own: Int, of player: GamaoPlayer) {
        switch own {
        case 0: self = .off(player)
        case GamaoStep.bar: self = .bar(player)
        default: self = .point(player == .light ? own : 25 - own)
        }
    }

    /// A casa contada por `player`, ou `nil` se o lugar é do outro lado.
    func own(of player: GamaoPlayer) -> Int? {
        switch self {
        case .point(let point): player == .light ? point : 25 - point
        case .bar(let owner): owner == player ? GamaoStep.bar : nil
        case .off(let owner): owner == player ? 0 : nil
        }
    }
}

/// Todas as medidas em múltiplos de `unit`, a largura de uma casa.
struct GamaoGeometry {
    static let columns: CGFloat = 14.6
    static let rows: CGFloat = 12.6

    let unit: CGFloat

    var size: CGSize { CGSize(width: Self.columns * unit, height: Self.rows * unit) }
    var checker: CGFloat { unit * 0.92 }
    /// Meio da faixa entre as duas fileiras.
    var middle: CGFloat { 6.3 * unit }

    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x * unit, y: y * unit, width: width * unit, height: height * unit)
    }

    var barRect: CGRect { rect(6.2, 0.55, 1, 11.5) }
    var trayRect: CGRect { rect(13.4, 0.55, 1, 11.5) }

    /// Posição na fileira, de 0 (esquerda) a 11.
    static func column(of point: Int) -> Int { point > 12 ? point - 13 : 12 - point }
    static func isTop(_ point: Int) -> Bool { point > 12 }

    func pointRect(_ point: Int) -> CGRect {
        let column = Self.column(of: point)
        return rect(0.2 + CGFloat(column) + (column >= 6 ? 1 : 0), Self.isTop(point) ? 0.55 : 7.05, 1, 5)
    }

    func trayHalf(_ player: GamaoPlayer) -> CGRect { rect(13.4, player == .dark ? 0.55 : 7.05, 1, 5) }

    /// Centro da peça de número `index` de uma pilha, a partir de zero.
    func center(_ place: GamaoPlace, _ index: Int) -> CGPoint {
        switch place {
        case .point(let point):
            let frame = pointRect(point)
            let step = CGFloat(min(index, 4)) * unit
            return CGPoint(x: frame.midX, y: Self.isTop(point) ? frame.minY + unit / 2 + step : frame.maxY - unit / 2 - step)
        case .bar(let player):
            let step = 1.25 + CGFloat(min(index, 3)) * 0.95
            return CGPoint(x: barRect.midX, y: middle + (player == .light ? step : -step) * unit)
        case .off(let player):
            let step = (0.17 + CGFloat(index) * 0.325) * unit
            let half = trayHalf(player)
            return CGPoint(x: half.midX, y: player == .dark ? half.minY + step : half.maxY - step)
        }
    }

    /// O que está sob o ponteiro. A barra vale para quem tem a vez.
    func place(at location: CGPoint, turn: GamaoPlayer) -> GamaoPlace? {
        if barRect.contains(location) { return .bar(turn) }
        for player in GamaoPlayer.allCases where trayHalf(player).insetBy(dx: -unit * 0.2, dy: 0).contains(location) {
            return .off(player)
        }
        for point in 1...24 where pointRect(point).contains(location) { return .point(point) }
        return nil
    }
}
