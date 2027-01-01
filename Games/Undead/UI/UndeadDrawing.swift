import SuiteCore
import SuiteUI
import SwiftUI
import UndeadRules

/// Onde ficam as casas e as pistas em volta delas.
struct UndeadLayout {
    let size: GridSize
    let cell: CGFloat
    let margin: CGFloat

    init(size: GridSize, fitting space: CGSize, maximumCell: CGFloat = GridMetrics.largestCell) {
        self.size = size
        // A margem das pistas mede sete décimos de casa de cada lado.
        let side = min(space.width / (CGFloat(size.columns) + 1.4), space.height / (CGFloat(size.rows) + 1.4))
        cell = max(1, min(maximumCell, side).rounded(.down))
        margin = (cell * 0.7).rounded(.down)
    }

    var field: CGSize { CGSize(width: cell * CGFloat(size.columns), height: cell * CGFloat(size.rows)) }
    var whole: CGSize { CGSize(width: field.width + margin * 2, height: field.height + margin * 2) }

    func rect(_ index: Int) -> CGRect {
        let point = size.point(index)
        return CGRect(x: margin + CGFloat(point.column) * cell, y: margin + CGFloat(point.row) * cell, width: cell, height: cell)
    }

    func rect(ofClue clue: Int) -> CGRect {
        let (point, direction) = UndeadBoard.entry(ofClue: clue, size), near = rect(size.index(point))
        return switch direction {
        case .down: CGRect(x: near.minX, y: 0, width: cell, height: margin)
        case .up: CGRect(x: near.minX, y: near.maxY, width: cell, height: margin)
        case .right: CGRect(x: 0, y: near.minY, width: margin, height: cell)
        case .left: CGRect(x: near.maxX, y: near.minY, width: margin, height: cell)
        }
    }

    /// O ponto da borda do tabuleiro junto de uma pista.
    func gate(ofClue clue: Int) -> CGPoint {
        let (point, direction) = UndeadBoard.entry(ofClue: clue, size), near = rect(size.index(point))
        return CGPoint(x: near.midX - CGFloat(direction.columnDelta) * cell / 2, y: near.midY - CGFloat(direction.rowDelta) * cell / 2)
    }
}

/// Três silhuetas bem diferentes, para não dependerem da cor nem do tamanho.
enum MonsterArt {
    private static let ghost = Color(light: 0xE4EAF6, dark: 0xD5DEEF)
    private static let ghostEdge = Color(light: 0x6D7FA3, dark: 0x8294B8)
    private static let cape = Color(light: 0xB33A4A, dark: 0xC24A59)
    private static let skin = Color(light: 0xF3E3DA, dark: 0xEBD9CF)
    private static let hair = Color(light: 0x2B2A33, dark: 0x14131A)
    private static let zombie = Color(light: 0x8DB573, dark: 0x86AD6C)
    private static let zombieEdge = Color(light: 0x4F7139, dark: 0x3C5A2A)
    private static let dark = Color(light: 0x23262C, dark: 0x1A1C21)
    private static let white = Color(light: 0xFFFFFF, dark: 0xFFFFFF)

    /// Desenha em um quadrado de lado `size` com centro em `center`.
    static func draw(_ monster: UndeadMonster, at center: CGPoint, size: CGFloat, _ context: inout GraphicsContext) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + (x - 0.5) * size, y: center.y + (y - 0.5) * size) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(origin: at(x, y), size: CGSize(width: w * size, height: h * size)) }
        func shape(_ points: [(CGFloat, CGFloat)]) -> Path {
            Path { path in
                path.addLines(points.map { at($0.0, $0.1) })
                path.closeSubpath()
            }
        }
        let thin = max(1, size * 0.045)

        switch monster {
        case .ghost:
            // Lençol de cabeça redonda e barra ondulada.
            let body = Path { path in
                path.move(to: at(0.14, 0.92))
                path.addLine(to: at(0.14, 0.46))
                path.addCurve(to: at(0.86, 0.46), control1: at(0.14, -0.04), control2: at(0.86, -0.04))
                path.addLine(to: at(0.86, 0.92))
                path.addQuadCurve(to: at(0.62, 0.92), control: at(0.74, 0.72))
                path.addQuadCurve(to: at(0.38, 0.92), control: at(0.50, 1.10))
                path.addQuadCurve(to: at(0.14, 0.92), control: at(0.26, 0.72))
                path.closeSubpath()
            }
            context.fill(body, with: .color(ghost))
            context.stroke(body, with: .color(ghostEdge), style: StrokeStyle(lineWidth: thin * 1.3, lineJoin: .round))
            for x in [0.29, 0.56] as [CGFloat] { context.fill(Path(ellipseIn: box(x, 0.30, 0.15, 0.20)), with: .color(dark)) }
            context.fill(Path(ellipseIn: box(0.43, 0.57, 0.14, 0.13)), with: .color(dark))

        case .vampire:
            // Gola alta em ponta, cabelo em bico e presas.
            context.fill(shape([(0.02, 0.30), (0.30, 0.62), (0.70, 0.62), (0.98, 0.30), (0.90, 0.96), (0.10, 0.96)]), with: .color(cape))
            let face = Path(ellipseIn: box(0.22, 0.08, 0.56, 0.74))
            context.fill(face, with: .color(skin))
            var inner = context
            inner.clip(to: face)
            inner.fill(shape([(0.1, 0), (0.9, 0), (0.9, 0.40), (0.78, 0.40), (0.68, 0.24), (0.50, 0.38), (0.32, 0.24), (0.22, 0.40), (0.1, 0.40)]), with: .color(hair))
            context.stroke(face, with: .color(hair), lineWidth: thin)
            for x in [0.34, 0.57] as [CGFloat] { context.fill(Path(ellipseIn: box(x, 0.42, 0.09, 0.10)), with: .color(dark)) }
            context.stroke(Path { $0.addLines([at(0.36, 0.61), at(0.64, 0.61)]) }, with: .color(dark), style: StrokeStyle(lineWidth: thin, lineCap: .round))
            for x in [0.39, 0.54] as [CGFloat] {
                let fang = shape([(x, 0.61), (x + 0.07, 0.61), (x + 0.035, 0.73)])
                context.fill(fang, with: .color(white))
                context.stroke(fang, with: .color(dark), lineWidth: thin * 0.5)
            }

        case .zombie:
            // Cabeça quadrada, olhos desiguais e uma costura.
            let head = Path(roundedRect: box(0.14, 0.10, 0.72, 0.80), cornerRadius: size * 0.12)
            context.fill(head, with: .color(zombie))
            var inner = context
            inner.clip(to: head)
            inner.fill(shape([(0.1, 0), (0.9, 0), (0.9, 0.24), (0.78, 0.30), (0.66, 0.22), (0.54, 0.31), (0.42, 0.22), (0.30, 0.30), (0.1, 0.22)]), with: .color(zombieEdge))
            context.stroke(head, with: .color(zombieEdge), lineWidth: thin * 1.3)
            context.fill(Path(ellipseIn: box(0.23, 0.36, 0.24, 0.24)), with: .color(white))
            context.fill(Path(ellipseIn: box(0.31, 0.44, 0.09, 0.09)), with: .color(dark))
            context.fill(Path(ellipseIn: box(0.57, 0.41, 0.16, 0.16)), with: .color(white))
            context.fill(Path(ellipseIn: box(0.62, 0.46, 0.07, 0.07)), with: .color(dark))
            let seam = Path { path in
                path.addLines([at(0.28, 0.75), at(0.72, 0.72)])
                for x in [0.37, 0.50, 0.63] as [CGFloat] { path.addLines([at(x, 0.67), at(x, 0.81)]) }
            }
            context.stroke(seam, with: .color(dark), style: StrokeStyle(lineWidth: thin, lineCap: .round))
        }
    }
}

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct UndeadPainter {
    let state: UndeadState
    let analysis: UndeadAnalysis
    let layout: UndeadLayout
    var hint: UndeadHint?
    /// A pista cujo olhar aparece desenhado.
    var traced: Int?

    private static let glass = Color(light: 0x5E8CA8, dark: 0x9CC7E0)
    private static let glassBack = Color(light: 0xDDE9EF, dark: 0x34434D)

    private var board: UndeadBoard { state.board }
    private var cell: CGFloat { layout.cell }

    func draw(_ context: inout GraphicsContext) {
        let frame = CGRect(x: layout.margin, y: layout.margin, width: layout.field.width, height: layout.field.height)
        let corner = cell * 0.12, outline = Path(roundedRect: frame, cornerRadius: corner)
        var inner = context
        inner.clip(to: outline)
        inner.fill(Path(frame), with: .color(Theme.cell))
        for index in board.mirrors.indices where board.mirrors[index] != nil { inner.fill(Path(layout.rect(index)), with: .color(Self.glassBack)) }

        var lines = Path()
        for column in 1..<max(2, board.size.columns) where column < board.size.columns {
            let x = frame.minX + CGFloat(column) * cell
            lines.addLines([CGPoint(x: x, y: frame.minY), CGPoint(x: x, y: frame.maxY)])
        }
        for row in 1..<max(2, board.size.rows) where row < board.size.rows {
            let y = frame.minY + CGFloat(row) * cell
            lines.addLines([CGPoint(x: frame.minX, y: y), CGPoint(x: frame.maxX, y: y)])
        }
        inner.stroke(lines, with: .color(Theme.line), lineWidth: 1)
        context.stroke(outline, with: .color(Theme.ink.opacity(0.55)), lineWidth: 2)

        // O olhar passa por baixo dos monstros e dos espelhos.
        let shown = hint.map(\.clues) ?? traced.map { [$0] } ?? []
        if let clue = shown.first, let line = analysis.sightlines.first(where: { $0.clues.contains(clue) }) {
            // Com as duas pontas em jogo, não há um começo: o traço é igual do princípio ao fim.
            sight(line, from: clue, isBothWays: shown.count > 1, &context)
        }

        let changes = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.cell, $0.mark) })
        for index in board.mirrors.indices {
            let rect = layout.rect(index)
            if let mirror = board.mirrors[index] { self.mirror(mirror, rect, &context); continue }
            // A dica mostra a casa como vai ficar; o que ela manda apagar continua à vista.
            let change = changes[index]
            occupants(change == nil || change == .empty ? state.marks[index] : change!, rect, &context)
            if change != nil {
                context.stroke(
                    Path(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerRadius: corner),
                    with: .color(hint?.reason == .mistake ? Theme.error : Theme.selection), lineWidth: max(2, cell * 0.06))
            }
        }
        for clue in board.clues.indices { number(clue, isShown: shown.contains(clue), &context) }
    }

    // MARK: Partes

    /// Cheio antes do primeiro espelho, onde se veem vampiros; pontilhado depois dele, onde se veem fantasmas.
    private func sight(_ line: UndeadSightline, from clue: Int, isBothWays: Bool, _ context: inout GraphicsContext) {
        let isForward = line.clues[0] == clue
        let path = isForward ? line.path : line.path.reversed(), end = isForward ? line.clues[1] : line.clues[0]
        let turn = path.firstIndex { board.mirrors[$0] != nil } ?? path.count
        func center(_ index: Int) -> CGPoint { CGPoint(x: layout.rect(index).midX, y: layout.rect(index).midY) }
        let points = [layout.gate(ofClue: clue)] + path.map(center) + [layout.gate(ofClue: end)]
        let width = max(3, cell * 0.09), split = min(turn + 1, points.count - 1)
        let direct = Path { $0.addLines(Array(points[...split])) }, reflected = Path { $0.addLines(Array(points[split...])) }
        let solid = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        context.stroke(direct, with: .color(Theme.selection), style: solid)
        if split < points.count - 1 {
            context.stroke(
                reflected, with: .color(Theme.selection),
                style: isBothWays ? solid : StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: [0.1, width * 2]))
        }
    }

    private func mirror(_ mirror: UndeadMirror, _ rect: CGRect, _ context: inout GraphicsContext) {
        let inset = rect.insetBy(dx: cell * 0.16, dy: cell * 0.16)
        let ends = mirror == .risingRight
            ? [CGPoint(x: inset.minX, y: inset.maxY), CGPoint(x: inset.maxX, y: inset.minY)]
            : [CGPoint(x: inset.minX, y: inset.minY), CGPoint(x: inset.maxX, y: inset.maxY)]
        let line = Path { $0.addLines(ends) }
        context.stroke(line, with: .color(Self.glass), style: StrokeStyle(lineWidth: max(4, cell * 0.13), lineCap: .round))
        context.stroke(line, with: .color(Theme.cell), style: StrokeStyle(lineWidth: max(1, cell * 0.035), lineCap: .round))
    }

    private func occupants(_ mark: UndeadMark, _ rect: CGRect, _ context: inout GraphicsContext) {
        if let monster = mark.monster {
            // Um fundo da cor da casa separa o monstro do traço do olhar.
            context.fill(Path(ellipseIn: rect.insetBy(dx: cell * 0.08, dy: cell * 0.08)), with: .color(Theme.cell))
            MonsterArt.draw(monster, at: CGPoint(x: rect.midX, y: rect.midY), size: cell * 0.70, &context)
        } else if mark != .empty {
            // Dois pequenos, lado a lado sobre uma etiqueta: um dos dois mora aqui.
            let plate = CGRect(x: rect.midX - cell * 0.42, y: rect.midY - cell * 0.24, width: cell * 0.84, height: cell * 0.48)
            context.fill(Path(roundedRect: plate, cornerRadius: cell * 0.12), with: .color(Theme.cell))
            context.stroke(Path(roundedRect: plate, cornerRadius: cell * 0.12), with: .color(Theme.line), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            for (place, monster) in mark.monsters.enumerated() {
                MonsterArt.draw(monster, at: CGPoint(x: rect.midX + (place == 0 ? -0.2 : 0.2) * cell, y: rect.midY), size: cell * 0.36, &context)
            }
        }
    }

    private func number(_ clue: Int, isShown: Bool, _ context: inout GraphicsContext) {
        let rect = layout.rect(ofClue: clue), status = analysis.clues[clue], center = CGPoint(x: rect.midX, y: rect.midY)
        if isShown {
            let radius = min(layout.margin * 0.46, cell * 0.36)
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Theme.selection), lineWidth: max(2, cell * 0.05))
        }
        // O sublinhado avisa do erro sem depender da cor.
        context.draw(
            Text(verbatim: "\(board.clues[clue])")
                .font(.system(size: max(11, cell * 0.36), weight: status == .satisfied ? .medium : .semibold, design: .rounded))
                .underline(status.isViolated)
                .foregroundStyle(status.isViolated ? Theme.error : status == .satisfied ? Theme.faintInk : Theme.ink),
            at: center)
    }
}

/// Um tabuleiro pequeno, quase completo.
struct UndeadArtwork: View {
    private static let state: UndeadState = {
        let board = UndeadBoard(rows: ["./.", "..."], clues: [1, 1, 2, 2, 2, 2, 0, 1, 2, 0], totals: [2, 2, 1])!
        let marks: [UndeadMonster?] = [.ghost, nil, .vampire, .zombie, nil, nil]
        return UndeadState(board: board, marks: marks.map { $0.map { UndeadMark($0) } ?? .empty })!
    }()

    private static let analysis = UndeadAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let layout = UndeadLayout(
                size: Self.state.board.size, fitting: CGSize(width: proxy.size.width * 0.94, height: proxy.size.height * 0.94))
            let painter = UndeadPainter(state: Self.state, analysis: Self.analysis, layout: layout, traced: 1)
            Canvas { context, _ in painter.draw(&context) }
                .frame(width: layout.whole.width, height: layout.whole.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
