import PearlRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. O desenho em andamento vive aqui e vira uma única jogada.
struct PearlBoardView: View {
    let state: PearlState
    let analysis: PearlAnalysis
    let hint: PearlHint?
    let session: GameSession<PearlRules>
    let requestHint: () -> Void

    @State private var gesture: Gesture?
    /// O espaço do `GridBoard`, para saber o lado da casa ao interpretar o ponteiro.
    @State private var boardSpace = CGSize.zero

    /// O mesmo limite do `GridBoard`, para as contas baterem.
    private static let maximumCell = GridMetrics.largestCell

    private struct Gesture {
        let button: GridPointerEvent.Button
        let start: CGPoint
        /// A última casa por onde o desenho passou.
        var cell: GridPoint
        /// Os traços desenhados, na ordem.
        var path: [Int] = []
        /// Depois de passar de uma casa a outra, o gesto não é mais um clique.
        var isDrawing = false
    }

    var body: some View {
        var painter = PearlPainter(state: state, analysis: analysis, hint: hint)
        if let gesture { painter.preview = changes(along: gesture) }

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

    /// Com o botão principal, põe ou tira a linha; com o secundário, o ×.
    private func mark(after mark: PearlMark, isBlock: Bool) -> PearlMark {
        let wanted: PearlMark = isBlock ? .blocked : .line
        return mark == wanted ? .empty : wanted
    }

    private func toggle(_ edge: Int?, isBlock: Bool) {
        guard let edge else { return }
        session.play(PearlMove(mark(after: state.marks[edge], isBlock: isBlock), at: edge))
    }

    /// O que um desenho muda. O primeiro traço decide se ele põe ou apaga, e só o que muda entra.
    private func changes(along gesture: Gesture) -> [PearlMove.Change] {
        guard let first = gesture.path.first else { return [] }
        let isBlock = gesture.button == .secondary
        let target = mark(after: state.marks[first], isBlock: isBlock)
        let erased: PearlMark = isBlock ? .blocked : .line
        var visited: Set<Int> = []
        return gesture.path.compactMap { edge in
            let current = state.marks[edge]
            // Apagando, só some o que é do mesmo tipo do primeiro.
            let changes = target == .empty ? current == erased : current != target
            return changes && visited.insert(edge).inserted ? PearlMove.Change(edge: edge, mark: target) : nil
        }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let metrics = GridMetrics(size: state.board.size, fitting: boardSpace, maximumCell: Self.maximumCell)
        switch event.phase {
        case .began:
            gesture = session.acceptsInput
                ? event.cell.map { Gesture(button: event.button, start: event.location, cell: $0) }
                : nil
        case .moved:
            extend(to: event.location, metrics)
        case .ended:
            extend(to: event.location, metrics)
            guard let finished = gesture else { return }
            gesture = nil
            if finished.isDrawing {
                let changes = changes(along: finished)
                if !changes.isEmpty { session.play(PearlMove(changes: changes)) }
            } else if event.cell != nil,
                      // Soltar longe sem ter desenhado desiste do clique.
                      hypot(event.location.x - finished.start.x, event.location.y - finished.start.y)
                        <= metrics.cell * 0.5 {
                toggle(
                    PearlTargets.edge(near: finished.start, state.board, metrics),
                    isBlock: finished.button == .secondary)
            }
        }
    }

    private func extend(to location: CGPoint, _ metrics: GridMetrics) {
        guard var current = gesture,
              // Uma tremida não vira desenho, nem perto do meio de um traço.
              current.isDrawing
                || hypot(location.x - current.start.x, location.y - current.start.y) > metrics.cell * 0.3,
              let cell = PearlTargets.cell(reachedAt: location, state.board, metrics),
              cell != current.cell,
              // Só anda em linha reta: para uma casa fora dela, espera o ponteiro voltar.
              cell.row == current.cell.row || cell.column == current.cell.column
        else { return }
        for next in current.cell.path(to: cell) {
            let direction = GridDirection.allCases.first { current.cell.moved($0) == next }
            guard let direction, let edge = state.board.edge(from: current.cell, direction) else { return }
            // Voltar pelo último traço desfaz o passo.
            if current.path.last == edge { current.path.removeLast() } else { current.path.append(edge) }
            current.cell = next
        }
        current.isDrawing = true
        gesture = current
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isBlock = press.modifiers.contains(.shift)
        let action: () -> Void
        switch press.characters.lowercased() {
        case "w": action = { toggle(state.board.edge(from: cell, .up), isBlock: isBlock) }
        case "a": action = { toggle(state.board.edge(from: cell, .left), isBlock: isBlock) }
        case "s": action = { toggle(state.board.edge(from: cell, .down), isBlock: isBlock) }
        case "d": action = { toggle(state.board.edge(from: cell, .right), isBlock: isBlock) }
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
        if let pearl = state.board.pearl(at: cell) {
            let status = switch analysis.pearls[cell] {
            case .satisfied: "cumprida"
            case .violated: "o laço não tem mais como passar por ela"
            case .pending, nil: "por cumprir"
            }
            parts.append("pérola \(pearl == .white ? "branca" : "preta"), \(status)")
        }
        let hinted = Set(hint?.move.changes.map(\.edge) ?? [])
        let directions: [(GridDirection, String)] = [
            (.up, "acima"), (.right, "à direita"), (.down, "abaixo"), (.left, "à esquerda"),
        ]
        var lines = 0
        for (direction, name) in directions {
            guard let edge = state.board.edge(from: cell, direction) else { continue }
            let content = switch state.marks[edge] {
            case .empty: "vazio"
            case .line: "linha"
            case .blocked: "×"
            }
            var part = "\(name): \(content)"
            if state.marks[edge] == .line { lines += 1 }
            if analysis.closedEdges.contains(edge) { part += ", em um laço fechado antes da hora" }
            if hinted.contains(edge) { part += ", indicado pela dica" }
            if hint?.path.contains(edge) == true { part += ", no caminho destacado pela dica" }
            parts.append(part)
        }
        if analysis.crowdedCells.contains(cell) {
            parts.append("linhas demais nesta casa")
        } else if lines == 1 {
            parts.append("ponta solta")
        }
        if let hint, hint.pearl == cell || hint.cells.contains(cell) { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}

/// O único lugar que decide qual traço ou casa um ponto do ponteiro escolhe.
enum PearlTargets {
    /// O traço mais próximo, ou `nil` longe de todos ou quando dois empatam, como no centro exato de uma casa.
    static func edge(near location: CGPoint, _ board: PearlBoard, _ metrics: GridMetrics) -> Int? {
        // Em casas: o centro da casa (r, c) fica em (c, r).
        let x = location.x / metrics.cell - 0.5
        let y = location.y / metrics.cell - 0.5
        var best: (edge: Int, distance: CGFloat)?
        var isTied = false
        for edge in 0..<board.edgeCount {
            let (a, b) = board.ends(of: edge)
            let dx = x - min(max(x, CGFloat(a.column)), CGFloat(b.column))
            let dy = y - min(max(y, CGFloat(a.row)), CGFloat(b.row))
            let distance = hypot(dx, dy)
            guard let current = best else {
                best = (edge, distance)
                continue
            }
            if distance < current.distance - 0.001 {
                best = (edge, distance)
                isTied = false
            } else if distance < current.distance + 0.001 {
                isTied = true
            }
        }
        guard let best, !isTied, best.distance <= 0.45 else { return nil }
        return best.edge
    }

    /// A casa em que o ponteiro entrou de verdade. A folga evita que ele oscile entre duas no meio de um traço.
    static func cell(reachedAt location: CGPoint, _ board: PearlBoard, _ metrics: GridMetrics) -> GridPoint? {
        guard let cell = metrics.point(at: location) else { return nil }
        let center = metrics.center(cell)
        return hypot(location.x - center.x, location.y - center.y) <= metrics.cell * 0.38 ? cell : nil
    }
}
