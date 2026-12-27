import DamasRules
import SuiteCore
import SuiteUI
import SwiftUI

struct DamasBoard: View {
    let state: DamasState
    let session: GameSession<DamasRules>
    let isBlackAtBottom: Bool
    let cell: CGFloat

    @State private var tracker: DamasPieceTracker
    @State private var choice: Choice?
    @State private var drag: Drag?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A peça escolhida e os caminhos que ainda combinam com as casas já indicadas.
    private struct Choice {
        struct Route {
            let move: DamasMove
            let stops: [Int]
        }

        let from: Int
        var routes: [Route]
        /// Quantas paradas a pessoa já indicou.
        var step = 0

        var current: Int { step == 0 ? from : routes[0].stops[step - 1] }
        /// Próximas paradas e chegadas possíveis.
        var targets: Set<Int> { Set(routes.flatMap { [$0.stops[step], $0.move.to] }) }

        enum Answer { case play(DamasMove), advance(Choice), none }

        func going(to square: Int) -> Answer {
            // Clicar na chegada basta quando só um lance termina ali.
            let arrivals = Set(routes.filter { $0.move.to == square }.map(\.move))
            let next = routes.filter { $0.stops[step] == square }
            if arrivals.count == 1, next.allSatisfy({ arrivals.contains($0.move) }) { return .play(arrivals.first!) }
            let moves = Set(next.map(\.move))
            guard !moves.isEmpty else { return .none }
            if moves.count == 1 { return .play(moves.first!) }
            // Um lance pode acabar aqui só se todos os outros também não seguem adiante.
            let longer = next.filter { $0.stops.count > step + 1 }
            guard !longer.isEmpty else { return .play(next[0].move) }
            return .advance(Choice(from: from, routes: longer, step: step + 1))
        }
    }

    private struct Drag {
        let start: CGPoint
        var location: CGPoint
        let wasSelected: Bool
        var isLifted = false
    }

    init(state: DamasState, session: GameSession<DamasRules>, isBlackAtBottom: Bool, cell: CGFloat) {
        self.state = state
        self.session = session
        self.isBlackAtBottom = isBlackAtBottom
        self.cell = cell
        _tracker = State(initialValue: DamasPieceTracker(state.position))
    }

    private var geometry: DamasGeometry { state.position.geometry }
    private var motion: Animation? { reduceMotion ? nil : Theme.motion }
    private var canPlay: Bool {
        session.acceptsInput && state.position.sideToMove.seat != state.computerSeat
    }

    var body: some View {
        let choice = choice
        let movable = canPlay ? Set(state.legalMoves.map(\.from)) : []
        let mustCapture = canPlay && state.position.rules.mandatoryCapture && state.legalMoves.first?.isCapture == true
        GridBoard(
            size: GridSize(rows: geometry.side, columns: geometry.side),
            maximumCell: cell,
            label: { label(for: $0, choice: choice, movable: mustCapture ? movable : []) },
            onPointer: handlePointer,
            onKey: handleKey,
            draw: { context, metrics in
                draw(&context, metrics, choice: choice, movable: mustCapture && choice == nil ? movable : [])
            },
            overlay: pieces)
            .frame(width: cell * CGFloat(geometry.side), height: cell * CGFloat(geometry.side))
            .onChange(of: state.position) {
                withAnimation(motion) {
                    tracker.reconcile(to: state.position)
                    clear()
                }
            }
    }

    // MARK: Desenho

    private func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics, choice: Choice?, movable: Set<Int>) {
        for point in metrics.size.points {
            let rect = metrics.rect(point)
            guard let square = square(at: point) else {
                context.fill(Path(rect), with: .color(DamasStyle.lightSquare))
                continue
            }
            context.fill(Path(rect), with: .color(DamasStyle.darkSquare))
            if state.lastRoute.contains(square) {
                context.fill(Path(rect), with: .color(Theme.glow.opacity(0.35)))
            }
            if square == choice?.current { context.fill(Path(rect), with: .color(Theme.selection.opacity(0.65))) }
            context.draw(
                Text("\(square + 1)").font(.system(size: max(10, metrics.cell * 0.14), weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.6)),
                at: CGPoint(x: rect.minX + metrics.cell * 0.06, y: rect.minY + metrics.cell * 0.04), anchor: .topLeading)
        }
        drawLastMove(&context, metrics)
        // Com captura obrigatória, mostra quais peças podem jogar.
        for square in movable {
            let width = metrics.cell * 0.06
            context.stroke(
                Path(ellipseIn: metrics.rect(point(of: square)).insetBy(dx: width / 2, dy: width / 2)),
                with: .color(DamasStyle.marker), lineWidth: width)
        }
        for square in choice?.targets ?? [] {
            let inset = metrics.cell * 0.36
            context.fill(Path(ellipseIn: metrics.rect(point(of: square)).insetBy(dx: inset, dy: inset)),
                         with: .color(DamasStyle.marker))
        }
    }

    private func drawLastMove(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        guard let move = state.lastMove, move.isCapture else { return }
        var line = Path()
        line.addLines(state.lastRoute.map { metrics.center(point(of: $0)) })
        context.stroke(line, with: .color(DamasStyle.marker.opacity(0.7)), style: StrokeStyle(
            lineWidth: metrics.cell * 0.06, lineCap: .round, lineJoin: .round))
        for square in move.capturedSquares {
            let rect = metrics.rect(point(of: square)).insetBy(dx: metrics.cell * 0.36, dy: metrics.cell * 0.36)
            var cross = Path()
            cross.move(to: CGPoint(x: rect.minX, y: rect.minY))
            cross.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            cross.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            cross.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            context.stroke(cross, with: .color(DamasStyle.marker), style: StrokeStyle(
                lineWidth: metrics.cell * 0.06, lineCap: .round))
        }
    }

    private func pieces(_ metrics: GridMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(tracker.tokens) { token in
                let isChosen = choice?.from == token.square
                let lifted = isChosen ? drag.flatMap { $0.isLifted ? $0.location : nil } : nil
                let square = isChosen ? choice?.current ?? token.square : token.square
                DamasPieceView(piece: token.piece)
                    .equatable()
                    .frame(width: metrics.cell * 0.86, height: metrics.cell * 0.86)
                    .scaleEffect(lifted == nil ? 1 : 1.12)
                    .position(lifted ?? metrics.center(point(of: square)))
                    .zIndex(lifted != nil ? 3 : tracker.moved == token.id ? 2 : 1)
                    .transition(.opacity)
            }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
    }

    // MARK: Gestos e teclas

    private func handlePointer(_ event: GridPointerEvent) {
        guard event.button == .primary else { return }
        switch event.phase {
        case .began:
            guard let square = event.cell.flatMap(square(at:)) else { return withAnimation(motion) { clear() } }
            let wasSelected = choice?.current == square
            if touch(square) {
                drag = Drag(start: event.location, location: event.location, wasSelected: wasSelected)
            }
        case .moved:
            guard var drag else { return }
            drag.location = event.location
            if hypot(event.location.x - drag.start.x, event.location.y - drag.start.y) > 4 { drag.isLifted = true }
            self.drag = drag
        case .ended:
            guard let drag else { return }
            withAnimation(motion) {
                self.drag = nil
                if !drag.isLifted {
                    if drag.wasSelected { choice = nil }
                } else if let square = event.cell.flatMap(square(at:)) {
                    go(to: square)
                }
            }
        }
    }

    private func handleKey(_ cursor: GridPoint, _ press: KeyPress) -> Bool {
        let isSpace = press.key == .space
        guard press.phase == .down else { return isSpace }
        if press.key == .escape {
            guard choice != nil else { return false }
            withAnimation(motion) { clear() }
            return true
        }
        guard isSpace else { return false }
        guard let square = square(at: cursor) else { return true }
        let wasSelected = choice?.current == square
        if touch(square), wasSelected { withAnimation(motion) { clear() } }
        return true
    }

    /// Clique ou Espaço numa casa. Devolve `true` se a peça dela está escolhida.
    private func touch(_ square: Int) -> Bool {
        if let choice {
            if choice.current == square { return true }
            if choice.targets.contains(square) {
                withAnimation(motion) { go(to: square) }
                return false
            }
        }
        let routes = canPlay ? state.legalMoves.filter { $0.from == square }.flatMap { move in
            state.position.routes(of: move).map { Choice.Route(move: move, stops: $0) }
        } : []
        withAnimation(motion) { choice = routes.isEmpty ? nil : Choice(from: square, routes: routes) }
        return !routes.isEmpty
    }

    private func go(to square: Int) {
        switch choice?.going(to: square) {
        case .play(let move):
            session.play(move)
            if let position = session.state?.position { tracker.reconcile(to: position) }
            clear()
        case .advance(let next): choice = next
        case nil, .some(.none): break
        }
    }

    private func clear() {
        choice = nil
        drag = nil
    }

    // MARK: Orientação

    private func square(at point: GridPoint) -> Int? {
        geometry.square(at: isBlackAtBottom ? turned(point) : point)
    }

    private func point(of square: Int) -> GridPoint {
        isBlackAtBottom ? turned(geometry.point(of: square)) : geometry.point(of: square)
    }

    private func turned(_ p: GridPoint) -> GridPoint { GridPoint(geometry.side - 1 - p.row, geometry.side - 1 - p.column) }

    private func label(for point: GridPoint, choice: Choice?, movable: Set<Int>) -> String {
        guard let square = square(at: point) else { return "casa clara" }
        var parts = ["\(square + 1)"]
        if let piece = state.position.piece(at: square) {
            parts.append("\(piece.isKing ? "dama" : "pedra") \(piece.color == .white ? "branca" : "preta")")
        } else {
            parts.append("vazia")
        }
        if choice?.current == square { parts.append("selecionada") }
        if choice?.targets.contains(square) == true { parts.append("destino possível") }
        if movable.contains(square) { parts.append("pode capturar") }
        return parts.joined(separator: ", ")
    }
}
