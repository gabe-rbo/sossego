import CoreGraphics

/// A janela sobre uma planta de casas quadradas: qual casa está no canto e o tamanho de uma casa em pontos.
///
/// As casas são numeradas linha a linha, a partir do canto de cima à esquerda.
public struct Camera: Equatable, Sendable {
    public let columns: Int, rows: Int
    public private(set) var x = 0.0, y = 0.0
    public private(set) var cell: CGFloat

    static let largest: CGFloat = 72

    /// Começa com o meio da planta no meio da janela.
    public init(columns: Int, rows: Int, cell: CGFloat, _ size: CGSize) {
        (self.columns, self.rows, self.cell) = (columns, rows, cell)
        look(at: CGPoint(x: columns / 2, y: rows / 2), size)
    }

    /// A partir do canto de cima, com casas de tamanho fixo e sem janela, para um desenho parado.
    public init(columns: Int, rows: Int, exactly cell: CGFloat) { (self.columns, self.rows, self.cell) = (columns, rows, cell) }

    public func rect(_ cell: Int) -> CGRect {
        CGRect(x: (Double(cell % columns) - x) * self.cell, y: (Double(cell / columns) - y) * self.cell, width: self.cell, height: self.cell)
    }

    public func center(_ cell: Int) -> CGPoint {
        let rect = rect(cell)
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    /// A casa sob um ponto, ou `nil` fora da planta.
    public func cell(at point: CGPoint) -> Int? {
        let column = Int((point.x / cell + x).rounded(.down)), row = Int((point.y / cell + y).rounded(.down))
        return 0..<columns ~= column && 0..<rows ~= row ? row * columns + column : nil
    }

    /// Colunas e linhas que aparecem, inteiras ou em parte.
    public func columns(_ size: CGSize) -> Range<Int> { Self.span(x, size.width / cell, columns) }
    public func rows(_ size: CGSize) -> Range<Int> { Self.span(y, size.height / cell, rows) }

    private static func span(_ start: Double, _ length: Double, _ limit: Int) -> Range<Int> {
        let low = max(0, min(limit, Int(start.rounded(.down)))), high = max(low, min(limit, Int((start + length).rounded(.up))))
        return low..<high
    }

    /// O tamanho de casa que mostra a planta inteira.
    public func smallest(_ size: CGSize) -> CGFloat {
        max(8, min(size.width / CGFloat(columns), size.height / CGFloat(rows)))
    }

    /// Põe no meio da janela um lugar da planta, em casas.
    public mutating func look(at place: CGPoint, _ size: CGSize) {
        cell = clamped(cell, size)
        (x, y) = (place.x - size.width / cell / 2, place.y - size.height / cell / 2)
        settle(size)
    }

    public mutating func pan(_ by: CGSize, _ size: CGSize) {
        (x, y) = (x - by.width / cell, y - by.height / cell)
        settle(size)
    }

    /// Muda o tamanho sem tirar do lugar o que está sob `anchor`.
    public mutating func zoom(by factor: CGFloat, around anchor: CGPoint, _ size: CGSize) {
        let place = CGPoint(x: anchor.x / cell + x, y: anchor.y / cell + y)
        cell = clamped(cell * factor, size)
        (x, y) = (place.x - anchor.x / cell, place.y - anchor.y / cell)
        settle(size)
    }

    public mutating func showAll(_ size: CGSize) {
        cell = smallest(size)
        settle(size)
    }

    public func showsAll(_ size: CGSize) -> Bool { cell <= smallest(size) * 1.05 }

    /// Traz uma casa para dentro da janela, com folga.
    public mutating func reveal(_ cell: Int, _ size: CGSize) {
        let column = Double(cell % columns), row = Double(cell / columns), margin = 2.5
        x = min(max(x, column + 1 + margin - size.width / self.cell), column - margin)
        y = min(max(y, row + 1 + margin - size.height / self.cell), row - margin)
        settle(size)
    }

    /// Leva a vista junto quando o ponteiro chega à beirada. Devolve se algo mudou.
    public mutating func push(towards pointer: CGPoint, _ size: CGSize) -> Bool {
        let band: CGFloat = 26, speed: CGFloat = 9, before = self
        func push(_ at: CGFloat, _ limit: CGFloat) -> CGFloat { at < band ? speed : at > limit - band ? -speed : 0 }
        pan(CGSize(width: push(pointer.x, size.width), height: push(pointer.y, size.height)), size)
        return self != before
    }

    /// Não deixa a planta sair de vista: menor que a janela, fica no meio.
    public mutating func settle(_ size: CGSize) {
        cell = clamped(cell, size)
        func held(_ start: Double, _ length: Double, _ limit: Int) -> Double {
            let spare = Double(limit) - length
            return spare <= 0 ? spare / 2 : min(max(0, start), spare)
        }
        x = held(x, size.width / cell, columns)
        y = held(y, size.height / cell, rows)
    }

    private func clamped(_ cell: CGFloat, _ size: CGSize) -> CGFloat { min(max(Self.largest, smallest(size)), max(smallest(size), cell)) }
}
