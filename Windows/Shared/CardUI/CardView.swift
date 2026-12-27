import CardCore
import SuiteUI
import PortUI

extension Suit {
    public var symbolName: String {
        switch self {
        case .clubs: "suit.club.fill"
        case .diamonds: "suit.diamond.fill"
        case .hearts: "suit.heart.fill"
        case .spades: "suit.spade.fill"
        }
    }

    public var color: Color {
        isRed ? Color(light: 0xC23B3B, dark: 0xD9544F) : Color(light: 0x23282E, dark: 0x23282E)
    }
}

/// Proporções comuns a toda carta: 5 por 7.
public struct CardMetrics: Equatable, Sendable {
    public let width: CGFloat

    public init(width: CGFloat) { self.width = max(20, width.rounded(.down)) }

    public var height: CGFloat { (width * 1.4).rounded(.down) }
    public var size: CGSize { CGSize(width: width, height: height) }
    public var cornerRadius: CGFloat { width * 0.09 }
    /// Quanto de uma carta aberta precisa aparecer para se ler o índice.
    public var openStep: CGFloat { (width * 0.32).rounded(.down) }
    public var closedStep: CGFloat { (width * 0.14).rounded(.down) }

    /// Os passos de uma coluna que precisa caber em `room`, a distância da primeira à última carta. As fechadas cedem
    /// antes, porque nada nelas se lê.
    public func steps(faceDown: Int, faceUp: Int, room: CGFloat) -> (closed: CGFloat, open: CGFloat) {
        let (down, up) = (CGFloat(faceDown), CGFloat(max(0, faceUp - 1)))
        let excess = down * closedStep + up * openStep - max(0, room)
        guard excess > 0 else { return (closedStep, openStep) }
        let closed = down > 0 ? max(closedStep * 0.4, closedStep - excess / down) : closedStep
        let open = up > 0 ? min(openStep, max(openStep * 0.2, (room - down * closed) / up)) : openStep
        return (closed, open)
    }
}

/// Uma carta, desenhada em código. Vira com uma animação quando `isFaceUp` muda.
public struct CardView: View, Equatable {
    private let card: Card
    private let isFaceUp: Bool
    private let metrics: CardMetrics
    private let visibleHeight: CGFloat?

    /// - Parameter visibleHeight: quanto do alto da carta aparece, se outra a cobre por baixo. O índice encolhe para caber.
    public init(_ card: Card, isFaceUp: Bool, metrics: CardMetrics, visibleHeight: CGFloat? = nil) {
        self.card = card
        self.isFaceUp = isFaceUp
        self.metrics = metrics
        self.visibleHeight = visibleHeight
    }

    public nonisolated static func == (a: CardView, b: CardView) -> Bool {
        a.card == b.card && a.isFaceUp == b.isFaceUp && a.metrics == b.metrics && a.visibleHeight == b.visibleHeight
    }

    public var body: some View {
        Canvas { context, _ in CardPainter(metrics: metrics).draw(card, isFaceUp: isFaceUp, visibleHeight: visibleHeight, in: &context) }
            .frame(width: metrics.width, height: metrics.height)
    }
}

/// Desenha uma carta com o canto de cima na origem.
struct CardPainter {
    let metrics: CardMetrics

    private var shape: Path { Path(roundedRect: CGRect(origin: .zero, size: metrics.size), cornerRadius: metrics.cornerRadius) }

    @MainActor func draw(_ card: Card, isFaceUp: Bool, visibleHeight: CGFloat? = nil, in context: inout GraphicsContext) {
        if isFaceUp { drawFace(card, visibleHeight, context) } else { drawBack(context) }
        let edge = Path(
            roundedRect: CGRect(origin: .zero, size: metrics.size).insetBy(dx: 0.375, dy: 0.375), cornerRadius: metrics.cornerRadius)
        context.stroke(edge, with: .color(.black.opacity(0.16)), lineWidth: 0.75)
    }

    @MainActor private func drawFace(_ card: Card, _ visibleHeight: CGFloat?, _ context: GraphicsContext) {
        let (width, height) = (metrics.width, metrics.height)
        let ink = card.suit?.color ?? Color(light: 0x7A4FB0, dark: 0x7A4FB0)
        context.fill(shape, with: .color(Color(light: 0xFEFDFA, dark: 0xE9E7E1)))

        /// Escreve ou põe um ícone; `anchor` diz que ponto dele fica em `point`.
        func put(_ text: Text, _ size: CGFloat, _ weight: Font.Weight = .regular, _ design: Font.ExtraDesign? = nil, at point: CGPoint, _ anchor: UnitPoint) -> CGSize {
            let font = design.map { Font.system(size: size, weight: weight, design: $0) } ?? Font.system(size: size, weight: weight)
            let resolved = context.resolve(text.font(font).foregroundStyle(ink))
            context.draw(resolved, at: point, anchor: anchor)
            return resolved.measure(in: metrics.size)
        }

        // O canto que se lê quando a carta está em leque.
        // Em uma carta quase toda coberta, ele encolhe para caber no que aparece. Um algarismo tem 0,72 do tamanho da letra.
        let squeezed = visibleHeight.flatMap { $0 < width * 0.31 ? max(6, $0 - 1.5) : nil }
        let index = min(width * 0.25, squeezed.map { ($0 - 1) / 0.72 } ?? .infinity)
        let top = squeezed.map { 1 + $0 / 2 } ?? width * 0.19
        // O emblema grande do canto de baixo.
        let corner = CGPoint(x: width - width * 0.08, y: height - width * 0.08)
        guard let rank = card.rank, let suit = card.suit else {
            _ = put(Text(Image(systemName: "star.fill")), index * 0.8, at: CGPoint(x: width * 0.07, y: top), .leading)
            _ = put(Text(Image(systemName: "theatermasks.fill")), width * 0.46, at: corner, .bottomTrailing)
            return
        }
        let name = put(Text(rank.symbol), index, .semibold, .rounded, at: CGPoint(x: width * 0.07, y: top), .leading)
        let symbol = Text(Image(systemName: suit.symbolName))
        _ = put(symbol, index * 0.64, at: CGPoint(x: width * 0.11 + name.width, y: top), .leading)
        if rank >= .jack {
            _ = put(Text(rank.symbol), width * 0.62, .medium, .serif, at: CGPoint(x: corner.x, y: corner.y - width * 0.33), .trailing)
        } else {
            _ = put(symbol, width * (rank == .ace ? 0.6 : 0.44), at: corner, .bottomTrailing)
        }
    }

    @MainActor private func drawBack(_ context: GraphicsContext) {
        let size = metrics.size
        context.fill(shape, with: .color(Color(light: 0xFEFDFA, dark: 0xD9D8D3)))
        let inset = size.width * 0.07
        let panel = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
        context.fill(Path(roundedRect: panel, cornerRadius: size.width * 0.05), with: .color(Color(light: 0x44698A, dark: 0x35536E)))
        // As linhas param na borda do painel por conta própria: recortar cada carta custaria mais que desenhá-la.
        var lattice = Path()
        let step = size.width / 6
        for x in stride(from: -size.height, to: size.width + size.height, by: step) {
            for direction in [CGFloat(1), -1] {
                // Em x + direction * y, os valores de y dentro do painel.
                let ends = [(panel.minX - x) * direction, (panel.maxX - x) * direction].sorted()
                let (from, to) = (max(panel.minY, ends[0]), min(panel.maxY, ends[1]))
                guard to - from > 1 else { continue }
                lattice.move(to: CGPoint(x: x + direction * from, y: from))
                lattice.addLine(to: CGPoint(x: x + direction * to, y: to))
            }
        }
        context.stroke(lattice, with: .color(.white.opacity(0.22)), lineWidth: 1)
    }
}
