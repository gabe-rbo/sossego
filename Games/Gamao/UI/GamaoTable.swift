import GamaoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro, os botões e, quando a janela é larga, o painel ao lado. Cuida do mouse e do teclado.
struct GamaoTable: View {
    let state: GamaoState
    let session: GameSession<GamaoRules>

    /// Casa escolhida, contada por quem tem a vez.
    @State private var selection: Int?
    @State private var drag: Drag?
    /// Última peça pressionada sem jogar, para reconhecer o duplo clique.
    @State private var pressed: Int?
    /// Casa sob o cursor do teclado: peça a escolher ou destino.
    @State private var cursor: Int?
    @State private var tracker: GamaoPieceTracker
    @State private var history = GamaoHistory()
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(GamaoSettings.autoRoll) private var rollsAlone = false
    @AppStorage(GamaoSettings.showsTargets) private var showsTargets = true

    private struct Drag {
        let start: CGPoint
        var location: CGPoint
        let wasSelected: Bool
        var isLifted = false
    }

    init(state: GamaoState, session: GameSession<GamaoRules>) {
        self.state = state
        self.session = session
        _tracker = State(initialValue: GamaoPieceTracker(state.board))
    }

    private var motion: Animation? { reduceMotion ? nil : Theme.motion }

    /// Uma pessoa pode agir agora, seja quem tem a vez ou quem responde ao dobro.
    private var canAct: Bool {
        session.acceptsInput && GamaoRules.seatToMove(in: state) != state.computerSeat
    }

    private var canMove: Bool { canAct && state.phase == .moving }

    /// Casas de onde dá para andar, da mais atrasada para a mais adiantada.
    private var sources: [Int] {
        canMove ? Set(state.legalSteps.map(\.from)).sorted(by: >) : []
    }

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 210
            let gap: CGFloat = 18
            let showsPanel = proxy.size.width >= 700
            let strip: CGFloat = showsPanel ? 0 : 36
            let controls: CGFloat = 46
            let width = proxy.size.width - (showsPanel ? panel + gap : 0)
            let height = proxy.size.height - controls - 8 - (showsPanel ? 0 : strip + 8)
            let unit = max(8, min(GridMetrics.largestCell, width / GamaoGeometry.columns, height / GamaoGeometry.rows))
            let geometry = GamaoGeometry(unit: unit)
            // Numa janela baixa o tabuleiro estreita, mas o placar e os botões não precisam estreitar junto.
            let bars = min(width, max(geometry.size.width, 500))
            HStack(spacing: gap) {
                VStack(spacing: 8) {
                    if !showsPanel {
                        GamaoScoreStrip(state: state).frame(width: bars, height: strip)
                    }
                    board(geometry)
                    controlBar.frame(width: bars, height: controls)
                }
                if showsPanel {
                    GamaoSidePanel(state: state, history: history.turns)
                        .frame(width: panel, height: max(260, geometry.size.height + controls + 8))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear { isFocused = true }
        .onChange(of: state.board) { old, new in
            // No jogo novo as peças voltam ao começo de uma vez.
            if new == .start, state.isOpening {
                tracker = GamaoPieceTracker(new)
            } else {
                withAnimation(motion) { tracker.reconcile(to: new) }
            }
        }
        .onChange(of: session.match?.cursor, initial: true) {
            if let match = session.match { history.update(match) }
            clear()
        }
        // Só rola sozinho quando não há o que decidir.
        .task(id: rollsAlone && canAct && state.phase == .rolling && !state.canDouble ? session.match?.cursor : nil) {
            guard rollsAlone, canAct, state.phase == .rolling, !state.canDouble else { return }
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { session.play(.roll) }
        }
    }

    // MARK: Tabuleiro

    private func board(_ geometry: GamaoGeometry) -> some View {
        GamaoBoardView(
            state: state, tokens: tracker.tokens, moved: tracker.moved, geometry: geometry, marks: marks,
            lifted: lifted, onPointer: { handle($0, geometry) }, onActivate: activate)
            .overlay { banner(geometry) }
    }

    private func place(_ own: Int) -> GamaoPlace { GamaoPlace(own: own, of: state.turn) }

    private var lifted: (place: GamaoPlace, location: CGPoint)? {
        guard let drag, drag.isLifted, let selection else { return nil }
        return (place(selection), drag.location)
    }

    private var marks: GamaoMarks {
        var marks = GamaoMarks()
        if canMove {
            marks.movable = Set(sources.map(place))
            if let selection, sources.contains(selection) {
                marks.selected = place(selection)
                if showsTargets { marks.targets = Set(routes(from: selection).keys.map(place)) }
            }
            marks.cursor = cursor.map(place)
        }
        // O que o outro lado acabou de fazer.
        let other = state.phase == .moving ? state.computerSeat != nil && state.turn == .dark : true
        if other {
            marks.last = Set(state.trace.map { GamaoPlace(own: $0.step.to, of: $0.player) })
        }
        return marks
    }

    // MARK: Jogadas

    /// Para cada casa aonde a peça de `from` pode chegar, os passos até lá, somando dados se preciso.
    private func routes(from: Int) -> [Int: [GamaoStep]] {
        var best: [Int: (path: [GamaoStep], hits: Int)] = [:]
        var queue: [(state: GamaoState, at: Int, path: [GamaoStep], hits: Int)] = [(state, from, [], 0)]
        var next = 0
        while next < queue.count {
            let item = queue[next]
            next += 1
            for step in item.state.legalSteps where step.from == item.at {
                guard let after = GamaoRules.applying(.step(step), to: item.state) else { continue }
                let path = item.path + [step]
                let hits = item.hits + (after.trace.last?.isHit == true ? 1 : 0)
                // Menos passos; depois menos capturas pelo caminho; depois os menores dados.
                func rank(_ path: [GamaoStep], _ hits: Int) -> (Int, Int, Int) {
                    (path.count, hits, path.reduce(0) { $0 + $1.die })
                }
                if best[step.to].map({ rank(path, hits) < rank($0.path, $0.hits) }) ?? true {
                    best[step.to] = (path, hits)
                }
                if step.to > 0 { queue.append((after, step.to, path, hits)) }
            }
        }
        return best.mapValues(\.path)
    }

    private func play(_ steps: [GamaoStep]) {
        // Numa animação só, para a peça arrastada ir de onde foi solta até o destino.
        withAnimation(motion) {
            for step in steps where !session.play(.step(step)) { break }
            if let board = session.state?.board { tracker.reconcile(to: board) }
            clear()
        }
    }

    private func clear() {
        selection = nil
        drag = nil
        cursor = nil
    }

    private func activate(_ place: GamaoPlace) {
        guard canMove, let own = place.own(of: state.turn) else { return }
        if let selection, let path = routes(from: selection)[own] { return play(path) }
        selection = sources.contains(own) && selection != own ? own : nil
    }

    // MARK: Mouse

    private func handle(_ pointer: GamaoPointer, _ geometry: GamaoGeometry) {
        let own = geometry.place(at: pointer.location, turn: state.turn)?.own(of: state.turn)
        switch pointer.phase {
        case .began:
            isFocused = true
            cursor = nil
            let previous = pressed
            pressed = nil
            guard canMove, let own else { selection = nil; return }
            // Duplo clique: o maior dado que a peça pode usar.
            if pointer.clicks >= 2, previous == own,
               let step = state.legalSteps.filter({ $0.from == own }).max(by: { $0.die < $1.die }) {
                return play([step])
            }
            if let selection, let path = routes(from: selection)[own] { return play(path) }
            if sources.contains(own) {
                drag = Drag(start: pointer.location, location: pointer.location, wasSelected: selection == own)
                selection = own
                pressed = own
            } else {
                selection = nil
            }
        case .moved:
            guard var drag else { return }
            drag.location = pointer.location
            if hypot(drag.location.x - drag.start.x, drag.location.y - drag.start.y) > 4 { drag.isLifted = true }
            self.drag = drag
        case .ended:
            guard let drag else { return }
            if drag.isLifted, canMove, let own, let selection, let path = routes(from: selection)[own] {
                play(path)
            } else {
                // Sem jogada, a peça volta deslizando.
                withAnimation(motion) { self.drag = nil }
                if !drag.isLifted, drag.wasSelected { selection = nil }
            }
        }
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let forward: Int? = switch press.key {
        case .rightArrow, .downArrow: 1
        case .leftArrow, .upArrow: -1
        default: nil
        }
        if let forward {
            guard canMove else { return .ignored }
            move(by: forward)
            return .handled
        }
        let character = press.characters.lowercased()
        // Segurar uma tecla não encadeia jogadas.
        guard press.phase == .down else { return press.key == .space ? .handled : .ignored }
        if press.key == .space {
            if canAct { advance() }
            return .handled
        }
        if press.key == .return {
            guard canMove else { return .ignored }
            confirm()
            return .handled
        }
        if press.key == .escape {
            guard selection != nil || cursor != nil else { return .ignored }
            cursor = selection
            selection = nil
            return .handled
        }
        guard canAct, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch (character, state.phase) {
        case ("d", .rolling) where state.canDouble: session.play(.double)
        case ("a", .doubled): session.play(.accept)
        case ("r", .doubled): session.play(.decline)
        default: return .ignored
        }
        return .handled
    }

    /// Espaço: rola, passa a vez ou começa o próximo jogo.
    private func advance() {
        switch state.phase {
        case .rolling: session.play(.roll)
        case .moving: if state.legalSteps.isEmpty { session.play(.endTurn) }
        case .between: session.play(.nextGame)
        case .doubled: break
        }
    }

    private var choices: [Int] {
        if let selection { routes(from: selection).keys.sorted(by: >) } else { sources }
    }

    private func move(by offset: Int) {
        let choices = choices
        guard !choices.isEmpty else { return }
        if let cursor, let index = choices.firstIndex(of: cursor) {
            self.cursor = choices[(index + offset + choices.count) % choices.count]
        } else {
            cursor = choices[0]
        }
    }

    private func confirm() {
        if let selection {
            if let cursor, let path = routes(from: selection)[cursor] { play(path) } else { move(by: 1) }
        } else if let cursor, sources.contains(cursor) {
            selection = cursor
            self.cursor = routes(from: cursor).keys.max()
        } else {
            move(by: 1)
        }
    }

    // MARK: Botões e avisos

    private var controlBar: some View {
        HStack(spacing: 10) {
            Text(message)
                .font(.callout)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            if canAct, state.winner == nil { buttons }
        }
        .controlSize(.large)
    }

    @ViewBuilder private var buttons: some View {
        switch state.phase {
        case .rolling:
            if state.canDouble {
                Button("Dobrar para \(state.cube * 2)") { session.play(.double) }
                    .buttonStyle(.glass)
                    .help("Dobrar o valor do jogo (D)")
            }
            Button("Rolar os dados", systemImage: "dice") { session.play(.roll) }
                .buttonStyle(.glassProminent)
                .help("Rolar os dados (Espaço)")
        case .moving:
            if state.legalSteps.isEmpty {
                Button(state.remaining.isEmpty ? "Passar a vez" : "Sem jogada, passar a vez") { session.play(.endTurn) }
                    .buttonStyle(.glassProminent)
                    .help("Passar a vez (Espaço)")
            }
        case .doubled:
            Button("Desistir") { session.play(.decline) }
                .buttonStyle(.glass)
                .help("Desistir do jogo (R)")
            Button("Aceitar") { session.play(.accept) }
                .buttonStyle(.glassProminent)
                .help("Aceitar o dobro (A)")
        case .between:
            EmptyView()
        }
    }

    private var message: String {
        let isSolo = state.computerSeat != nil
        let turn = state.turn.name
        if state.winner != nil { return "Fim da partida" }
        if state.phase == .between { return "Fim do jogo" }
        if !canAct { return isSolo ? RoomNames.opponent.map { "Vez de \($0)" } ?? "O computador está jogando" : "" }
        switch state.phase {
        case .rolling:
            let who = isSolo ? "Sua vez" : "Vez das \(turn.lowercased())"
            guard let last = history.turns.last, last.player != state.turn, !last.dice.isEmpty else { return who }
            let rolled = "\(last.player.name) tiraram \(last.dice[0]) e \(last.dice[1])"
            return "\(who). \(rolled)\(last.moves == ["sem jogada"] ? ", sem jogada" : "")."
        case .moving:
            if state.legalSteps.isEmpty {
                return state.remaining.isEmpty ? "Jogada feita" : "Nenhuma peça pode andar"
            }
            return isSolo ? "Sua vez" : "Vez das \(turn.lowercased())"
        case .doubled:
            let asked = isSolo ? "Você aceita?" : "\(state.turn.opposite.name), aceitam?"
            return "\(turn) dobraram para \(state.cube * 2). \(asked)"
        case .between:
            return ""
        }
    }

    @ViewBuilder private func banner(_ geometry: GamaoGeometry) -> some View {
        if state.phase == .between, state.winner == nil, let end = state.lastEnd {
            VStack(spacing: 8) {
                Text("\(end.winner.name) venceram").font(.title2.weight(.semibold))
                Text("\(GamaoText.kind(end.kind).capitalizedFirst) · \(GamaoText.points(end.points))")
                Text("Placar: claras \(state.score[0]) × \(state.score[1]) escuras · até \(state.scoring.target)")
                    .foregroundStyle(Theme.quietInk)
                Button("Próximo jogo") { session.play(.nextGame) }
                    .buttonStyle(.mainAction)
                    .controlSize(.large)
                    .disabled(!canAct)
                    .help("Próximo jogo (Espaço)")
            }
            .multilineTextAlignment(.center)
            .padding(20)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line))
            .shadow(radius: 12)
            .accessibilityElement(children: .contain)
        } else if state.isOpening, state.phase == .moving, state.dice.count == 2 {
            // Do lado oposto ao dos dados.
            let x = geometry.unit * (state.turn == .light ? 3.2 : 10.2)
            Text("\(state.turn.name) começam: \(state.dice.max()!) a \(state.dice.min()!)")
                .font(.system(size: max(11, geometry.unit * 0.42), weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, geometry.unit * 0.35)
                .padding(.vertical, geometry.unit * 0.18)
                .background(Theme.cell, in: Capsule())
                .fixedSize()
                .position(x: x, y: geometry.middle)
                .allowsHitTesting(false)
        }
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
