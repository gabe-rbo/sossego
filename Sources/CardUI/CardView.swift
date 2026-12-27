import CardCore
import SuiteUI
import SwiftUI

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
        Color.clear
            .frame(width: metrics.width, height: metrics.height)
            .modifier(Flip(angle: isFaceUp ? 0 : 180, card: card, metrics: metrics, visibleHeight: visibleHeight))
            .accessibilityElement()
            .accessibilityLabel(isFaceUp ? card.name : "carta fechada")
    }
}

private struct Flip: ViewModifier, Animatable {
    var angle: Double
    let card: Card
    let metrics: CardMetrics
    let visibleHeight: CGFloat?

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if angle < 90 {
                    CardFace(card: card, metrics: metrics, visibleHeight: visibleHeight)
                } else {
                    CardBack(metrics: metrics).scaleEffect(x: -1)
                }
            }
            .rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.4)
    }
}

private struct CardFace: View {
    let card: Card
    let metrics: CardMetrics
    let visibleHeight: CGFloat?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous) }
    private var paper: Color { Color(light: 0xFEFDFA, dark: 0xE9E7E1) }

    var body: some View {
        shape.fill(paper)
            .overlay { shape.strokeBorder(.black.opacity(0.16), lineWidth: 0.75) }
            .overlay(alignment: .topLeading) {
                index
                    .padding(.leading, metrics.width * 0.07)
                    .padding(.top, squeezed == nil ? metrics.width * 0.07 : 1)
            }
            .overlay(alignment: .bottomTrailing) { emblem.padding(metrics.width * 0.08) }
            .foregroundStyle(card.suit?.color ?? Color(light: 0x7A4FB0, dark: 0x7A4FB0))
    }

    /// A altura do índice em uma carta quase toda coberta; `nil` se há espaço de sobra.
    private var squeezed: CGFloat? {
        visibleHeight.flatMap { $0 < metrics.width * 0.31 ? max(6, $0 - 1.5) : nil }
    }

    private var index: some View {
        // Um algarismo tem 0,72 do tamanho da letra.
        let size = min(metrics.width * 0.25, squeezed.map { ($0 - 1) / 0.72 } ?? .infinity)
        return HStack(spacing: metrics.width * 0.04) {
            if let rank = card.rank, let suit = card.suit {
                Text(rank.symbol)
                    .font(.system(size: size, weight: .semibold, design: .rounded))
                Image(systemName: suit.symbolName)
                    .font(.system(size: size * 0.64))
            } else {
                Image(systemName: "star.fill")
                    .font(.system(size: size * 0.8))
            }
        }
        .frame(height: squeezed ?? metrics.width * 0.24)
    }

    @ViewBuilder private var emblem: some View {
        if let rank = card.rank, let suit = card.suit {
            if rank >= .jack {
                Text(rank.symbol)
                    .font(.system(size: metrics.width * 0.62, weight: .medium, design: .serif))
                    // A letra é centrada pela linha; a folga embaixo guarda a cauda do Q e do J.
                    .frame(height: metrics.width * 0.66)
            } else {
                Image(systemName: suit.symbolName)
                    .font(.system(size: metrics.width * (rank == .ace ? 0.6 : 0.44)))
            }
        } else {
            Image(systemName: "theatermasks.fill")
                .font(.system(size: metrics.width * 0.46))
        }
    }
}

private struct CardBack: View {
    let metrics: CardMetrics

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
        let base = Color(light: 0x44698A, dark: 0x35536E)
        shape.fill(Color(light: 0xFEFDFA, dark: 0xD9D8D3))
            .overlay {
                Canvas { context, size in
                    let inset = size.width * 0.07
                    let panel = Path(
                        roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset),
                        cornerRadius: size.width * 0.05)
                    context.fill(panel, with: .color(base))
                    context.clip(to: panel)
                    var lattice = Path()
                    let step = size.width / 6
                    for i in stride(from: -size.height, to: size.width + size.height, by: step) {
                        lattice.move(to: CGPoint(x: i, y: 0))
                        lattice.addLine(to: CGPoint(x: i + size.height, y: size.height))
                        lattice.move(to: CGPoint(x: i, y: 0))
                        lattice.addLine(to: CGPoint(x: i - size.height, y: size.height))
                    }
                    context.stroke(lattice, with: .color(.white.opacity(0.22)), lineWidth: 1)
                }
            }
            .overlay { shape.strokeBorder(.black.opacity(0.16), lineWidth: 0.75) }
    }
}
