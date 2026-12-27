import BlastRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O campo: placar, pedreira, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`, e cada camada só
/// é redesenhada quando o que ela mostra muda.
struct BlastBoard: View {
    let session: RealtimeSession<BlastRules>

    @FocusState private var isFocused: Bool
    /// As direções apertadas por cada pessoa, da mais antiga para a mais nova.
    @State private var held: [[GridDirection]] = [[], []]

    private var people: Int { session.options.normalized.people }

    var body: some View {
        VStack(spacing: 8) {
            Live(session) { state, _ in BlastScoreboard(values: .init(state)).equatable() }
            field
            if people == 1 {
                Button("Soltar pote") { drop(0) }
                    .buttonStyle(.glass)
                    .help("Soltar pote (Espaço)")
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat, .up], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: isFocused) { if !isFocused { release() } }
        .onChange(of: session.isPreparing) { release() }
        .onChange(of: session.isPaused) {
            // Ao pausar, esquece as teclas. Ao continuar, vale o que está apertado agora: foi uma tecla que continuou.
            if session.isPaused { held = [[], []] } else { sync() }
        }
        // Quem caiu com uma tecla apertada volta andando na rodada seguinte.
        .background { Live(session) { state, _ in Color.clear.onChange(of: state.round) { sync() } } }
        .onChange(of: session.isRunning) {
            if session.isRunning { Task { isFocused = true } }
        }
    }

    private var field: some View {
        GeometryReader { proxy in
            let unit = max(8, floor(min(proxy.size.width / CGFloat(BlastRules.size.columns),
                                        proxy.size.height / CGFloat(BlastRules.size.rows), 56)))
            let drawing = BlastDrawing(unit: unit)
            ZStack {
                Live(session) { state, _ in BlastGround(arena: state.arena, unit: unit).equatable() }
                Live(session) { state, _ in BlastBlocks(tiles: state.tiles, items: state.items, unit: unit).equatable() }
                Live(session) { state, _ in
                    Canvas { context, _ in
                        MainActor.assumeIsolated { drawing.drawMoving(state, &context) }
                    }
                }
                Live(session) { state, _ in BlastSign(text: session.isPaused ? nil : sign(state)).equatable() }
            }
            .frame(width: drawing.size.width, height: drawing.size.height)
            .clipShape(.rect(cornerRadius: 10))
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { tap in
                click(row: Int(tap.location.y / unit), column: Int(tap.location.x / unit))
            })
            .accessibilityHidden(true)
            .overlay { Live(session) { state, _ in FieldLabel(text: description(state)).equatable() } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func sign(_ state: BlastState) -> String? {
        switch state.phase {
        case .ready: "Rodada \(state.round) · Prepare-se"
        case .ending where state.wait < BlastRules.endingTicks - 30:
            state.alive.count == 1
                ? (state.alive[0] == 0 && state.options.people == 1
                    ? "Você levou a rodada" : "\(TatuStyle.all[state.alive[0]].name) levou a rodada")
                : "Rodada empatada"
        case .playing where state.peopleAreOut:
            "\(state.options.people == 1 ? "Você caiu" : "Vocês caíram") · assistindo acelerado"
        default: nil
        }
    }

    /// A pedreira em palavras: onde está cada tatu e quantos potes há no chão.
    private func description(_ state: BlastState) -> String {
        let tatus = state.alive.map { seat in
            let point = BlastRules.size.point(state.tatus[seat].cell)
            return "\(TatuStyle.name(seat, people: state.options.people)) na linha \(point.row + 1), "
                + "coluna \(point.column + 1)"
        }
        return "Pedreira \(state.arena.name). \(tatus.joined(separator: "; ")). Potes no chão: \(state.bombs.count)."
    }

    // MARK: Entrada

    private func click(row: Int, column: Int) {
        isFocused = true
        if session.isPaused { session.resume() }
        let point = GridPoint(row, column)
        guard BlastRules.size.contains(point), let state = session.run?.state else { return }
        let cell = BlastRules.size.index(point)
        if state.tatus[0].cell == cell {
            drop(0)
        } else {
            session.send(.go(player: 0, cell: cell))
        }
    }

    private func drop(_ player: Int) {
        isFocused = true
        if session.isPaused { session.resume() }
        session.send(.drop(player: player))
    }

    /// Solta todas as teclas. Uma tecla que sobe fora da janela não chega, e o tatu andaria sozinho.
    private func release() {
        held = [[], []]
        sync()
    }

    /// Diz à partida o que cada pessoa está segurando. Quem clicou numa casa e não tem tecla segue o clique.
    private func sync() {
        for player in 0..<people where !held[player].isEmpty || session.run?.state.tatus[player].goal == nil {
            session.send(.hold(player: player, direction: held[player].last))
        }
    }

    /// A pessoa e a direção de uma tecla. Sozinha, as setas e W A S D valem igual.
    private func direction(_ press: KeyPress) -> (player: Int, direction: GridDirection)? {
        let arrow: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
        if let arrow { return (people - 1, arrow) }
        let letter: GridDirection? = switch press.characters.lowercased() {
        case "w": .up
        case "s": .down
        case "a": .left
        case "d": .right
        default: nil
        }
        return letter.map { (0, $0) }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        guard !session.status.isFinished else { return .ignored }
        if press.key == .space || press.key == .return {
            let player = people == 2 && press.key == .return ? 1 : 0
            if press.phase == .down { drop(player) }
            return .handled
        }
        guard let (player, direction) = direction(press) else { return .ignored }
        switch press.phase {
        case .down:
            if session.isPaused { session.resume() }
            held[player].removeAll { $0 == direction }
            held[player].append(direction)
        case .up:
            held[player].removeAll { $0 == direction }
        default:
            return .handled
        }
        session.send(.hold(player: player, direction: held[player].last))
        return .handled
    }
}

/// O campo para leitores de tela, refeito só quando o texto muda.
private struct FieldLabel: View, Equatable {
    let text: String

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

private struct BlastGround: View, Equatable {
    let arena: BlastOptions.Arena
    let unit: CGFloat

    var body: some View {
        let drawing = BlastDrawing(unit: unit), rocks = BlastArena.rocks(arena)
        Canvas { context, _ in
            MainActor.assumeIsolated { drawing.drawGround(rocks, &context) }
        }
    }
}

private struct BlastBlocks: View, Equatable {
    let tiles: [BlastTile]
    let items: [BlastItem?]
    let unit: CGFloat

    var body: some View {
        let drawing = BlastDrawing(unit: unit)
        Canvas { context, _ in
            MainActor.assumeIsolated { drawing.drawBlocks(tiles, items, &context) }
        }
    }
}

private struct BlastSign: View, Equatable {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BlastPalette.tagInk)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(BlastPalette.tag.opacity(0.94), in: .capsule)
                .allowsHitTesting(false)
        }
    }
}

/// Quem joga, quantas rodadas levou e os reforços que carrega.
private struct BlastScoreboard: View, Equatable {
    struct Values: Equatable {
        struct Seat: Equatable {
            var wins, range, capacity, sandals, claws: Int
            var kick, shell, isAlive: Bool
        }

        var seats: [Seat]
        var target, people: Int

        init(_ state: BlastState) {
            target = state.options.wins
            people = state.options.people
            seats = state.tatus.indices.map { seat in
                let tatu = state.tatus[seat]
                return Seat(wins: state.wins[seat], range: tatu.range, capacity: tatu.capacity,
                            sandals: tatu.sandals, claws: tatu.claws, kick: tatu.kick, shell: tatu.shell,
                            isAlive: tatu.isAlive)
            }
        }
    }

    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(values.seats.indices, id: \.self) { card($0) }
        }
        .frame(maxWidth: 640)
    }

    private func card(_ seat: Int) -> some View {
        let player = values.seats[seat], style = TatuStyle.all[seat]
        let name = TatuStyle.name(seat, people: values.people)
        return VStack(spacing: 3) {
            HStack(spacing: 4) {
                TatuIcon(seat: seat).frame(width: 22, height: 22)
                Text(name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text("\(player.wins)/\(values.target)").font(.callout.monospacedDigit())
            }
            // Com todos os reforços, o cartão estreito ainda mostra cada um.
            HStack(spacing: 3) {
                if player.isAlive {
                    stat(BlastItem.satchel, "\(player.capacity)")
                    stat(BlastItem.powder, "\(player.range)")
                    if player.sandals > 0 { stat(BlastItem.sandals, player.sandals > 1 ? "\(player.sandals)" : "") }
                    if player.kick { Image(systemName: BlastItem.kick.symbol) }
                    if player.shell { Image(systemName: BlastItem.shell.symbol) }
                    if player.claws > 0 { stat(BlastItem.claw, "\(player.claws)") }
                } else {
                    Text("Fora desta rodada")
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(Theme.cell, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(style.color.opacity(0.7), lineWidth: 1.5))
        .opacity(player.isAlive ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(player.wins) de \(quantity(values.target, "rodada", "rodadas")), "
            + (player.isAlive ? "\(quantity(player.capacity, "pote", "potes")), alcance \(player.range)" : "fora desta rodada"))
    }

    private func stat(_ item: BlastItem, _ value: String) -> some View {
        HStack(spacing: 1) {
            Image(systemName: item.symbol)
            Text(value).monospacedDigit()
        }
    }
}

/// O tatu sozinho, para o placar e a capa.
struct TatuIcon: View {
    let seat: Int

    var body: some View {
        Canvas { context, size in
            MainActor.assumeIsolated {
                let drawing = BlastDrawing(unit: min(size.width, size.height))
                var tatu = BlastTatu(cell: 0)
                tatu.facing = .down
                context.translateBy(x: (size.width - drawing.unit) / 2, y: (size.height - drawing.unit) / 2)
                drawing.drawTatu(seat, tatu, isPerson: false, BlastInks(context), &context)
            }
        }
        .accessibilityHidden(true)
    }
}
