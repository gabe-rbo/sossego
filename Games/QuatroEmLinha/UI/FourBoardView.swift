import QuatroEmLinhaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Coluna sob o ponteiro. Só a sombra da peça lê, então mover o mouse não redesenha o quadro.
@MainActor @Observable private final class FourHover {
    var column: Int?
}

/// Uma peça do quadro com um número próprio, para ela descer junto com a coluna em vez de sumir e reaparecer.
struct FourStone: Identifiable {
    let id: Int
    let color: FourColor
    let column: Int
    /// Contada de baixo.
    var height: Int
}

/// Refaz a partida pelas regras para saber qual peça é qual.
func fourStones(_ match: Match<QuatroEmLinhaRules>?) -> [FourStone] {
    guard let match else { return [] }
    var columns = Array(repeating: [FourStone](), count: match.initialState.position.columns)
    var color = match.initialState.position.colorToMove
    for (index, entry) in match.entries.prefix(match.cursor).enumerated() {
        switch entry.move {
        case .drop(let column):
            columns[column].append(FourStone(id: index, color: color, column: column, height: columns[column].count))
        case .pop(let column):
            columns[column].removeFirst()
            for index in columns[column].indices { columns[column][index].height -= 1 }
        }
        color = color.opposite
    }
    return columns.flatMap(\.self)
}

struct FourBoardView: View {
    let state: FourState
    let session: GameSession<QuatroEmLinhaRules>
    let cell: CGFloat

    /// Até onde a partida tinha ido no desenho anterior. Só uma jogada nova cai do alto; refazer e abrir não.
    @State private var seenMoves: Int
    @State private var hover = FourHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: FourState, session: GameSession<QuatroEmLinhaRules>, cell: CGFloat) {
        self.state = state
        self.session = session
        self.cell = cell
        _seenMoves = State(initialValue: session.match?.cursor ?? 0)
    }

    private var position: FourPosition { state.position }
    private var canPlay: Bool {
        state.ending == nil && session.acceptsInput && position.colorToMove.seat != state.computerSeat
    }

    /// Quanto a placa passa das casas, e a altura do pé com os números.
    static func margin(_ cell: CGFloat) -> CGFloat { (cell * 0.16).rounded() }
    static func foot(_ cell: CGFloat) -> CGFloat { max(20, cell * 0.38).rounded() }
    /// A fileira de botões para tirar peças, quando a regra vale.
    static let popStrip: CGFloat = 34

    var body: some View {
        let width = cell * CGFloat(position.columns), height = cell * CGFloat(position.rows)
        let margin = Self.margin(cell)
        let moves = session.match?.cursor ?? 0
        VStack(spacing: 0) {
            GridBoard(
                size: position.size,
                maximumCell: cell,
                label: label,
                onPointer: { event in
                    guard event.phase == .began, let column = event.cell?.column else { return }
                    play(event.button == .primary ? .drop(column) : .pop(column))
                },
                onKey: handle,
                draw: { context, metrics in
                    context.fill(Path(CGRect(origin: .zero, size: metrics.boardSize)), with: .color(FourStyle.hole))
                },
                overlay: { metrics in pieces(metrics, animates: moves > seenMoves && !reduceMotion) })
                .roundCursor(size: 0.88)
                .frame(width: width, height: height)
                .onContinuousHover { phase in
                    guard case .active(let location) = phase else { return hover.column = nil }
                    let column = Int(location.x / cell)
                    let inside = (0..<position.columns).contains(column) ? column : nil
                    if hover.column != inside { hover.column = inside }
                }
                .padding([.horizontal, .top], margin)
            foot(width: width)
        }
        // A placa fica na frente das peças, e a cruz do teclado passa pelos furos.
        .background { RoundedRectangle(cornerRadius: cell * 0.18).fill(FourStyle.rack) }
        .onChange(of: moves) { seenMoves = moves }
    }

    // MARK: Jogar

    private func play(_ move: FourMove) {
        guard canPlay, position.isLegal(move) else { return }
        session.play(move)
    }

    private func handle(_ point: GridPoint, _ press: KeyPress) -> Bool {
        if let digit = Int(press.characters), (1...position.columns).contains(digit) {
            if press.phase == .down { play(.drop(digit - 1)) }
            return true
        }
        if press.key == .space {
            if press.phase == .down { play(.drop(point.column)) }
            return true
        }
        if position.allowsPop, press.characters.lowercased() == "t" {
            if press.phase == .down { play(.pop(point.column)) }
            return true
        }
        return false
    }

    // MARK: Desenho

    private func pieces(_ metrics: GridMetrics, animates: Bool) -> some View {
        let line = position.linePoints
        return ZStack(alignment: .topLeading) {
            ForEach(fourStones(session.match)) { stone in
                let row = position.rows - 1 - stone.height
                let point = GridPoint(row, stone.column)
                let mark: FourFallingPiece.Mark? = line.contains(point) ? .line
                    : line.isEmpty ? (state.lastPoint == point ? .last : nil) : .faded
                FourFallingPiece(
                    color: stone.color, fall: animates ? CGFloat(row + 1) * metrics.cell : 0, mark: mark)
                    .frame(width: metrics.cell, height: metrics.cell)
                    .position(metrics.center(point))
                    .animation(reduceMotion ? nil : .easeIn(duration: 0.18), value: row)
            }
            Canvas { context, size in
                FourStyle.drawRack(&context, size: metrics.size, cell: metrics.cell,
                                   rect: CGRect(origin: .zero, size: size).insetBy(dx: -metrics.cell, dy: -metrics.cell),
                                   origin: .zero)
            }
            if canPlay { FourShadow(hover: hover, position: position, metrics: metrics) }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
        .clipped()
    }

    /// O pé do quadro: o número de cada coluna e, se a regra vale, o botão de tirar a peça de baixo.
    private func foot(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<position.columns, id: \.self) { column in
                    Text("\(column + 1)")
                        .font(.system(size: max(11, cell * 0.2), weight: .semibold, design: .rounded))
                        .foregroundStyle(FourStyle.label)
                        .frame(width: cell)
                }
            }
            .frame(height: Self.foot(cell))
            .accessibilityHidden(true)
            if position.allowsPop {
                HStack(spacing: 0) {
                    ForEach(0..<position.columns, id: \.self) { column in
                        let canPop = canPlay && position.isLegal(.pop(column))
                        Button { play(.pop(column)) } label: {
                            Image(systemName: "arrow.down").frame(width: min(30, cell * 0.5))
                        }
                        .controlSize(.small)
                        .focusable(false)
                        .disabled(!canPop)
                        .opacity(canPop ? 1 : 0.35)
                        .help("Tirar a sua peça de baixo da coluna \(column + 1)")
                        .accessibilityLabel("Tirar a peça de baixo da coluna \(column + 1)")
                        .frame(width: cell)
                    }
                }
                .frame(height: Self.popStrip, alignment: .top)
            }
        }
        .frame(width: width)
    }

    private func label(for point: GridPoint) -> String {
        var parts = ["Coluna \(point.column + 1), altura \(position.rows - point.row)"]
        switch position.color(at: point) {
        case .green: parts.append("peça verde")
        case .orange: parts.append("peça laranja")
        case nil: parts.append("vazia")
        }
        if state.lastPoint == point { parts.append("última jogada") }
        if position.linePoints.contains(point) { parts.append("na linha") }
        if canPlay, position.isLegal(.drop(point.column)),
           position.height(of: point.column) == position.rows - 1 - point.row {
            parts.append("a peça cai aqui")
        }
        return parts.joined(separator: ", ")
    }
}

/// Mostra onde a peça vai parar.
private struct FourShadow: View {
    let hover: FourHover
    let position: FourPosition
    let metrics: GridMetrics

    var body: some View {
        if let column = hover.column, position.isLegal(.drop(column)) {
            let row = position.rows - 1 - position.height(of: column)
            FourPieceView(color: position.colorToMove)
                .opacity(0.42)
                .frame(width: metrics.cell * 0.8, height: metrics.cell * 0.8)
                .position(metrics.center(GridPoint(row, column)))
        }
    }
}

/// Uma peça que, ao aparecer, cai do alto do quadro.
private struct FourFallingPiece: View {
    enum Mark { case last, line, faded }

    let color: FourColor
    let mark: Mark?
    private let fall: CGFloat
    @State private var offset: CGFloat

    init(color: FourColor, fall: CGFloat, mark: Mark?) {
        self.color = color
        self.fall = fall
        self.mark = mark
        _offset = State(initialValue: -fall)
    }

    var body: some View {
        FourPieceView(color: color)
            .opacity(mark == .faded ? 0.4 : 1)
            .overlay {
                if mark == .last || mark == .line {
                    GeometryReader { proxy in
                        let cell = proxy.size.width
                        Circle().inset(by: cell * 0.1)
                            .strokeBorder(FourStyle.mark, lineWidth: max(2, cell * (mark == .line ? 0.07 : 0.04)))
                    }
                }
            }
            .offset(y: offset)
            .onAppear {
                guard offset != 0 else { return }
                // Queda acelerada: o tempo cresce com a raiz da altura.
                withAnimation(.timingCurve(0.45, 0, 0.9, 0.7, duration: 0.03 * Double(fall).squareRoot())) { offset = 0 }
            }
    }
}
