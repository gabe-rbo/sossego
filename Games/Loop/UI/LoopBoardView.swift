import LoopRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. O desenho em andamento vive aqui e vira uma única jogada.
///
/// Cada casa do `GridBoard` é um canto do tabuleiro, centrado nela.
struct LoopBoardView: View {
    let state: LoopState
    let analysis: LoopAnalysis
    let hint: LoopHint?
    let session: GameSession<LoopRules>
    let requestHint: () -> Void

    @State private var gesture: Gesture?
    /// O espaço do `GridBoard`, para saber o lado da casa ao interpretar o ponteiro.
    @State private var boardSpace = CGSize.zero

    /// O mesmo limite do `GridBoard`, para as contas baterem.
    private static let maximumCell = GridMetrics.largestCell

    private struct Gesture {
        let button: GridPointerEvent.Button
        let start: CGPoint
        /// O último canto por onde o desenho passou.
        var corner: GridPoint
        /// Os traços desenhados, na ordem.
        var path: [Int] = []
        /// Depois de passar de um canto a outro, o gesto não é mais um clique.
        var isDrawing = false
    }

    var body: some View {
        var painter = LoopPainter(state: state, analysis: analysis, hint: hint)
        if let gesture { painter.preview = changes(along: gesture) }

        return GridBoard(
            size: state.board.corners,
            maximumCell: Self.maximumCell,
            label: label,
            onPointer: point,
            onKey: key,
            draw: painter.draw)
            // O cursor fica em um canto. Redondo e pequeno, não cobre os números em volta.
            .roundCursor(size: 0.5)
            .onGeometryChange(for: CGSize.self, of: \.size) { boardSpace = $0 }
            .onChange(of: state) { gesture = nil }
    }

    // MARK: Jogadas

    /// Com o botão principal, põe ou tira a linha; com o secundário, o ×.
    private func mark(after mark: LoopMark, isBlock: Bool) -> LoopMark {
        let wanted: LoopMark = isBlock ? .blocked : .line
        return mark == wanted ? .empty : wanted
    }

    private func toggle(_ edge: Int?, isBlock: Bool) {
        guard let edge else { return }
        session.play(LoopMove(mark(after: state.marks[edge], isBlock: isBlock), at: edge))
    }

    /// O que um desenho muda. O primeiro traço decide se ele põe ou apaga, e só o que muda entra.
    private func changes(along gesture: Gesture) -> [LoopMove.Change] {
        guard let first = gesture.path.first else { return [] }
        let isBlock = gesture.button == .secondary
        let target = mark(after: state.marks[first], isBlock: isBlock)
        let erased: LoopMark = isBlock ? .blocked : .line
        var visited: Set<Int> = []
        return gesture.path.compactMap { edge in
            let current = state.marks[edge]
            // Apagando, só some o que é do mesmo tipo do primeiro.
            let changes = target == .empty ? current == erased : current != target
            return changes && visited.insert(edge).inserted ? LoopMove.Change(edge: edge, mark: target) : nil
        }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let metrics = GridMetrics(size: state.board.corners, fitting: boardSpace, maximumCell: Self.maximumCell)
        switch event.phase {
        case .began:
            gesture = session.acceptsInput
                ? event.cell.map { Gesture(button: event.button, start: event.location, corner: $0) }
                : nil
        case .moved:
            extend(to: event.location, metrics)
        case .ended:
            extend(to: event.location, metrics)
            guard let finished = gesture else { return }
            gesture = nil
            if finished.isDrawing {
                let changes = changes(along: finished)
                if !changes.isEmpty { session.play(LoopMove(changes: changes)) }
            } else if event.cell != nil,
                      // Soltar longe sem ter desenhado desiste do clique.
                      hypot(event.location.x - finished.start.x, event.location.y - finished.start.y)
                        <= metrics.cell * 0.5 {
                toggle(
                    LoopTargets.edge(near: finished.start, state.board, metrics),
                    isBlock: finished.button == .secondary)
            }
        }
    }

    private func extend(to location: CGPoint, _ metrics: GridMetrics) {
        guard var current = gesture,
              // Uma tremida não vira desenho, nem perto do meio de um traço.
              current.isDrawing
                || hypot(location.x - current.start.x, location.y - current.start.y) > metrics.cell * 0.3,
              let corner = LoopTargets.corner(reachedAt: location, state.board, metrics),
              corner != current.corner,
              // Só anda em linha reta: para um canto fora dela, espera o ponteiro voltar.
              corner.row == current.corner.row || corner.column == current.corner.column
        else { return }
        for next in current.corner.path(to: corner) {
            let direction = GridDirection.allCases.first { current.corner.moved($0) == next }
            guard let direction, let edge = state.board.edge(from: current.corner, direction) else { return }
            // Voltar pelo último traço desfaz o passo.
            if current.path.last == edge { current.path.removeLast() } else { current.path.append(edge) }
            current.corner = next
        }
        current.isDrawing = true
        gesture = current
    }

    // MARK: Teclado

    private func key(_ corner: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isBlock = press.modifiers.contains(.shift)
        let action: () -> Void
        switch press.characters.lowercased() {
        case "w": action = { toggle(state.board.edge(from: corner, .up), isBlock: isBlock) }
        case "a": action = { toggle(state.board.edge(from: corner, .left), isBlock: isBlock) }
        case "s": action = { toggle(state.board.edge(from: corner, .down), isBlock: isBlock) }
        case "d": action = { toggle(state.board.edge(from: corner, .right), isBlock: isBlock) }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ corner: GridPoint) -> String {
        var parts = ["Canto, linha \(corner.row + 1), coluna \(corner.column + 1)"]
        let hinted = Set(hint?.move.changes.map(\.edge) ?? [])
        let directions: [(GridDirection, String)] = [
            (.up, "acima"), (.right, "à direita"), (.down, "abaixo"), (.left, "à esquerda"),
        ]
        var lines = 0
        for (direction, name) in directions {
            guard let edge = state.board.edge(from: corner, direction) else { continue }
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

        let cells = [
            (GridPoint(corner.row - 1, corner.column - 1), "acima à esquerda"),
            (GridPoint(corner.row - 1, corner.column), "acima à direita"),
            (GridPoint(corner.row, corner.column - 1), "abaixo à esquerda"),
            (GridPoint(corner.row, corner.column), "abaixo à direita"),
        ]
        for (cell, position) in cells {
            guard let clue = state.board.clue(at: cell) else { continue }
            let status = switch analysis.clues[cell] {
            case .satisfied: "cumprido"
            case .tooMany: "com linhas demais"
            case .notEnoughRoom: "sem traços livres suficientes"
            case .pending, nil: "incompleto"
            }
            var part = "número \(clue) \(position), \(status)"
            if hint?.cells.contains(cell) == true { part += ", destacado pela dica" }
            parts.append(part)
        }

        if analysis.crowdedCorners.contains(corner) {
            parts.append("linhas demais neste canto")
        } else if lines == 1 {
            parts.append("ponta solta")
        }
        if hint?.corners.contains(corner) == true { parts.append("canto destacado pela dica") }
        return parts.joined(separator: ", ")
    }
}

/// O único lugar que decide qual traço ou canto um ponto do ponteiro escolhe.
enum LoopTargets {
    /// O traço mais próximo, ou `nil` longe de todos ou quando dois empatam, como no meio exato de um canto.
    static func edge(near location: CGPoint, _ board: LoopBoard, _ metrics: GridMetrics) -> Int? {
        // Em unidades de canto: o canto (r, c) fica em (c, r).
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

    /// O canto em que o ponteiro entrou de verdade. A folga evita que ele oscile entre dois no meio de um traço.
    static func corner(reachedAt location: CGPoint, _ board: LoopBoard, _ metrics: GridMetrics) -> GridPoint? {
        guard let corner = metrics.point(at: location) else { return nil }
        let center = metrics.center(corner)
        return hypot(location.x - center.x, location.y - center.y) <= metrics.cell * 0.38 ? corner : nil
    }
}
