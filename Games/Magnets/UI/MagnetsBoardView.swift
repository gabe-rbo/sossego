import MagnetsRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. As duas últimas linhas e colunas da grade guardam os números.
struct MagnetsBoardView: View {
    let state: MagnetsState
    let analysis: MagnetsAnalysis
    let hint: MagnetsHint?
    let session: GameSession<MagnetsRules>
    let requestHint: () -> Void

    @State private var stroke: Stroke?

    private struct Stroke {
        let start: GridPoint
        let isSecondary: Bool
        /// O que o arrasto deixa nas peças: neutra ou nada.
        let mark: MagnetsMark
        var tiles: [Int]
        /// `nil` enquanto o ponteiro está fora do tabuleiro.
        var last: GridPoint?
        var isDrag = false
    }

    var body: some View {
        var painter = MagnetsPainter(state: state, analysis: analysis, hint: hint)
        if let stroke, stroke.isDrag { painter.preview = changes(of: stroke) }

        return GridBoard(
            size: MagnetsPainter.grid(of: state.board),
            label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onChange(of: state) { stroke = nil }
    }

    // MARK: Marcas

    private func index(_ point: GridPoint) -> Int? { state.board.size.contains(point) ? state.board.size.index(point) : nil }

    private func tile(_ cell: Int) -> Int { state.board.tileOf[cell] }

    private func put(_ mark: MagnetsMark, on tile: Int) { session.play(MagnetsMove(mark, on: tile)) }

    /// Põe este polo nesta casa, e o outro na outra metade da peça.
    private func put(_ pole: MagnetsPole, at cell: Int) {
        let isFirst = state.board.tiles[tile(cell)].first == cell
        put((pole == .plus) == isFirst ? .forward : .backward, on: tile(cell))
    }

    private func cycle(_ cell: Int) {
        switch state.pole(at: cell) {
        case .plus: put(.minus, at: cell)
        case .minus: put(.neutral, on: tile(cell))
        case nil: if state.mark(at: cell) == .neutral { put(.empty, on: tile(cell)) } else { put(.plus, at: cell) }
        }
    }

    private func cycleNote(_ cell: Int) {
        let next: MagnetsMark = switch state.mark(at: cell) {
        case .neutral: .charged
        case .charged: .empty
        case .empty, .forward, .backward: .neutral
        }
        put(next, on: tile(cell))
    }

    private func toggle(_ mark: MagnetsMark, at cell: Int) {
        put(state.mark(at: cell) == mark ? .empty : mark, on: tile(cell))
    }

    /// Marca como neutras as peças vazias de uma fileira com as duas contas completas.
    private func finish(_ point: GridPoint) {
        guard let (line, _) = MagnetsPainter.clue(at: point, on: state.board),
              MagnetsPole.allCases.allSatisfy({ analysis.status(ofLine: line, $0) == .satisfied })
        else { return }
        let tiles = Set(state.board.cells(ofLine: line).map(tile)).filter { state.marks[$0] == .empty }.sorted()
        if !tiles.isEmpty { session.play(MagnetsMove(changes: tiles.map { .init(tile: $0, mark: .neutral) })) }
    }

    private func act(_ point: GridPoint, isSecondary: Bool) {
        guard let cell = index(point) else { return finish(point) }
        if isSecondary { cycleNote(cell) } else { cycle(cell) }
    }

    /// O arrasto não mexe em ímãs.
    private func changes(of stroke: Stroke) -> [MagnetsMove.Change] {
        stroke.tiles.filter { !state.marks[$0].isDecided || state.marks[$0] == .neutral }.filter { state.marks[$0] != stroke.mark }
            .map { .init(tile: $0, mark: stroke.mark) }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            stroke = nil
            guard session.acceptsInput, let point = event.cell else { return }
            let cell = index(point)
            stroke = Stroke(
                start: point, isSecondary: event.button == .secondary,
                mark: cell.map { state.mark(at: $0) } == .neutral ? .empty : .neutral, tiles: cell.map { [tile($0)] } ?? [], last: point)
        case .moved:
            extend(to: event.cell)
        case .ended:
            extend(to: event.cell)
            guard let finished = stroke else { return }
            stroke = nil
            if finished.isDrag {
                let changes = changes(of: finished)
                if !changes.isEmpty { session.play(MagnetsMove(changes: changes)) }
            } else if event.cell == finished.start {
                act(finished.start, isSecondary: finished.isSecondary)
            }
        }
    }

    private func extend(to point: GridPoint?) {
        guard var next = stroke, point != next.last else { return }
        if let point {
            for step in next.last?.path(to: point) ?? [point] {
                if let cell = index(step), !next.tiles.contains(tile(cell)) { next.tiles.append(tile(cell)) }
            }
            next.isDrag = true
        }
        next.last = point
        stroke = next
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let cell = index(point)
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ": action = { act(point, isSecondary: false) }
        case "+", "=": action = { if let cell { put(.plus, at: cell) } }
        case "-", "−": action = { if let cell { put(.minus, at: cell) } }
        case "x": action = { if let cell { toggle(.neutral, at: cell) } }
        case "m": action = { if let cell { toggle(.charged, at: cell) } }
        case "\u{7F}", "\u{8}": action = { if let cell { put(.empty, on: tile(cell)) } }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ point: GridPoint) -> String {
        let board = state.board
        guard let cell = index(point) else {
            guard let (line, pole) = MagnetsPainter.clue(at: point, on: board) else { return "Canto vazio" }
            let name = line < board.size.rows ? "Linha \(line + 1)" : "Coluna \(line - board.size.rows + 1)"
            let kind = pole == .plus ? "positivos" : "negativos"
            guard let clue = board.clue(ofLine: line, pole) else { return "\(name): conta de polos \(kind) escondida" }
            let one = pole == .plus ? "positivo" : "negativo"
            var parts = ["\(name): \(quantity(clue, "polo \(one)", "polos \(kind)"))"]
            switch analysis.status(ofLine: line, pole) {
            case .pending: break
            case .satisfied: parts.append("completa")
            case .tooMany: parts.append("com polos demais")
            case .notEnoughRoom: parts.append("sem espaço para os que faltam")
            }
            if hint?.lines.contains(line) == true { parts.append("destacada pela dica") }
            return parts.joined(separator: ", ")
        }
        let tile = board.tiles[tile(cell)], isAcross = tile.second == tile.first + 1
        let half = cell == tile.first ? (isAcross ? "esquerda" : "de cima") : (isAcross ? "direita" : "de baixo")
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)", "metade \(half) da peça"]
        switch state.mark(at: cell) {
        case .empty: parts.append("vazia")
        case .neutral: parts.append("neutra")
        case .charged: parts.append("ímã sem lado definido")
        case .forward, .backward: parts.append(state.pole(at: cell) == .plus ? "polo positivo" : "polo negativo")
        }
        if analysis.touching.contains(cell) { parts.append("encosta em um polo igual") }
        if hint?.move.changes.contains(where: { $0.tile == self.tile(cell) }) == true { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}
