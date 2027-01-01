import LudoRules
import SuiteCore
import SuiteUI
import SwiftUI

enum LudoSettings {
    static let autoRoll = "ludo-lancar-sozinho"
    static let autoMove = "ludo-mover-sozinho"
}

/// O tabuleiro e a barra do dado. Cuida do mouse, do teclado e do VoiceOver.
struct LudoTable: View {
    let state: LudoState
    let session: GameSession<LudoRules>

    @State private var stage: LudoStage
    @State private var hover: Int?
    /// A peça sob o cursor do teclado.
    @State private var cursor: Int?
    @FocusState private var isFocused: Bool
    @AppStorage(LudoSettings.autoRoll) private var rollsAlone = false
    @AppStorage(LudoSettings.autoMove) private var movesAlone = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let bar: CGFloat = 48

    init(state: LudoState, session: GameSession<LudoRules>) {
        self.state = state
        self.session = session
        _stage = State(initialValue: LudoStage(state, cursor: session.match?.cursor ?? 0))
    }

    private var players: Int { state.options.players }
    private var moves: Int { session.match?.cursor ?? 0 }

    /// Uma pessoa deste Mac pode agir agora.
    private var canAct: Bool {
        isEnabled && session.acceptsInput && state.winners.isEmpty && (state.options.isShared || state.turn.seat == state.viewer)
    }

    var body: some View {
        GeometryReader { proxy in
            let cell = max(10, min(GridMetrics.largestCell, min(proxy.size.width, proxy.size.height - Self.bar - 10) / CGFloat(LudoGeometry.side))).rounded(.down)
            let geometry = LudoGeometry(cell: cell, viewer: LudoBoard.arm(of: state.viewer, players: players), pieces: state.options.pieces)
            VStack(spacing: 10) {
                board(geometry)
                bar.frame(width: max(geometry.length, min(proxy.size.width, 460)), height: Self.bar)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear { isFocused = true }
        .onChange(of: moves) { old, new in
            cursor = nil
            stage.follow(state, cursor: new, animates: !reduceMotion)
            if new == old + 1 { playAlone(at: new) }
        }
    }

    // MARK: Jogar

    private func roll() {
        guard canAct, state.die == nil else { return }
        session.play(.roll)
        isFocused = true
    }

    private func advance(_ piece: Int) {
        guard canAct, state.movable.contains(piece) else { return }
        session.play(.advance(piece))
    }

    /// Só depois de uma jogada adiante: desfazer deixa a pessoa escolher com calma.
    private func playAlone(at place: Int) {
        guard canAct else { return }
        let options = state.movable
        let isRoll = state.die == nil
        guard isRoll ? rollsAlone : movesAlone && options.count == 1 else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(isRoll ? 750 : 600))
            guard moves == place, session.match?.cursor == place, canAct else { return }
            if isRoll { session.play(.roll) } else { session.play(.advance(options[0])) }
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard state.winners.isEmpty, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let options = state.movable
        switch press.key {
        case .space, .return:
            guard press.phase == .down else { return .handled }
            if state.die == nil { roll() } else if let cursor { advance(cursor) } else if canAct { cursor = options.first }
            return .handled
        case .rightArrow, .upArrow, .leftArrow, .downArrow:
            guard canAct, !options.isEmpty else { return .handled }
            // Da mais atrasada para a mais adiantada.
            let order = options.sorted { state.board[state.mover, $0] < state.board[state.mover, $1] }
            let isForward = press.key == .rightArrow || press.key == .upArrow
            guard let now = cursor.flatMap(order.firstIndex) else {
                cursor = isForward ? order.first : order.last
                return .handled
            }
            cursor = order[(now + (isForward ? 1 : order.count - 1)) % order.count]
            return .handled
        default: return .ignored
        }
    }

    // MARK: Tabuleiro

    private func board(_ geometry: LudoGeometry) -> some View {
        ZStack(alignment: .topLeading) {
            LudoPaper(geometry: geometry, players: players, hasStars: state.options.shelter == .startsAndStars).equatable()
            ForEach(0..<players, id: \.self) { yard($0, geometry) }
            // Maior que o tabuleiro, para os anéis das casas da borda não saírem cortados.
            Canvas { context, _ in
                context.translateBy(x: geometry.cell, y: geometry.cell)
                drawMarks(&context, geometry)
            }
            .padding(-geometry.cell)
            .accessibilityHidden(true)
            LudoPieces(stage: stage, geometry: geometry, players: players, front: canAct ? state.mover : nil)
        }
        .frame(width: geometry.length, height: geometry.length)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            let piece: Int? = if case .active(let location) = phase { self.piece(at: location, geometry) } else { nil }
            if piece != hover { hover = piece }
        }
        .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
            isFocused = true
            guard let piece = piece(at: drag.startLocation, geometry), piece == self.piece(at: drag.location, geometry) else {
                // Clicar na própria base também lança.
                if canAct, state.die == nil,
                   geometry.yard(LudoBoard.arm(of: state.turn.seat, players: players)).contains(drag.location) { roll() }
                return
            }
            advance(piece)
        })
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabuleiro")
    }

    /// A peça que pode andar mais perto do ponteiro.
    private func piece(at location: CGPoint, _ geometry: LudoGeometry) -> Int? {
        guard canAct else { return nil }
        let places = LudoPieces.places(state.board.list, geometry: geometry, players: players, front: state.mover)
        func distance(_ piece: Int) -> CGFloat {
            // Peças iguais na mesma casa valem uma pela outra.
            let twins = (0..<state.options.pieces).filter { state.board[state.mover, $0] == state.board[state.mover, piece] }
            return twins.map { hypot(places[state.mover][$0].center.x - location.x, places[state.mover][$0].center.y - location.y) }.min()!
        }
        return state.movable.min { distance($0) < distance($1) }.flatMap { distance($0) <= geometry.cell * 0.75 ? $0 : nil }
    }

    /// O nome, os lugares das peças e o último dado.
    private func yard(_ seat: Int, _ geometry: LudoGeometry) -> some View {
        let arm = LudoBoard.arm(of: seat, players: players), rect = geometry.yard(arm), cell = geometry.cell
        let isTurn = state.winners.isEmpty && state.turn.seat == seat
        return ZStack {
            Canvas { context, _ in
                for piece in 0..<state.options.pieces {
                    let center = geometry.center(arm: arm, piece: piece, step: 0), side = cell * 1.3
                    let spot = Path(ellipseIn: CGRect(x: center.x - rect.minX - side / 2, y: center.y - rect.minY - side / 2, width: side, height: side))
                    context.fill(spot, with: .color(LudoStyle.paper.opacity(0.75)))
                }
            }
            Text(LudoText.name(seat, state))
                .font(.system(size: max(11, min(26, cell * 0.44)), weight: .semibold, design: .rounded))
                .foregroundStyle(Color(light: 0x2B2720, dark: 0xFBF7EC))
                .lineLimit(1)
                .truncationMode(.tail)
                // Um nome comprido, em sala, termina em reticências em vez de encolher.
                .frame(width: rect.width - cell * 0.8)
                .position(x: rect.width / 2, y: cell * 0.62)
        }
        .overlay {
            if isTurn {
                RoundedRectangle(cornerRadius: cell * 0.5).strokeBorder(Theme.selection, lineWidth: max(2.5, cell * 0.12))
                    .padding(cell * 0.18)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .offset(x: rect.minX, y: rect.minY)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LudoText.label(seat, state))
    }

    private func drawMarks(_ context: inout GraphicsContext, _ geometry: LudoGeometry) {
        let cell = geometry.cell, line = max(2, cell * 0.09)
        // O caminho da última peça que andou.
        if let trace = state.trace {
            let arm = LudoBoard.arm(of: trace.seat, players: players)
            var path = Path()
            path.addLines(trace.path.map { geometry.center(arm: arm, piece: trace.piece, step: $0) })
            context.stroke(path, with: .color(LudoStyle.looks[arm].dark.opacity(0.5)), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
        }
        guard canAct, state.die != nil else { return }
        let places = LudoPieces.places(state.board.list, geometry: geometry, players: players, front: state.mover)
        let arm = LudoBoard.arm(of: state.mover, players: players)
        for piece in state.movable {
            let place = places[state.mover][piece]
            let isAimed = piece == (cursor ?? hover)
            let side = place.side + cell * (isAimed ? 0.42 : 0.26)
            context.stroke(Path(ellipseIn: CGRect(x: place.center.x - side / 2, y: place.center.y - side / 2, width: side, height: side)),
                           with: .color(Theme.selection), lineWidth: isAimed ? line * 1.7 : line)
            if isAimed, let target = state.target(of: piece) {
                let center = geometry.center(arm: arm, piece: piece, step: target)
                context.stroke(Path(roundedRect: CGRect(x: center.x - cell * 0.46, y: center.y - cell * 0.46, width: cell * 0.92, height: cell * 0.92),
                                    cornerRadius: cell * 0.2), with: .color(Theme.selection), lineWidth: line * 1.4)
            }
        }
    }

    // MARK: Dado

    private var bar: some View {
        HStack(spacing: 12) {
            Button(action: roll) {
                HStack(spacing: 8) {
                    LudoDie(value: state.lastRoll?.die ?? 6, roll: state.rollCount).frame(width: 36, height: 36)
                    if canAct, state.die == nil { Text("Lançar").fontWeight(.semibold) }
                }
                .padding(.horizontal, 4)
            }
            .buttonStyle(.action)
            .disabled(!canAct || state.die != nil)
            .help("Lançar o dado (Espaço)")
            .accessibilityLabel("Lançar o dado")
            Text(LudoText.message(state, canAct: canAct))
                .font(.callout)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                Toggle("Lançar sozinho", isOn: $rollsAlone)
                Toggle("Mover sozinho quando só há uma opção", isOn: $movesAlone)
            } label: {
                Label("Automático", systemImage: "gearshape")
            }
            .menuStyle(.button)
            .buttonStyle(.glass)
            .labelStyle(.iconOnly)
            .fixedSize()
            .help("O que o jogo faz sozinho")
        }
    }
}

/// As peças, cada uma uma view para andar suavemente.
struct LudoPieces: View {
    let stage: LudoStage
    let geometry: LudoGeometry
    let players: Int
    /// O lugar que fica por cima quando há várias peças na casa.
    let front: Int?

    struct Place: Equatable {
        var center: CGPoint
        var side: CGFloat
    }

    var body: some View {
        let places = Self.places(stage.steps, geometry: geometry, players: players, front: front)
        ZStack(alignment: .topLeading) {
            ForEach(places.indices, id: \.self) { seat in
                ForEach(places[seat].indices, id: \.self) { piece in
                    LudoPieceView(look: LudoStyle.look(seat, players: players))
                        .frame(width: geometry.cell * 0.84, height: geometry.cell * 0.84)
                        .scaleEffect(places[seat][piece].side / (geometry.cell * 0.84))
                        .position(places[seat][piece].center)
                        .zIndex(seat == front ? 1 : 0)
                }
            }
        }
        .frame(width: geometry.length, height: geometry.length)
        .allowsHitTesting(false)
    }

    /// Peças na mesma casa se apertam lado a lado.
    static func places(_ steps: [[Int]], geometry: LudoGeometry, players: Int, front: Int?) -> [[Place]] {
        let cell = geometry.cell
        var places = steps.indices.map { seat in
            steps[seat].indices.map { piece in
                let step = steps[seat][piece]
                let center = geometry.center(arm: LudoBoard.arm(of: seat, players: players), piece: piece, step: step)
                return Place(center: center, side: step == 0 ? cell * 1.05 : step == LudoBoard.goal ? cell * 0.42 : cell * 0.84)
            }
        }
        var groups: [CGPoint: [(seat: Int, piece: Int)]] = [:]
        for seat in steps.indices {
            for piece in steps[seat].indices where steps[seat][piece] != 0 && steps[seat][piece] != LudoBoard.goal {
                // As contas são as mesmas para todos, menos o arredondamento.
                let center = places[seat][piece].center
                groups[CGPoint(x: center.x.rounded(), y: center.y.rounded()), default: []].append((seat, piece))
            }
        }
        for group in groups.values where group.count > 1 {
            let columns = group.count <= 4 ? 2 : group.count <= 9 ? 3 : 4
            let rows = (group.count + columns - 1) / columns
            let pitch = cell * 0.88 / CGFloat(columns)
            for (index, item) in group.enumerated() {
                let x = CGFloat(index % columns) - CGFloat(columns - 1) / 2, y = CGFloat(index / columns) - CGFloat(rows - 1) / 2
                places[item.seat][item.piece].center.x += x * pitch
                places[item.seat][item.piece].center.y += y * pitch
                places[item.seat][item.piece].side = pitch * 1.06
            }
        }
        return places
    }
}

@MainActor enum LudoText {
    static func color(_ seat: Int, _ state: LudoState) -> String { LudoStyle.look(seat, players: state.options.players).name }

    /// O nome de quem ocupa o lugar, ou `nil` para usar só a cor.
    static func person(_ seat: Int, _ state: LudoState) -> String? {
        guard !state.options.isShared else { return nil }
        let place = (seat - state.viewer + state.options.players) % state.options.players
        return place == 0 ? "Você" : RoomNames.name(place)
    }

    static func name(_ seat: Int, _ state: LudoState) -> String {
        person(seat, state) ?? color(seat, state).capitalized
    }

    /// No começo de uma frase, com o verbo que combina.
    private static func subject(_ seat: Int, _ state: LudoState, _ one: String, _ many: String) -> String {
        person(seat, state).map { "\($0) \(one)" } ?? "As \(color(seat, state)) \(many)"
    }

    static func label(_ seat: Int, _ state: LudoState) -> String {
        var parts = [name(seat, state)]
        if person(seat, state) != nil { parts.append("com as \(color(seat, state))") }
        if state.options.hasTeams { parts.append("em dupla com as \(color((seat + 2) % 4, state))") }
        let steps = state.board.list[seat]
        for (index, step) in steps.enumerated() {
            let place = switch step {
            case 0: "na base"
            case LudoBoard.goal: "na chegada"
            case LudoBoard.turnOff + 1..<LudoBoard.goal: "na reta final, a \(LudoBoard.goal - step) da chegada"
            default: "a \(LudoBoard.goal - step) casas da chegada" + (state.board.square(seat, step).map(state.board.isShelter) == true ? ", em abrigo" : "")
            }
            parts.append("peça \(index + 1) \(place)")
        }
        if state.winners.isEmpty, state.turn.seat == seat { parts.append("joga agora") }
        return parts.joined(separator: ", ")
    }

    static func message(_ state: LudoState, canAct: Bool) -> String {
        guard state.winners.isEmpty else { return "Fim de jogo." }
        let seat = state.turn.seat
        if let die = state.die {
            if canAct { return state.movable.count == 1 ? "Saiu \(die). Só uma peça pode andar." : "Saiu \(die). Escolha a peça que vai andar." }
            return subject(seat, state, "tirou \(die).", "tiraram \(die).")
        }
        // O que acabou de acontecer, e quem joga.
        var before = ""
        if let trace = state.trace, !trace.captures.isEmpty {
            before = subject(trace.seat, state, "capturou \(count(trace.captures.count)). ", "capturaram \(count(trace.captures.count)). ")
        } else if let roll = state.lastRoll, !roll.isUsed {
            before = subject(roll.seat, state, "tirou \(roll.die) e não pôde andar. ", "tiraram \(roll.die) e não puderam andar. ")
        }
        let isAgain = state.lastRoll?.seat == seat && state.rollCount > 0
        if canAct { return before + (isAgain ? "Lance de novo." : state.options.isShared ? "Vez das \(color(seat, state))." : "Sua vez: lance o dado.") }
        return before + (person(seat, state).map { "Vez de \($0)." } ?? "Vez das \(color(seat, state)).")
    }

    private static func count(_ pieces: Int) -> String { pieces == 1 ? "uma peça" : "\(pieces) peças" }
}
