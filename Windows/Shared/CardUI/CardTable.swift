import CardCore
import SuiteUI
import PortUI

/// Onde uma carta está na mesa. A ordem no vetor é a ordem de empilhamento.
public struct CardPlacement: Equatable, Sendable {
    public var card: Card
    /// Canto superior esquerdo, no espaço da mesa.
    public var origin: CGPoint
    public var isFaceUp: Bool

    public init(_ card: Card, at origin: CGPoint, isFaceUp: Bool = true) {
        self.card = card
        self.origin = origin
        self.isFaceUp = isFaceUp
    }
}

extension [CardPlacement] {
    /// Quanto aparece de uma carta aberta que a seguinte da coluna cobre; `nil` se nada a cobre por baixo.
    func visibleHeight(at index: Int) -> CGFloat? {
        guard indices.contains(index + 1), self[index].isFaceUp else { return nil }
        let (card, next) = (self[index].origin, self[index + 1].origin)
        return abs(next.x - card.x) < 0.5 && next.y - card.y > 0.5 ? next.y - card.y : nil
    }

    /// A parte à vista de cada carta, sem as que estão totalmente cobertas. Serve para pilhas e leques
    /// alinhados na vertical ou na horizontal, que são os arranjos usados nas mesas.
    func visibleFrames(size: CGSize) -> [(placement: CardPlacement, frame: CGRect)] {
        enumerated().compactMap { index, placement in
            var frame = CGRect(origin: placement.origin, size: size)
            for other in self[(index + 1)...] {
                let dx = other.origin.x - placement.origin.x, dy = other.origin.y - placement.origin.y
                if abs(dx) < 0.5, dy > -0.5 { frame.size.height = Swift.min(frame.height, Swift.max(0, dy)) }
                if abs(dy) < 0.5, dx > -0.5 { frame.size.width = Swift.min(frame.width, Swift.max(0, dx)) }
            }
            return frame.width < 1 || frame.height < 1 ? nil : (placement, frame)
        }
    }
}

/// Um lugar da mesa que recebe cartas ou cliques, mesmo vazio.
public struct CardZone<ID: Hashable>: Equatable {
    public var id: ID
    /// Área que aceita cartas soltas.
    public var frame: CGRect
    /// Símbolo SF mostrado no espaço vazio.
    public var symbol: String?
    /// Desenha o contorno do espaço vazio, do tamanho de uma carta.
    public var isOutlined: Bool
    public var label: String

    public init(_ id: ID, frame: CGRect, symbol: String? = nil, isOutlined: Bool = true, label: String) {
        self.id = id
        self.frame = frame
        self.symbol = symbol
        self.isOutlined = isOutlined
        self.label = label
    }
}

extension Array {
    /// Um lugar com uma carta no canto dele some do VoiceOver, e a primeira carta à vista ali passa a dizer o
    /// nome dele: "sete de copas, Lixo".
    func namesOfCovered<ID>(by visible: [CardPlacement]) -> (covered: [ID: Card], byCard: [Card: String])
    where Element == CardZone<ID> {
        var covered: [ID: Card] = [:], byCard: [Card: String] = [:]
        for zone in self {
            guard let card = visible.first(where: { $0.origin == zone.frame.origin })?.card else { continue }
            covered[zone.id] = card
            byCard[card] = byCard[card].map { "\($0), \(zone.label)" } ?? zone.label
        }
        return (covered, byCard)
    }
}

/// Mesa de cartas em um único sistema de coordenadas.
///
/// Tem os mesmos parâmetros da mesa do Mac. Lá cada carta é uma view; aqui a mesa inteira é um desenho só, que
/// anima as cartas sozinho, sem refazer a tela a cada quadro.
public struct CardTable<ZoneID: Hashable>: View {
    private let metrics: CardMetrics
    private let placements: [CardPlacement]
    private let zones: [CardZone<ZoneID>]
    private let selection: Set<Card>
    private let lift: (Card) -> [Card]
    private let canDrop: ([Card], ZoneID) -> Bool
    private let onDrop: ([Card], ZoneID) -> Void
    private let onTapCard: (Card) -> Void
    private let onTapZone: (ZoneID) -> Void

    @State private var stage = CardStage()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - selection: cartas realçadas, para jogos em que se escolhem várias antes de agir.
    ///   - lift: as cartas que sobem junto com a que foi pega, de baixo para cima; vazio se não pode.
    ///   - canDrop: se a jogada seria legal. Entre várias zonas, vence a de maior sobreposição.
    public init(
        metrics: CardMetrics,
        placements: [CardPlacement],
        zones: [CardZone<ZoneID>],
        selection: Set<Card> = [],
        lift: @escaping (Card) -> [Card],
        canDrop: @escaping ([Card], ZoneID) -> Bool,
        onDrop: @escaping ([Card], ZoneID) -> Void,
        onTapCard: @escaping (Card) -> Void,
        onTapZone: @escaping (ZoneID) -> Void
    ) {
        self.metrics = metrics
        self.placements = placements
        self.zones = zones
        self.selection = selection
        self.lift = lift
        self.canDrop = canDrop
        self.onDrop = onDrop
        self.onTapCard = onTapCard
        self.onTapZone = onTapZone
    }

    public var body: some View {
        let _ = stage.show(placements, selection: selection, metrics: metrics, isAnimated: !reduceMotion)
        Canvas(link: stage.link, pointer: isEnabled ? receive : nil, renderer: draw)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        for zone in zones { drawEmptySlot(zone, &context) }
        stage.draw(&context)
    }

    private func drawEmptySlot(_ zone: CardZone<ZoneID>, _ context: inout GraphicsContext) {
        let frame = CGRect(origin: zone.frame.origin, size: metrics.size)
        if zone.isOutlined {
            context.fill(Path(roundedRect: frame, cornerRadius: metrics.cornerRadius), with: .color(.primary.opacity(0.05)))
            context.stroke(
                Path(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), cornerRadius: metrics.cornerRadius),
                with: .color(.primary.opacity(0.16)))
        }
        if let symbol = zone.symbol {
            context.draw(
                Text(Image(systemName: symbol)).font(.system(size: metrics.width * 0.34)).foregroundStyle(.primary.opacity(0.22)),
                at: CGPoint(x: frame.midX, y: frame.midY))
        }
    }

    // MARK: Gestos

    private func receive(_ pointer: SurfacePointer) {
        guard pointer.button == .primary else { return }
        switch pointer.phase {
        case .began:
            let hit = placements.last { CGRect(origin: $0.origin, size: metrics.size).contains(pointer.location) }?.card
            stage.drag = CardStage.Drag(start: pointer.location, hit: hit, cards: hit.map(lift) ?? [])
        case .moved:
            stage.moveDrag(to: pointer.location)
        case .ended:
            stage.moveDrag(to: pointer.location)
            guard let finished = stage.endDrag() else { return }
            if finished.isMoving {
                drop(finished)
            } else if hypot(finished.translation.width, finished.translation.height) <= 4 {
                if let card = finished.hit {
                    onTapCard(card)
                } else if let zone = zones.last(where: { $0.frame.contains(finished.start) }) {
                    onTapZone(zone.id)
                }
            }
        case .hovered, .left, .scrolled:
            break
        }
    }

    private func drop(_ drag: CardStage.Drag) {
        guard let lead = placements.first(where: { $0.card == drag.cards.first }) else { return }
        let landed = CGRect(origin: lead.origin, size: metrics.size)
            .offsetBy(dx: drag.translation.width, dy: drag.translation.height)
        let target = zones
            .map { zone in (zone, zone.frame.intersection(landed)) }
            .filter { !$0.1.isEmpty && canDrop(drag.cards, $0.0.id) }
            .max { $0.1.width * $0.1.height < $1.1.width * $1.1.height }
        if let target { onDrop(drag.cards, target.0.id) }
    }
}
