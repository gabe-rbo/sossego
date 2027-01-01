import BridgesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. O gesto em andamento vive aqui e vira uma única jogada.
struct BridgesBoardView: View {
    let state: BridgesState
    let analysis: BridgesAnalysis
    let hint: BridgesHint?
    let session: GameSession<BridgesRules>
    let requestHint: () -> Void

    @State private var gesture: Gesture?
    @State private var targets = BridgesTargets()
    /// O espaço do `GridBoard`, para saber o lado da casa ao interpretar o ponteiro.
    @State private var boardSpace = CGSize.zero

    /// O mesmo limite do `GridBoard`, para as contas baterem.
    private static let maximumCell = GridMetrics.largestCell

    private struct Gesture {
        let button: GridPointerEvent.Button
        /// Onde o clique começou: uma ilha, de onde se arrasta, ou uma casa de água.
        let cell: GridPoint
        /// A ligação que o arrasto a partir de uma ilha escolheu.
        var dragged: Int?
    }

    var body: some View {
        var painter = BridgesPainter(state: state, analysis: analysis, hint: hint)
        if let gesture, let link = gesture.dragged {
            let move = move(on: link, isBlock: gesture.button == .secondary)
            // Sem prévia quando as regras vão recusar, como em uma ligação cruzada.
            if BridgesRules.applying(move, to: state) != nil { painter.preview = move.changes.first }
        }

        return GridBoard(
            size: state.board.size,
            maximumCell: Self.maximumCell,
            label: label,
            onPointer: point,
            onKey: key,
            draw: painter.draw)
            .onGeometryChange(for: CGSize.self, of: \.size) { boardSpace = $0 }
            .onChange(of: state) { gesture = nil }
    }

    // MARK: Jogadas

    /// Com o botão principal: nenhuma, uma, duas e nenhuma; o × volta a vazia. Com o secundário: põe ou tira o ×.
    private func move(on link: Int, isBlock: Bool) -> BridgesMove {
        let mark = state.marks[link]
        let next: BridgesMark = if isBlock {
            mark == .blocked ? .empty : .blocked
        } else {
            switch mark {
            case .empty: .single
            case .single: .double
            case .double, .blocked: .empty
            }
        }
        return BridgesMove(next, at: link)
    }

    /// As regras recusam o que não pode, como uma ponte que cruza outra.
    private func play(_ link: Int?, isBlock: Bool) {
        guard let link else { return }
        session.play(move(on: link, isBlock: isBlock))
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let metrics = GridMetrics(size: state.board.size, fitting: boardSpace, maximumCell: Self.maximumCell)
        switch event.phase {
        case .began:
            gesture = session.acceptsInput ? event.cell.map { Gesture(button: event.button, cell: $0) } : nil
        case .moved:
            guard let current = gesture, state.board.count(at: current.cell) != nil else { return }
            let link = targets.link(from: current.cell, toward: event.location, state.board, metrics)
            if link != current.dragged { gesture?.dragged = link }
        case .ended:
            guard let current = gesture else { return }
            gesture = nil
            let isBlock = current.button == .secondary
            if state.board.count(at: current.cell) != nil {
                // Soltar perto da ilha de origem não faz nada.
                play(targets.link(from: current.cell, toward: event.location, state.board, metrics), isBlock: isBlock)
            } else if event.cell == current.cell {
                play(targets.link(through: current.cell, near: event.location, state, metrics), isBlock: isBlock)
            }
        }
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isBlock = press.modifiers.contains(.shift)
        let action: () -> Void
        switch press.characters.lowercased() {
        case "w": action = { play(state.board.link(from: cell, .up), isBlock: isBlock) }
        case "a": action = { play(state.board.link(from: cell, .left), isBlock: isBlock) }
        case "s": action = { play(state.board.link(from: cell, .down), isBlock: isBlock) }
        case "d": action = { play(state.board.link(from: cell, .right), isBlock: isBlock) }
        case " ": action = { play(targets.link(through: cell, state), isBlock: isBlock) }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        let hinted = Set(hint?.move.changes.map(\.link) ?? [])

        if let count = state.board.count(at: cell) {
            let built = state.board.links(of: cell).reduce(0) { $0 + state.marks[$1].bridges }
            parts.append("ilha \(count)")
            parts.append(built == 1 ? "com 1 ponte" : "com \(built) pontes")
            switch analysis.islands[cell] {
            case .satisfied: parts.append("completa")
            case .tooMany: parts.append("com pontes demais")
            case .notEnoughRoom: parts.append("sem lugar para as pontes que faltam")
            case .pending, nil: parts.append("incompleta")
            }
            let directions: [(GridDirection, String)] = [
                (.up, "acima"), (.right, "à direita"), (.down, "abaixo"), (.left, "à esquerda"),
            ]
            for (direction, name) in directions {
                guard let link = state.board.link(from: cell, direction) else { continue }
                let content = switch state.marks[link] {
                case .empty: state.isCrossed(link) ? "cruzada por uma ponte" : "sem ponte"
                case .single: "1 ponte"
                case .double: "2 pontes"
                case .blocked: "marcada com ×"
                }
                var part = "\(name): \(content)"
                if hinted.contains(link) { part += ", indicada pela dica" }
                if hint?.limited.contains(link) == true { part += ", tracejada pela dica" }
                parts.append(part)
            }
            if analysis.isolated.contains(cell) { parts.append("em um grupo separado") }
            if hint?.islands.contains(cell) == true { parts.append("destacada pela dica") }
        } else {
            let links = targets.links(through: cell, state.board)
            let bridge = links.first { state.marks[$0].bridges > 0 }
            if let bridge {
                let kind = state.marks[bridge] == .double ? "ponte dupla" : "ponte"
                parts.append("\(kind) \(state.board.links[bridge].isHorizontal ? "horizontal" : "vertical")")
            } else {
                parts.append("água")
                for link in links where state.marks[link] == .blocked {
                    parts.append("× \(state.board.links[link].isHorizontal ? "horizontal" : "vertical")")
                }
            }
            if links.contains(where: hinted.contains) { parts.append("indicada pela dica") }
            if links.contains(where: { hint?.limited.contains($0) == true }) { parts.append("tracejada pela dica") }
        }
        return parts.joined(separator: ", ")
    }
}

/// O único lugar que decide qual ligação um gesto escolhe, para clique, prévia e teclado não divergirem.
///
/// Guarda o mapa das casas de água, calculado uma vez por tabuleiro.
@MainActor
final class BridgesTargets {
    private var board: BridgesBoard?
    private var water: [GridPoint: [Int]] = [:]

    /// As ligações que passam por uma casa de água: nenhuma, uma ou duas que se cruzam.
    func links(through cell: GridPoint, _ board: BridgesBoard) -> [Int] {
        if board != self.board {
            self.board = board
            water = [:]
            for (index, link) in board.links.enumerated() {
                for cell in link.water { water[cell, default: []].append(index) }
            }
        }
        return water[cell] ?? []
    }

    /// Em um cruzamento, a ligação que já tem ponte; senão, a de linha central mais próxima de `location`;
    /// em empate ou sem ponteiro, a horizontal.
    func link(
        through cell: GridPoint, near location: CGPoint? = nil, _ state: BridgesState, _ metrics: GridMetrics? = nil
    ) -> Int? {
        let links = links(through: cell, state.board)
        if let built = links.first(where: { state.marks[$0].bridges > 0 }) { return built }
        let horizontal = links.first { state.board.links[$0].isHorizontal }
        let vertical = links.first { !state.board.links[$0].isHorizontal }
        guard let horizontal, let vertical else { return horizontal ?? vertical }
        guard let location, let metrics else { return horizontal }
        let center = metrics.center(cell)
        return abs(location.x - center.x) < abs(location.y - center.y) ? vertical : horizontal
    }

    /// A ligação que sai da ilha na direção do arrasto, ou `nil` enquanto o ponteiro está perto dela.
    func link(
        from island: GridPoint, toward location: CGPoint, _ board: BridgesBoard, _ metrics: GridMetrics
    ) -> Int? {
        let center = metrics.center(island)
        let (dx, dy) = (location.x - center.x, location.y - center.y)
        guard max(abs(dx), abs(dy)) > metrics.cell * 0.35 else { return nil }
        let direction: GridDirection = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
        return board.link(from: island, direction)
    }
}
