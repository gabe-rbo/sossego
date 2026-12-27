import CardCore
import SuiteUI
import SwiftUI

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
/// O jogo calcula `placements` e `zones` a partir da posição; a mesa cuida de animação, arrasto e
/// clique. Como cada carta física tem identidade própria, ela desliza sozinha entre as pilhas,
/// inclusive com dois ou mais baralhos.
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

    /// Os números das cartas em uma sala. Uma classe, porque são calculados enquanto a mesa se desenha.
    private final class Identities {
        var table = CardIdentities()
    }

    /// Fora das salas cada carta física tem identidade própria.
    private enum DrawingID: Hashable {
        case card(Card)
        case number(Int)
    }

    private struct Drawing: Identifiable {
        let id: DrawingID
        let index: Int
        let placement: CardPlacement
    }

    private struct Drag {
        var hit: Card?
        var cards: [Card]
        var translation: CGSize = .zero
        var isMoving = false
    }

    @State private var drag: Drag?
    /// Cartas em voo ficam acima das outras até pousar.
    @State private var flying: Set<Card> = []
    @State private var landing: Task<Void, Never>?
    @State private var identities = Identities()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        ZStack(alignment: .topLeading) {
            ForEach(zones, id: \.id) { zone in
                emptySlot(zone).offset(x: zone.frame.minX, y: zone.frame.minY)
            }
            ForEach(drawings) { cardView($0.placement, index: $0.index) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityChildren { accessibleTable }
        .onChange(of: placements) { old, new in raiseMovedCards(from: old, to: new) }
    }

    // MARK: Desenho

    private var drawings: [Drawing] {
        guard RoomCenter.shared.isActive else {
            return placements.enumerated().map { Drawing(id: .card($1.card), index: $0, placement: $1) }
        }
        let ids = identities.table.ids(for: placements)
        return placements.enumerated().map { Drawing(id: .number(ids[$0]), index: $0, placement: $1) }
    }

    private func cardView(_ placement: CardPlacement, index: Int) -> some View {
        let card = placement.card
        let isDragged = drag?.isMoving == true && drag?.cards.contains(card) == true
        let offset = isDragged ? drag!.translation : .zero
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
        return CardView(card, isFaceUp: placement.isFaceUp, metrics: metrics, visibleHeight: placements.visibleHeight(at: index))
            .equatable()
            .overlay {
                if selection.contains(card) { shape.strokeBorder(Theme.selection, lineWidth: 3) }
            }
            .shadow(color: .black.opacity(isDragged ? 0.28 : 0), radius: isDragged ? 8 : 0, y: isDragged ? 5 : 0)
            .offset(
                x: placement.origin.x + offset.width,
                y: placement.origin.y + offset.height - (selection.contains(card) ? metrics.height * 0.08 : 0))
            // Durante o arrasto a carta segue o ponteiro sem atraso.
            .animation(reduceMotion || isDragged ? nil : Theme.motion, value: placement)
            .animation(reduceMotion || isDragged ? nil : Theme.motion, value: isDragged)
            .animation(reduceMotion ? nil : Theme.motion, value: selection.contains(card))
            .zIndex(Double(index) + (isDragged ? 20_000 : flying.contains(card) ? 10_000 : 0))
    }

    /// O que o VoiceOver percorre: só o que aparece, cada carta com a área que está à vista.
    /// Sem isso, uma carta aberta disputaria o toque com as fechadas que ela cobre.
    private var accessibleTable: some View {
        let visible = placements.visibleFrames(size: metrics.size)
        let names = zones.namesOfCovered(by: visible.map(\.placement))
        return ZStack(alignment: .topLeading) {
            ForEach(zones.filter { names.covered[$0.id] == nil }, id: \.id) { zone in
                accessibleArea(CGRect(origin: zone.frame.origin, size: metrics.size), zone.label) { onTapZone(zone.id) }
            }
            ForEach(visible, id: \.placement.card) { item in
                let card = item.placement.card
                accessibleArea(item.frame, item.placement.isFaceUp ? card.name : "carta fechada") { onTapCard(card) }
                    .accessibilityValue(names.byCard[card] ?? "")
                    .accessibilityAddTraits(selection.contains(card) ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func accessibleArea(_ frame: CGRect, _ label: String, action: @escaping () -> Void) -> some View {
        Color.clear
            .frame(width: frame.width, height: frame.height)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
            .offset(x: frame.minX, y: frame.minY)
    }

    @ViewBuilder private func emptySlot(_ zone: CardZone<ZoneID>) -> some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
        ZStack {
            if zone.isOutlined {
                shape.fill(.primary.opacity(0.05))
                shape.strokeBorder(.primary.opacity(0.16), lineWidth: 1)
            }
            if let symbol = zone.symbol {
                Image(systemName: symbol)
                    .font(.system(size: metrics.width * 0.34))
                    .foregroundStyle(.primary.opacity(0.22))
            }
        }
        .frame(width: metrics.width, height: metrics.height)
    }

    // MARK: Gestos

    private func frame(_ placement: CardPlacement) -> CGRect { CGRect(origin: placement.origin, size: metrics.size) }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if drag == nil {
                    let hit = placements.last { frame($0).contains(value.startLocation) }?.card
                    drag = Drag(hit: hit, cards: hit.map(lift) ?? [])
                }
                let distance = hypot(value.translation.width, value.translation.height)
                if distance > 4, drag?.cards.isEmpty == false { drag?.isMoving = true }
                drag?.translation = value.translation
            }
            .onEnded { value in
                guard let finished = drag else { return }
                drag = nil
                if finished.isMoving {
                    drop(finished)
                } else if hypot(value.translation.width, value.translation.height) <= 4 {
                    if let card = finished.hit {
                        onTapCard(card)
                    } else if let zone = zones.last(where: { $0.frame.contains(value.startLocation) }) {
                        onTapZone(zone.id)
                    }
                }
            }
    }

    private func drop(_ drag: Drag) {
        raise(Set(drag.cards))
        guard let lead = placements.first(where: { $0.card == drag.cards.first }) else { return }
        let landed = frame(lead).offsetBy(dx: drag.translation.width, dy: drag.translation.height)
        let target = zones
            .map { zone in (zone, zone.frame.intersection(landed)) }
            .filter { !$0.1.isEmpty && canDrop(drag.cards, $0.0.id) }
            .max { $0.1.width * $0.1.height < $1.1.width * $1.1.height }
        if let target { onDrop(drag.cards, target.0.id) }
    }

    // MARK: Voo

    private func raiseMovedCards(from old: [CardPlacement], to new: [CardPlacement]) {
        // Em uma sala, a carta fechada de antes era outra: voa a que se abriu agora.
        guard !RoomCenter.shared.isActive else {
            let open = Dictionary(uniqueKeysWithValues: old.filter(\.isFaceUp).map { ($0.card, $0.origin) })
            return raise(Set(new.filter { $0.isFaceUp && open[$0.card] != $0.origin }.map(\.card)))
        }
        let before = Dictionary(uniqueKeysWithValues: old.map { ($0.card, $0.origin) })
        let moved = new.filter { placement in
            guard let origin = before[placement.card] else { return false }
            return origin != placement.origin
        }
        raise(Set(moved.map(\.card)))
    }

    private func raise(_ cards: Set<Card>) {
        // Uma mudança de tamanho da janela move tudo; aí a ordem normal já serve.
        guard !cards.isEmpty, cards.count < placements.count / 2 else { return }
        flying.formUnion(cards)
        landing?.cancel()
        landing = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { flying = [] }
        }
    }
}
