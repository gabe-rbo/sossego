import ShogiRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro e as duas mãos, em uma grade só: a mão de cima na primeira coluna e a de baixo na última. Assim o mouse,
/// as setas e o VoiceOver funcionam igual em tudo.
struct ShogiBoard: View {
    static let size = GridSize(rows: 9, columns: 11)
    /// Altura dos números das colunas, acima do tabuleiro.
    static let header: CGFloat = 16

    let state: ShogiState
    let session: GameSession<ShogiRules>
    /// Quem está embaixo.
    let bottom: ShogiColor
    let cell: CGFloat

    @State private var tracker: ShogiTracker
    @State private var selection: Selection?
    @State private var drag: Drag?
    @State private var promotion: ShogiMove?
    @AppStorage(ShogiFace.key) private var face = ShogiFace.both
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Selection {
        let place: ShogiPlace
        let moves: [ShogiMove]
        /// Uma peça que não pode ser jogada agora, escolhida só para ver aonde vai.
        var reach: [ShogiSquare] = []
        var canLift = true

        func canReach(_ target: ShogiSquare) -> Bool { moves.contains { $0.to == target } }
    }

    private struct Drag {
        let from: ShogiPlace
        let start: CGPoint
        var location: CGPoint
        let wasSelected: Bool
        /// Só depois de o ponteiro andar um pouco; antes disso é um clique.
        var isLifted = false
    }

    init(state: ShogiState, session: GameSession<ShogiRules>, bottom: ShogiColor, cell: CGFloat) {
        self.state = state
        self.session = session
        self.bottom = bottom
        self.cell = cell
        _tracker = State(initialValue: ShogiTracker(state.position))
    }

    private var motion: Animation? { reduceMotion ? nil : Theme.motion }
    private var position: ShogiPosition { state.position }
    private var area: CGSize { CGSize(width: cell * CGFloat(Self.size.columns), height: cell * CGFloat(Self.size.rows)) }

    var body: some View {
        VStack(spacing: 0) {
            Canvas { context, _ in drawColumns(&context) }
                .frame(width: area.width, height: Self.header)
                .accessibilityHidden(true)
            table
        }
        .onChange(of: position) {
            withAnimation(motion) {
                tracker.reconcile(to: position)
                clear()
            }
        }
    }

    private var table: some View {
        ZStack(alignment: .topLeading) {
            board.allowsHitTesting(promotion == nil)
            if let promotion {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(motion) { clear() } }
                    .accessibilityHidden(true)
                promotionPanel(promotion)
            }
        }
        .frame(width: area.width, height: area.height)
    }

    // MARK: Lugares

    /// Onde uma peça aparece. As da mão se afastam um pouco do tabuleiro.
    private func center(of place: ShogiPlace, _ metrics: GridMetrics) -> CGPoint {
        var center = metrics.center(point(of: place))
        if case .hand(let color, _) = place { center.x += metrics.cell * (color == bottom ? 0.1 : -0.1) }
        return center
    }

    /// O que há em uma célula da grade: uma casa, um lugar da mão ou nada.
    private func place(at point: GridPoint) -> ShogiPlace? {
        switch point.column {
        case 0: ShogiKind.droppable.indices.contains(point.row) ? .hand(bottom.opposite, ShogiKind.droppable[point.row]) : nil
        case 10: ShogiKind.droppable.indices.contains(8 - point.row) ? .hand(bottom, ShogiKind.droppable[8 - point.row]) : nil
        default: .square(bottom == .black ? ShogiSquare(row: point.row, column: point.column - 1) : ShogiSquare(row: 8 - point.row, column: 9 - point.column))
        }
    }

    private func point(of place: ShogiPlace) -> GridPoint {
        switch place {
        case .square(let square): bottom == .black ? GridPoint(square.row, square.column + 1) : GridPoint(8 - square.row, 9 - square.column)
        case .hand(let color, let kind): color == bottom ? GridPoint(8 - kind.rawValue, 10) : GridPoint(kind.rawValue, 0)
        }
    }

    // MARK: Desenho

    private static func coordinate(_ text: String) -> Text {
        Text(text).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(Theme.faintInk)
    }

    private func drawColumns(_ context: inout GraphicsContext) {
        for column in 1...9 {
            let number = bottom == .black ? 10 - column : column
            context.draw(Self.coordinate("\(number)"), at: CGPoint(x: (CGFloat(column) + 0.5) * cell, y: Self.header / 2 - 1))
        }
    }

    private var board: some View {
        // Lidos aqui para o SwiftUI redesenhar quando mudarem.
        let selection = selection
        return GridBoard(
            size: Self.size,
            maximumCell: cell,
            label: { label(at: $0, selection: selection) },
            onPointer: handlePointer,
            onKey: handleKey,
            draw: { context, metrics in draw(&context, metrics, selection: selection) },
            overlay: pieces)
    }

    private func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics, selection: Selection?) {
        let cell = metrics.cell
        let wood = CGRect(x: cell, y: 0, width: 9 * cell, height: 9 * cell)
        context.fill(Path(wood), with: .color(ShogiStyle.board))

        // As mãos, com a de quem joga contornada.
        for color in ShogiColor.allCases {
            let isBottom = color == bottom
            let tray = CGRect(x: isBottom ? 10 * cell : 0, y: isBottom ? 2 * cell : 0, width: cell, height: 7 * cell)
                .insetBy(dx: cell * 0.1, dy: 0).offsetBy(dx: cell * (isBottom ? 0.1 : -0.1), dy: 0)
            let shape = Path(roundedRect: tray, cornerRadius: cell * 0.16)
            context.fill(shape, with: .color(ShogiStyle.tray))
            if state.ending == nil, position.side == color {
                context.stroke(Path(roundedRect: tray.insetBy(dx: 1.5, dy: 1.5), cornerRadius: cell * 0.15), with: .color(Theme.selection), lineWidth: 3)
            }
        }

        for row in 0..<9 {
            let letter = ShogiSquare(row: bottom == .black ? row : 8 - row, column: 0).name.suffix(1)
            context.draw(Self.coordinate(String(letter)), at: CGPoint(x: 10.1 * cell, y: (CGFloat(row) + 0.5) * cell))
        }

        func fill(_ place: ShogiPlace, _ color: Color) { context.fill(Path(metrics.rect(point(of: place))), with: .color(color)) }
        if let last = state.lastMove {
            if let from = last.from { fill(.square(from), Theme.glow.opacity(0.35)) }
            fill(.square(last.to), Theme.glow.opacity(0.6))
        }
        if let selection {
            if case .hand = selection.place {
                let middle = center(of: selection.place, metrics)
                context.fill(Path(roundedRect: CGRect(x: middle.x - cell * 0.4, y: middle.y - cell * 0.48, width: cell * 0.8, height: cell * 0.96), cornerRadius: cell * 0.14),
                             with: .color(Theme.selection.opacity(0.45)))
            } else {
                fill(selection.place, Theme.selection.opacity(0.45))
            }
        }

        var lines = Path()
        for index in 0...9 {
            let offset = CGFloat(index) * cell
            lines.move(to: CGPoint(x: wood.minX + offset, y: 0))
            lines.addLine(to: CGPoint(x: wood.minX + offset, y: wood.maxY))
            lines.move(to: CGPoint(x: wood.minX, y: offset))
            lines.addLine(to: CGPoint(x: wood.maxX, y: offset))
        }
        context.stroke(lines, with: .color(ShogiStyle.line), lineWidth: 1)
        context.stroke(Path(wood.insetBy(dx: 1, dy: 1)), with: .color(ShogiStyle.line), lineWidth: 2)
        // Os pontos marcam os campos de promoção.
        for (row, column) in [(3, 3), (3, 6), (6, 3), (6, 6)] {
            let center = CGPoint(x: wood.minX + CGFloat(column) * cell, y: CGFloat(row) * cell), radius = max(2, cell * 0.05)
            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(ShogiStyle.line))
        }

        if position.isInCheck {
            let rect = metrics.rect(point(of: .square(position.kingSquare(position.side))))
            context.fill(Path(rect), with: .color(Theme.error.opacity(0.35)))
            context.stroke(Path(rect.insetBy(dx: cell * 0.04, dy: cell * 0.04)), with: .color(Theme.error), lineWidth: cell * 0.07)
        }
    }

    /// Marcas por cima das peças: destinos e contagem das mãos.
    private func drawMarks(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let cell = metrics.cell
        let targets = promotion == nil ? Set(selection?.moves.map(\.to) ?? []) : []
        for square in targets {
            let rect = metrics.rect(point(of: .square(square)))
            if position.piece(at: square) == nil {
                context.fill(Path(ellipseIn: rect.insetBy(dx: cell * 0.37, dy: cell * 0.37)), with: .color(ShogiStyle.marker.opacity(0.5)))
            } else {
                let width = cell * 0.08
                context.stroke(Path(ellipseIn: rect.insetBy(dx: width, dy: width)), with: .color(ShogiStyle.marker.opacity(0.6)), lineWidth: width)
            }
        }
        for square in selection?.reach ?? [] {
            let rect = metrics.rect(point(of: .square(square))).insetBy(dx: cell * 0.34, dy: cell * 0.34)
            context.stroke(Path(ellipseIn: rect), with: .color(Theme.error), lineWidth: max(1.5, cell * 0.05))
        }
        for color in ShogiColor.allCases {
            for kind in ShogiKind.droppable where position.hand(color, kind) > 1 {
                let rect = metrics.rect(point(of: .hand(color, kind))), middle = center(of: .hand(color, kind), metrics)
                let size = max(11, cell * 0.24)
                // No canto ao lado da ponta, longe da letra.
                let y = color == bottom ? rect.minY : rect.maxY - size * 1.3
                let badge = CGRect(x: middle.x + cell * 0.4 - size * 1.5, y: y, width: size * 1.5, height: size * 1.3)
                context.fill(Path(roundedRect: badge, cornerRadius: size * 0.6), with: .color(ShogiStyle.ink))
                context.draw(Text("\(position.hand(color, kind))").font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(Color.white),
                             at: CGPoint(x: badge.midX, y: badge.midY))
            }
        }
    }

    private func pieces(_ metrics: GridMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            let raised = raisedToken
            ForEach(tracker.tokens) { token in
                let lifted = token.id == raised ? drag?.location : nil
                // Enquanto a promoção é escolhida, a peça já aparece no destino.
                let isWaiting = promotion.map { $0.from.map(ShogiPlace.square) == token.place } ?? false
                let shown = isWaiting ? .square(promotion!.to) : token.place
                ShogiPieceView(piece: token.piece, face: face, pointsUp: token.piece.color == bottom, smallest: token.isHeld ? 12 : 10.5)
                    .frame(width: metrics.cell * 0.94, height: metrics.cell * 0.94)
                    .scaleEffect(lifted != nil ? 1.12 : token.isHeld ? 0.88 : 1)
                    .shadow(color: .black.opacity(lifted == nil ? 0 : 0.3), radius: lifted == nil ? 0 : 5, y: 4)
                    .opacity(promotion.map { ShogiPlace.square($0.to) == token.place } == true ? 0 : 1)
                    .position(lifted ?? center(of: shown, metrics))
                    .zIndex(lifted != nil ? 3 : tracker.moved.contains(token.id) ? 2 : 1)
                    .transition(.opacity)
            }
            Canvas { context, _ in drawMarks(&context, metrics) }.zIndex(2.5)
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
        .accessibilityHidden(true)
    }

    /// Da mão, só uma das peças empilhadas segue o ponteiro.
    private var raisedToken: Int? {
        guard let drag, drag.isLifted else { return nil }
        return tracker.tokens.last { $0.place == drag.from }?.id
    }

    private func promotionPanel(_ move: ShogiMove) -> some View {
        let target = point(of: .square(move.to))
        let button: CGFloat = 60, halfWidth = button + 12
        let x = min(max((CGFloat(target.column) + 0.5) * cell, halfWidth + 4), area.width - halfWidth - 4)
        let edge = CGFloat(target.row < 5 ? target.row + 1 : target.row) * cell
        let y = edge + (target.row < 5 ? 1 : -1) * (button / 2 + 20)
        let piece = move.from.flatMap(position.piece(at:)) ?? ShogiPiece(.pawn, position.side)
        let tray = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 8) {
            ForEach([true, false], id: \.self) { promotes in
                Button { finish(promotes) } label: {
                    VStack(spacing: 2) {
                        ShogiPieceView(piece: ShogiPiece(promotes ? piece.kind.promoted ?? piece.kind : piece.kind, piece.color), face: face, pointsUp: piece.color == bottom)
                            .frame(width: 48, height: 48)
                        Text(promotes ? "Promover" : "Manter").font(.caption).foregroundStyle(ShogiStyle.ink)
                    }
                    .frame(width: button, height: button + 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(promotes ? "Promover (P ou Espaço)" : "Manter como está (M)")
            }
        }
        .padding(.horizontal, 6)
        .background(ShogiStyle.board, in: tray)
        .overlay { tray.strokeBorder(ShogiStyle.line, lineWidth: 1.5) }
        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
        .position(x: x, y: y)
    }

    // MARK: Gestos e teclas

    private func handlePointer(_ event: GridPointerEvent) {
        guard event.button == .primary else { return }
        switch event.phase {
        case .began:
            guard let place = event.cell.flatMap(place(at:)) else { return selection = nil }
            let wasSelected = selection?.place == place
            if choose(place) { drag = Drag(from: place, start: event.location, location: event.location, wasSelected: wasSelected) }
        case .moved:
            guard var drag else { return }
            drag.location = event.location
            if hypot(event.location.x - drag.start.x, event.location.y - drag.start.y) > 4, selection?.canLift == true { drag.isLifted = true }
            self.drag = drag
        case .ended:
            guard let drag else { return }
            if !drag.isLifted {
                if drag.wasSelected { selection = nil }
                self.drag = nil
            } else if case .square(let target) = event.cell.flatMap(place(at:)), selection?.canReach(target) == true {
                move(to: target)
            } else {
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
            withAnimation(motion) { clear() }
            return true
        }
        if promotion != nil {
            switch press.characters.lowercased() {
            case _ where isSpace || press.key == .return: finish(true)
            case "p": finish(true)
            case "m": finish(false)
            default: return false
            }
            return true
        }
        guard isSpace, let place = place(at: cursor) else { return isSpace }
        let wasSelected = selection?.place == place
        if choose(place), wasSelected { selection = nil }
        return true
    }

    // MARK: Jogar

    /// Clique ou Espaço em um lugar: joga, se for um destino, ou muda a escolha.
    /// Devolve `true` se ali há uma peça que agora está escolhida.
    private func choose(_ place: ShogiPlace) -> Bool {
        if case .square(let square) = place, selection?.canReach(square) == true {
            move(to: square)
            return false
        }
        selection = nil
        let owner: ShogiColor? = switch place {
        case .square(let square): position.piece(at: square)?.color
        case .hand(let color, let kind): position.hand(color, kind) > 0 ? color : nil
        }
        guard let owner, state.ending == nil else { return false }
        if session.acceptsInput, owner == position.side, owner.seat != state.computerSeat {
            let moves = state.legalMoves.filter {
                switch place {
                case .square(let square): $0.from == square
                case .hand(_, let kind): $0.drop == kind
                }
            }
            selection = Selection(place: place, moves: moves)
            return true
        }
        // Uma peça que não é de quem joga: só mostra aonde ela vai.
        guard case .square(let square) = place else { return false }
        selection = Selection(place: place, moves: [], reach: position.reach(from: square), canLift: false)
        return true
    }

    private func move(to target: ShogiSquare) {
        let choices = selection?.moves.filter { $0.to == target } ?? []
        guard let first = choices.first else { return }
        if choices.count > 1 {
            withAnimation(motion) {
                drag = nil
                promotion = first
            }
        } else {
            play(first)
        }
    }

    private func finish(_ promotes: Bool) {
        guard let promotion, let from = promotion.from else { return }
        play(ShogiMove(from: from, to: promotion.to, promotes: promotes))
    }

    /// Joga e atualiza as peças na mesma transação, para a peça arrastada seguir de onde foi solta.
    private func play(_ move: ShogiMove) {
        withAnimation(motion) {
            session.play(move)
            if let position = session.state?.position { tracker.reconcile(to: position) }
            clear()
        }
    }

    private func clear() {
        selection = nil
        drag = nil
        promotion = nil
    }

    // MARK: VoiceOver

    private func label(at point: GridPoint, selection: Selection?) -> String {
        guard let place = place(at: point) else { return "Fora do tabuleiro" }
        func owner(_ color: ShogiColor) -> String { color == bottom ? "de baixo" : "de cima" }
        switch place {
        case .hand(let color, let kind):
            let count = position.hand(color, kind)
            return "Mão \(owner(color)), \(kind.name): \(count == 0 ? "nenhuma peça" : "\(count)")" + (selection?.place == place ? ", na mão para pôr" : "")
        case .square(let square):
            var parts = [square.name]
            if let piece = position.piece(at: square) {
                parts.append("\(piece.kind.name) \(owner(piece.color))")
                if piece.kind == .king, piece.color == position.side, position.isInCheck { parts.append("em xeque") }
            } else {
                parts.append("vazia")
            }
            if selection?.place == place { parts.append("escolhida") }
            if selection?.canReach(square) == true { parts.append(position.piece(at: square) == nil ? "destino possível" : "captura possível") }
            return parts.joined(separator: ", ")
        }
    }
}
