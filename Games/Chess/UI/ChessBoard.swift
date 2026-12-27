import ChessRules
import SuiteCore
import SuiteUI
import SwiftUI

struct ChessBoard: View {
    let state: ChessState
    let session: GameSession<ChessRules>
    let isBlackAtBottom: Bool
    /// Lado de uma casa.
    let cell: CGFloat

    @State private var tracker: ChessPieceTracker
    @State private var selection: Selection?
    @State private var drag: Drag?
    @State private var promotion: Promotion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Selection {
        let square: ChessSquare
        let moves: [ChessMove]

        func canReach(_ target: ChessSquare) -> Bool { moves.contains { $0.to == target } }
    }

    private struct Drag {
        let from: ChessSquare
        let start: CGPoint
        var location: CGPoint
        let wasSelected: Bool
        /// Só depois de o ponteiro andar um pouco; antes disso é um clique.
        var isLifted = false
    }

    private struct Promotion {
        let from: ChessSquare
        let to: ChessSquare
    }

    init(state: ChessState, session: GameSession<ChessRules>, isBlackAtBottom: Bool, cell: CGFloat) {
        self.state = state
        self.session = session
        self.isBlackAtBottom = isBlackAtBottom
        self.cell = cell
        _tracker = State(initialValue: ChessPieceTracker(state.position))
    }

    private var motion: Animation? { reduceMotion ? nil : Theme.motion }
    private var side: CGFloat { cell * 8 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            board
                .allowsHitTesting(promotion == nil)
            if let promotion {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: cancelPromotion)
                    .accessibilityHidden(true)
                promotionPanel(promotion)
            }
        }
        .frame(width: side, height: side)
        .onChange(of: state.position) {
            withAnimation(motion) {
                tracker.reconcile(to: state.position)
                clearChoice()
            }
        }
    }

    // MARK: Desenho

    private var board: some View {
        // Lidos aqui para o SwiftUI redesenhar quando mudarem.
        let selection = selection
        let lastMove = session.match?.lastMove?.move
        return GridBoard(
            size: GridSize(rows: 8, columns: 8),
            maximumCell: cell,
            label: { label(for: square(at: $0), selection: selection) },
            onPointer: handlePointer,
            onKey: handleKey,
            draw: { context, metrics in
                draw(&context, metrics, selection: selection, lastMove: lastMove)
            },
            overlay: pieces)
    }

    private func draw(
        _ context: inout GraphicsContext, _ metrics: GridMetrics, selection: Selection?, lastMove: ChessMove?
    ) {
        let position = state.position
        let checked = position.isInCheck ? position.kingSquare(of: position.sideToMove) : nil
        for point in metrics.size.points {
            let square = square(at: point)
            let rect = metrics.rect(point)
            let tile = Path(rect)
            context.fill(tile, with: .color(square.isLight ? ChessStyle.lightSquare : ChessStyle.darkSquare))
            if square == lastMove?.from || square == lastMove?.to {
                context.fill(tile, with: .color(Theme.glow.opacity(0.6)))
            }
            if square == selection?.square {
                context.fill(tile, with: .color(Theme.selection.opacity(0.45)))
            }
            if square == checked {
                context.fill(tile, with: .color(Theme.error.opacity(0.3)))
                let width = metrics.cell * 0.07
                context.stroke(
                    Path(ellipseIn: rect.insetBy(dx: width, dy: width)), with: .color(Theme.error), lineWidth: width)
            }
            drawCoordinates(&context, metrics, point, square)
        }
        // As quatro promoções vão à mesma casa, que leva uma marca só.
        for move in selection?.moves ?? [] where move.promotion == nil || move.promotion == .queen {
            let rect = metrics.rect(self.point(of: move.to))
            let shade = GraphicsContext.Shading.color(ChessStyle.marker.opacity(ChessStyle.markerOpacity))
            if position.captureSquare(of: move) == nil {
                context.fill(Path(ellipseIn: rect.insetBy(dx: metrics.cell * 0.36, dy: metrics.cell * 0.36)), with: shade)
            } else {
                let width = metrics.cell * 0.08
                context.stroke(Path(ellipseIn: rect.insetBy(dx: width / 2, dy: width / 2)), with: shade, lineWidth: width)
            }
        }
    }

    private func drawCoordinates(
        _ context: inout GraphicsContext, _ metrics: GridMetrics, _ point: GridPoint, _ square: ChessSquare
    ) {
        let rect = metrics.rect(point).insetBy(dx: metrics.cell * 0.06, dy: metrics.cell * 0.04)
        let font = Font.system(size: max(10, metrics.cell * 0.15), weight: .semibold, design: .rounded)
        let color = (square.isLight ? ChessStyle.marker : Color.white).opacity(0.55)
        let name = square.description
        func text(_ value: Substring) -> Text { Text(value).font(font).foregroundStyle(color) }
        if point.column == 0 {
            context.draw(text(name.suffix(1)), at: CGPoint(x: rect.minX, y: rect.minY), anchor: .topLeading)
        }
        if point.row == 7 {
            context.draw(text(name.prefix(1)), at: CGPoint(x: rect.maxX, y: rect.maxY), anchor: .bottomTrailing)
        }
    }

    private func pieces(_ metrics: GridMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(tracker.tokens) { token in
                let lifted = drag.flatMap { $0.isLifted && $0.from == token.square ? $0.location : nil }
                // Enquanto a promoção é escolhida, o peão já aparece no destino.
                let shown = promotion?.from == token.square ? promotion?.to ?? token.square : token.square
                ChessPieceView(token.piece)
                    .frame(width: metrics.cell * 0.92, height: metrics.cell * 0.92)
                    .scaleEffect(lifted == nil ? 1 : 1.15)
                    .shadow(color: .black.opacity(lifted == nil ? 0 : 0.3), radius: lifted == nil ? 0 : 5, y: 4)
                    .opacity(promotion?.to == token.square ? 0 : 1)
                    .position(lifted ?? metrics.center(point(of: shown)))
                    .zIndex(lifted != nil ? 3 : tracker.moved.contains(token.id) ? 2 : 1)
                    .transition(.opacity)
            }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
    }

    private func promotionPanel(_ promotion: Promotion) -> some View {
        let target = point(of: promotion.to)
        let button: CGFloat = 52
        let halfWidth = (4 * button + 3 * 8) / 2 + 6
        let x = min(max((CGFloat(target.column) + 0.5) * cell, halfWidth + 6), side - halfWidth - 6)
        let edge = CGFloat(target.row < 4 ? target.row + 1 : target.row) * cell
        let y = edge + (target.row < 4 ? 1 : -1) * (button / 2 + 6)
        let tray = RoundedRectangle(cornerRadius: 14, style: .continuous)
        // Opaca: as peças de baixo apareceriam através do vidro e se confundiriam com as opções.
        return HStack(spacing: 8) {
            ForEach([ChessPiece.Kind.queen, .rook, .bishop, .knight], id: \.self) { kind in
                Button {
                    promote(to: kind)
                } label: {
                    ChessPieceView(ChessPiece(kind, state.position.sideToMove))
                        .padding(5)
                        .frame(width: button, height: button)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Promover a \(kind.name)")
                .help("\(kind.name.capitalized) (\(kind.letter))")
            }
        }
        .padding(.horizontal, 6)
        .background(ChessStyle.lightSquare, in: tray)
        .overlay { tray.strokeBorder(.black.opacity(0.35), lineWidth: 1) }
        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
        .position(x: x, y: y)
    }

    // MARK: Gestos e teclas

    private func handlePointer(_ event: GridPointerEvent) {
        guard event.button == .primary else { return }
        switch event.phase {
        case .began:
            // Clicar fora do painel cancela a promoção.
            if promotion != nil { return cancelPromotion() }
            guard let cell = event.cell else { return }
            let square = square(at: cell)
            let wasSelected = selection?.square == square
            if choose(square) {
                drag = Drag(from: square, start: event.location, location: event.location, wasSelected: wasSelected)
            }
        case .moved:
            guard var drag else { return }
            drag.location = event.location
            if hypot(event.location.x - drag.start.x, event.location.y - drag.start.y) > 4 { drag.isLifted = true }
            self.drag = drag
        case .ended:
            guard let drag else { return }
            if !drag.isLifted {
                if drag.wasSelected { selection = nil }
                self.drag = nil
            } else if let target = event.cell.map(square(at:)), selection?.canReach(target) == true {
                move(from: drag.from, to: target)
            } else {
                tracker.raise(drag.from)
                withAnimation(motion) { self.drag = nil }
            }
        }
    }

    private func handleKey(_ cursor: GridPoint, _ press: KeyPress) -> Bool {
        let isSpace = press.key == .space
        // Segurar a tecla não pode ficar marcando e desmarcando.
        guard press.phase == .down else { return isSpace }
        if press.key == .escape {
            guard selection != nil || promotion != nil else { return false }
            withAnimation(motion) { clearChoice() }
            return true
        }
        if promotion != nil {
            let kinds: [ChessPiece.Kind] = [.queen, .rook, .bishop, .knight]
            let kind = isSpace || press.key == .return
                ? .queen : kinds.first { $0.letter.lowercased() == press.characters.lowercased() }
            guard let kind else { return false }
            promote(to: kind)
            return true
        }
        guard isSpace else { return false }
        let square = square(at: cursor)
        let wasSelected = selection?.square == square
        if choose(square), wasSelected { selection = nil }
        return true
    }

    // MARK: Jogar

    /// Clique ou Espaço numa casa: joga, se for um destino, ou muda a escolha.
    /// Devolve `true` se a casa tem uma peça que agora está escolhida.
    private func choose(_ square: ChessSquare) -> Bool {
        if let selection, selection.canReach(square) {
            move(from: selection.square, to: square)
            return false
        }
        let position = state.position
        guard session.acceptsInput, position.sideToMove.seat != state.computerSeat,
              position.piece(at: square)?.color == position.sideToMove
        else {
            selection = nil
            return false
        }
        selection = Selection(square: square, moves: state.legalMoves(from: square))
        return true
    }

    private func move(from: ChessSquare, to: ChessSquare) {
        if state.position.needsPromotion(from: from, to: to) {
            withAnimation(motion) {
                drag = nil
                promotion = Promotion(from: from, to: to)
            }
        } else {
            play(ChessMove(from: from, to: to))
        }
    }

    private func promote(to kind: ChessPiece.Kind) {
        guard let promotion else { return }
        play(ChessMove(from: promotion.from, to: promotion.to, promotion: kind))
    }

    /// Joga e atualiza as peças na mesma transação, para a peça arrastada seguir de onde foi solta.
    private func play(_ move: ChessMove) {
        withAnimation(motion) {
            session.play(move)
            if let position = session.state?.position { tracker.reconcile(to: position) }
            clearChoice()
        }
    }

    private func cancelPromotion() {
        withAnimation(motion) { promotion = nil }
    }

    private func clearChoice() {
        selection = nil
        drag = nil
        promotion = nil
    }

    // MARK: Orientação

    private func square(at point: GridPoint) -> ChessSquare {
        isBlackAtBottom
            ? ChessSquare(file: 7 - point.column, rank: point.row)
            : ChessSquare(file: point.column, rank: 7 - point.row)
    }

    private func point(of square: ChessSquare) -> GridPoint {
        isBlackAtBottom ? GridPoint(square.rank, 7 - square.file) : GridPoint(7 - square.rank, square.file)
    }

    private func label(for square: ChessSquare, selection: Selection?) -> String {
        let position = state.position
        var parts = [square.description]
        let piece = position.piece(at: square)
        let isFeminine = piece == nil || piece?.kind == .rook || piece?.kind == .queen
        if let piece {
            let color = piece.color == .white ? "branc" : "pret"
            parts.append("\(piece.kind.name) \(color)\(isFeminine ? "a" : "o")")
            if piece.kind == .king, piece.color == position.sideToMove, position.isInCheck { parts.append("em xeque") }
        } else {
            parts.append("vazia")
        }
        if selection?.square == square { parts.append(isFeminine ? "selecionada" : "selecionado") }
        if let move = selection?.moves.first(where: { $0.to == square }) {
            parts.append(position.captureSquare(of: move) == nil ? "destino possível" : "captura possível")
        }
        return parts.joined(separator: ", ")
    }
}
