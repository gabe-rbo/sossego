import ContendaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O que um clique no mapa faz depois de pôr as tropas.
enum Tool: Int, CaseIterable {
    /// Lança os dados uma vez.
    case roll
    /// Lança até conquistar ou ficar com três tropas.
    case press
    /// Leva tropas para outra terra própria.
    case move

    var title: String {
        switch self {
        case .roll: "Atacar"
        case .press: "Insistir"
        case .move: "Deslocar"
        }
    }

    var note: String {
        switch self {
        case .roll: "Lança os dados uma vez (1)"
        case .press: "Lança até conquistar ou restarem 3 tropas (2)"
        case .move: "Leva tropas entre terras suas e encerra os ataques (3)"
        }
    }
}

/// Quem está à mesa, o mapa e a barra de baixo.
struct ContendaTableView: View {
    let view: ContendaRules.Observation
    /// Os objetivos de todos, quando a partida acaba.
    let goals: [Goal]?
    let canPlay: Bool
    /// Terras perdidas desde a última vez de quem olha.
    let lost: [Int]
    let play: (ContendaMove) -> Bool

    @AppStorage(Pace.key) private var isFast = false
    @State private var tool = Tool.press
    /// Tropas por clique; zero põe todas.
    @State private var pack = 1
    @State private var origin: Int?
    /// Terra que vai receber as tropas do remanejamento, enquanto falta confirmar quantas.
    @State private var destination: Int?
    @State private var amount = 0
    @State private var picked: Set<Int> = []
    @State private var cursor: Int?
    @State private var hovered: Int?
    @State private var isShowingNews = false
    @FocusState private var isFocused: Bool

    private var table: ContendaTable { view.table }
    private var world: World { table.world }
    private var me: Int { view.seat }

    var body: some View {
        GeometryReader { space in
            let isNarrow = space.size.width < 760
            VStack(spacing: 8) {
                PlayerStrip(table: table, isNarrow: isNarrow)
                ContendaBoard(table: table, highlights: highlights, cursor: canPlay ? cursor : nil, hovered: $hovered, note: note, act: act)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                bar(isNarrow)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear {
            isFocused = true
            // Uma partida reaberta no meio da vez não muda de fase, mas precisa da mesma preparação.
            if canPlay { follow(table.phase, table.phase) }
        }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: table.phase) { old, new in follow(old, new) }
        .onChange(of: canPlay) {
            if canPlay { follow(table.phase, table.phase) } else { clear() }
            cursor = nil
        }
        .onChange(of: table.troops) {
            // Um ataque que falhou pode deixar uma tropa só, e desfazer pode devolver outra mesa.
            guard let origin, destination == nil, table.phase == .attack || table.phase == .redeploy else { return }
            if table.owner[origin] != me || targets(from: origin).isEmpty { self.origin = nil }
        }
        .onChange(of: view.hand) { picked = [] }
        .onChange(of: table.newsCount) { old, new in
            guard new > old else { return }
            let lines = table.news.suffix(new - old).map { ContendaText.line($0, table) }
            AccessibilityNotification.Announcement(lines.joined(separator: " ")).post()
        }
    }

    // MARK: Mapa

    /// Só há remanejamento, seja qual for a ferramenta escolhida.
    private var isMoving: Bool { tool == .move || table.phase == .redeploy || table.isPeace }

    private var highlights: Highlights {
        var next = Highlights()
        if case .regions(let wanted, _) = view.goal { next.wanted = Set(wanted) }
        guard canPlay else { return next }
        let mine = Set(table.owner.indices.filter { table.owner[$0] == me })
        switch table.phase {
        case .place: next.live = table.mustExchange ? [] : mine.filter { table.room(at: $0) > 0 }
        case .occupy(let from, let to, _):
            next.origin = from
            next.targets = [to]
            next.live = [from, to]
        case .attack, .redeploy:
            if let origin {
                next.origin = origin
                next.targets = destination.map { [$0] } ?? targets(from: origin)
            }
            next.live = next.targets.union(mine.filter { isMoving ? table.movable($0) > 0 : !targets(from: $0).isEmpty })
            if !isMoving { next.live.formUnion(table.owner.indices.filter { table.owner[$0] != me && best(against: $0) != nil }) }
        case .over: break
        }
        return next
    }

    private func targets(from place: Int) -> Set<Int> {
        Set(isMoving ? table.owner.indices.filter { table.canRedeploy(from: place, to: $0) } : world.neighbors[place].filter { table.canAttack(from: place, to: $0) })
    }

    /// A vizinha com mais tropas para atacar uma terra.
    private func best(against place: Int) -> Int? {
        world.neighbors[place].filter { table.canAttack(from: $0, to: place) }.max { table.troops[$0] < table.troops[$1] }
    }

    private func note(_ place: Int) -> String? {
        guard canPlay, table.phase == .attack, !isMoving, table.owner[place] != me else { return nil }
        guard let from = origin.flatMap({ table.canAttack(from: $0, to: place) ? $0 : nil }) ?? (origin == nil ? best(against: place) : nil) else { return nil }
        return "\(Int((table.chance(from: from, to: place) * 100).rounded()))%"
    }

    private func act(_ place: Int) {
        isFocused = true
        guard canPlay else { return }
        switch table.phase {
        case .place:
            let room = table.room(at: place)
            if room > 0, !table.mustExchange { _ = play(.place(at: place, count: pack == 0 ? room : min(pack, room))) }
        case .occupy(let from, let to, let extra):
            if place == to { _ = play(.occupy(extra)) } else if place == from { _ = play(.occupy(0)) }
        case .attack, .redeploy:
            if isMoving { chooseMove(place) } else { chooseAttack(place) }
        case .over: break
        }
    }

    private func chooseAttack(_ place: Int) {
        if table.owner[place] == me {
            origin = origin == place || targets(from: place).isEmpty ? nil : place
        } else if let origin, table.canAttack(from: origin, to: place) {
            let troops = Int(table.troops[origin])
            // Com poucas tropas, insistir vai até o fim.
            _ = play(tool == .roll ? .attack(from: origin, to: place) : .assault(from: origin, to: place, keep: troops > 3 ? 3 : 1))
        } else {
            origin = best(against: place)
        }
    }

    private func chooseMove(_ place: Int) {
        if let origin, place != origin, table.canRedeploy(from: origin, to: place) {
            destination = place
            amount = table.movable(origin)
        } else {
            destination = nil
            origin = origin == place || table.movable(place) == 0 ? nil : place
        }
    }

    private func move(from: Int, to: Int) {
        if play(.redeploy(from: from, to: to, count: amount)) { clear() }
    }

    private func clear() {
        (origin, destination) = (nil, nil)
    }

    /// Depois de conquistar, a terra nova já fica escolhida para continuar.
    private func follow(_ old: Phase, _ new: Phase) {
        destination = nil
        switch new {
        case .occupy(_, _, let extra): amount = extra
        case .attack:
            if case .occupy(let from, let to, _) = old, canPlay {
                origin = !targets(from: to).isEmpty ? to : !targets(from: from).isEmpty ? from : nil
            } else if !canPlay { origin = nil }
        case .redeploy: origin = nil
        case .place:
            origin = nil
            if tool == .move { tool = .press }
        case .over: clear()
        }
    }

    // MARK: Barra

    private func bar(_ isNarrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(sentence)
                    .font(.headline)
                    .lineLimit(isNarrow ? 2 : 1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: isNarrow ? 32 : 24, alignment: .leading)
                if !isNarrow { controls }
                extras
            }
            if isNarrow, goals == nil { HStack(spacing: 8) { controls }.frame(height: 30) }
            HStack(spacing: 10) {
                goalLine
                Spacer(minLength: 0)
                if goals == nil { hand }
            }
            .frame(height: goals == nil ? 40 : 58)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(ContendaStyle.panel, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line.opacity(0.6)) }
    }

    private var sentence: String {
        let names = world.names
        if case .over(let winner, _) = table.phase { return winner == me ? "Você venceu!" : "\(ContendaText.name(winner)) venceu." }
        guard canPlay else { return table.news.last.map { ContendaText.line($0, table) } ?? "" }
        switch table.phase {
        case .place:
            if table.mustExchange { return "Você tem \(view.hand.count) cartas: troque três antes de pôr tropas." }
            let homes = world.regions.indices.filter { table.regional[$0] > 0 }.map { "\(table.regional[$0]) só em \(world.regions[$0].name)" }
            let what = homes.isEmpty ? "Ponha \(ContendaText.troops(table.reserve)) em terras suas."
                : "Ponha \(ContendaText.troops(table.waiting)): " + ContendaText.list((table.reserve > 0 ? ["\(table.reserve) onde quiser"] : []) + homes) + "."
            return lost.isEmpty ? what : what + " Perdeu \(ContendaText.list(lost.count > 3 ? ["\(lost.count) terras"] : lost.map { names[$0] }))."
        case .occupy(let from, let to, _): return "\(names[to]) é sua. Quantas tropas mais saem de \(names[from])?"
        case .attack, .redeploy:
            if let origin, let destination { return "Levar \(ContendaText.troops(amount)) de \(names[origin]) para \(names[destination])?" }
            if isMoving {
                if table.isPeace, tool != .move, origin == nil { return "Na primeira rodada ninguém ataca. Desloque ou passe a vez." }
                if table.owner.indices.allSatisfy({ table.movable($0) == 0 }) { return "Nada mais a deslocar. Passe a vez." }
                return origin.map { "De \(names[$0]) para onde?" } ?? "De onde saem as tropas?"
            }
            if let battle = table.battle, battle.attacker == me, !battle.isConquest, origin == battle.from {
                return "Perdas: \(battle.attackLosses) suas, \(battle.defenseLosses) da defesa. De novo?"
            }
            return origin.map { "De \(names[$0]): qual terra atacar?" } ?? "Ataque uma terra vizinha ou passe a vez."
        case .over: return ""
        }
    }

    @ViewBuilder private var controls: some View {
        if canPlay {
            switch table.phase {
            case .place:
                Picker("Tropas por clique", selection: $pack) {
                    Text("1 por clique").tag(1)
                    Text("5").tag(5)
                    Text("Todas").tag(0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Quantas tropas cada clique põe (1, 2, 3)")
                .disabled(table.mustExchange)
            case .occupy(_, _, let extra):
                amountPicker(0...extra)
                main("Levar \(amount)", "↩") { _ = play(.occupy(min(amount, extra))) }
            case .attack, .redeploy:
                if let origin, let destination {
                    amountPicker(1...max(1, table.movable(origin)))
                    Button { self.destination = nil } label: { Text("Voltar").fixedSize() }.buttonStyle(.glass)
                    main("Levar \(amount)", "↩") { move(from: origin, to: destination) }
                } else {
                    if table.phase == .attack, !table.isPeace {
                        Picker("Ação", selection: $tool) { ForEach(Tool.allCases, id: \.self) { Text($0.title).tag($0).help($0.note) } }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .fixedSize()
                            .help("Atacar lança uma vez (1). Insistir lança até conquistar ou restarem 3 tropas (2). Deslocar leva tropas e encerra os ataques (3).")
                            .onChange(of: tool) { clear() }
                    }
                    main("Passar a vez", "P") { _ = play(.endTurn) }
                }
            case .over: EmptyView()
            }
        }
    }

    private func main(_ title: String, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button {
            isFocused = true
            action()
        } label: {
            HStack(spacing: 6) {
                Text(title).monospacedDigit()
                Text(key).font(.caption).opacity(0.65).accessibilityHidden(true)
            }
            .fixedSize()
        }
        .buttonStyle(.glassProminent)
    }

    @ViewBuilder private func amountPicker(_ range: ClosedRange<Int>) -> some View {
        if range.lowerBound < range.upperBound {
            Slider(value: Binding { Double(min(max(amount, range.lowerBound), range.upperBound)) } set: { amount = Int($0.rounded()) },
                   in: Double(range.lowerBound)...Double(range.upperBound), step: 1) { Text("Tropas") }
                .labelsHidden()
                .frame(width: 130)
                .help("← e → mudam a quantidade")
        }
    }

    private var extras: some View {
        HStack(spacing: 2) {
            Toggle("Acelerar os outros", systemImage: "forward.fill", isOn: $isFast)
                .toggleStyle(.button)
                .help(isFast ? "Os outros jogam depressa (F)" : "Acelerar as jogadas dos outros (F)")
            Button("Acontecimentos", systemImage: "list.bullet") { isShowingNews.toggle() }
                .help("O que aconteceu (L)")
                .popover(isPresented: $isShowingNews, arrowEdge: .top) { NewsList(table: table) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    @ViewBuilder private var goalLine: some View {
        if let goals {
            // Em duas colunas cabem os seis, sem nada escondido.
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 2) {
                ForEach(Array(stride(from: 0, to: goals.count, by: 2)), id: \.self) { seat in
                    GridRow {
                        reveal(seat, goals)
                        if seat + 1 < goals.count { reveal(seat + 1, goals) }
                    }
                }
            }
        } else {
            HStack(spacing: 7) {
                Image(systemName: "scope").foregroundStyle(.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(ContendaText.goal(view.goal, table)).font(.callout.weight(.medium)).lineLimit(2).minimumScaleFactor(0.75)
                    if table.isAlive[me] { Text(ContendaText.progress(view.goal, table, seat: me)).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Seu objetivo: " + ContendaText.goal(view.goal, table))
            .accessibilityValue(table.isAlive[me] ? ContendaText.progress(view.goal, table, seat: me) : "")
            .help("Seu objetivo. Os outros não o veem.")
        }
    }

    private func reveal(_ seat: Int, _ goals: [Goal]) -> some View {
        Text("\(Text(ContendaText.name(seat)).fontWeight(.semibold))  \(Text(ContendaText.goal(goals[seat], table)).foregroundStyle(.secondary))")
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Cartas

    private var hand: some View {
        HStack(spacing: 4) {
            ForEach(view.hand, id: \.self) { card in
                CardChip(card: card, world: world, isMine: card < world.count && table.owner[card] == me, isPicked: picked.contains(card)) {
                    isFocused = true
                    if picked.remove(card) == nil { picked.insert(card) }
                }
                .disabled(!canPlay || !table.canExchange)
            }
            if canPlay, let cards = exchange {
                Button {
                    isFocused = true
                    _ = play(.exchange(cards))
                } label: {
                    Text("Trocar +\(ContendaCards.value(cards, options: table.options, exchanges: table.exchanges))").fixedSize()
                }
                .buttonStyle(.glassProminent)
                .help("Trocar três cartas por tropas (T)")
            }
        }
    }

    /// As três escolhidas, ou a melhor troca da mão se nada foi escolhido.
    private var exchange: [Int]? {
        guard table.canExchange else { return nil }
        guard picked.isEmpty else {
            let cards = picked.sorted()
            return ContendaCards.isSet(cards, in: world) ? cards : nil
        }
        func worth(_ cards: [Int]) -> Int {
            ContendaCards.value(cards, options: table.options, exchanges: table.exchanges) * 4
                + cards.count { $0 < world.count && table.owner[$0] == me } * 6 - cards.count { $0 >= world.count } * 5
        }
        return ContendaCards.sets(in: view.hand, world: world).max { worth($0) < worth($1) }
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.characters.lowercased() {
        case "f":
            isFast.toggle()
            return .handled
        case "l":
            isShowingNews.toggle()
            return .handled
        default: break
        }
        guard canPlay else { return .ignored }
        let isChoosingAmount = destination != nil || { if case .occupy = table.phase { true } else { false } }()
        switch press.key {
        case .leftArrow, .rightArrow, .upArrow, .downArrow:
            let isUp = press.key == .rightArrow || press.key == .upArrow
            if isChoosingAmount { changeAmount(isUp ? 1 : -1) } else { step(press.key) }
        case .return, .space:
            if case .occupy(_, _, let extra) = table.phase {
                _ = play(.occupy(min(amount, extra)))
            } else if let origin, let destination {
                move(from: origin, to: destination)
            } else if let cursor { act(cursor) } else { step(press.key) }
        case .escape:
            if destination != nil { destination = nil } else if origin != nil { origin = nil } else if !picked.isEmpty { picked = [] } else { return .ignored }
        default: return handleLetter(press.characters.lowercased())
        }
        return .handled
    }

    private func handleLetter(_ text: String) -> KeyPress.Result {
        switch (text, table.phase) {
        case ("1", .place), ("2", .place), ("3", .place): pack = ["1": 1, "2": 5, "3": 0][text]!
        case ("1", .attack), ("2", .attack), ("3", .attack):
            guard !table.isPeace else { return .ignored }
            tool = Tool(rawValue: Int(text)! - 1)!
            clear()
        case ("t", _): if let exchange { _ = play(.exchange(exchange)) }
        case ("p", .attack), ("p", .redeploy): _ = play(.endTurn)
        default: return .ignored
        }
        return .handled
    }

    private func changeAmount(_ step: Int) {
        let range = if case .occupy(_, _, let extra) = table.phase { 0...extra } else { 1...max(1, origin.map(table.movable) ?? 1) }
        amount = min(max(amount + step, range.lowerBound), range.upperBound)
    }

    /// Leva o cursor à terra mais próxima naquela direção.
    private func step(_ key: KeyEquivalent) {
        let centers = world.shape.centers
        guard let cursor else {
            // Começa na própria terra com mais tropas.
            self.cursor = origin ?? table.owner.indices.filter { table.owner[$0] == me }.max { table.troops[$0] < table.troops[$1] }
            return
        }
        let (dx, dy): (Double, Double) = switch key {
        case .leftArrow: (-1, 0)
        case .rightArrow: (1, 0)
        case .upArrow: (0, -1)
        default: (0, 1)
        }
        let start = centers[cursor]
        let next = centers.indices.compactMap { place -> (Int, Double)? in
            let (x, y) = (centers[place].x - start.x, centers[place].y - start.y), along = x * dx + y * dy, aside = abs(x * dy) + abs(y * dx)
            return along > 1.5 && aside < along * 1.8 ? (place, along + aside * 1.6) : nil
        }.min { $0.1 < $1.1 }?.0
        guard let next else { return }
        hovered = nil
        self.cursor = next
        AccessibilityNotification.Announcement("\(world.names[next]), \(ContendaText.troops(Int(table.troops[next])))").post()
    }
}

/// Uma carta pequena: a figura e a terra.
private struct CardChip: View {
    let card: Int
    let world: World
    let isMine: Bool
    let isPicked: Bool
    let toggle: () -> Void

    private var figure: Figure? { ContendaCards.figure(card, in: world) }
    private var name: String { card < world.count ? world.names[card] : "Curinga" }

    var body: some View {
        Button(action: toggle) {
            Image(systemName: figure?.symbol ?? "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ContendaStyle.ink)
                .frame(width: 27, height: 36)
                .background(Theme.cell, in: .rect(cornerRadius: 5))
                .overlay(alignment: .bottom) { if isMine { Capsule().fill(ContendaStyle.piece(0)).frame(width: 13, height: 3).padding(.bottom, 3) } }
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(isPicked ? Theme.selection : Theme.line, lineWidth: isPicked ? 2.5 : 1) }
                .offset(y: isPicked ? -3 : 0)
        }
        .buttonStyle(.plain)
        .help(figure.map { "\(name), \($0.name)\(isMine ? ". É sua: a troca põe 2 tropas nela" : "")" } ?? "Curinga: vale qualquer figura")
        .accessibilityLabel(figure.map { "Carta \(name), \($0.name)" } ?? "Curinga")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

/// Uma ficha por lugar, em uma linha só.
private struct PlayerStrip: View {
    let table: ContendaTable
    let isNarrow: Bool

    private var isTight: Bool { isNarrow && table.options.players > 4 }

    var body: some View {
        HStack(spacing: isTight ? 4 : 6) { ForEach(table.seats, id: \.self, content: chip) }.frame(height: 44)
    }

    private func chip(_ seat: Int) -> some View {
        let isTurn = table.turn == seat && !table.isOver, isAlive = table.isAlive[seat]
        return HStack(spacing: isTight ? 3 : 6) {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2), shape = ContendaStyle.token(seat, center, 7.5)
                context.fill(shape, with: .color(ContendaStyle.piece(seat)))
                context.stroke(shape, with: .color(.white.opacity(0.85)), lineWidth: 1)
            }
            .frame(width: isTight ? 17 : 20, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(ContendaText.name(seat)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).strikethrough(!isAlive)
                if isAlive {
                    // Com muita gente ou exércitos enormes, some o que cabe na dica.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            count("map.fill", table.lands(seat))
                            count("person.fill", table.army(seat))
                            if table.options.exchange != .none { count("rectangle.portrait.fill", table.cardCounts[seat]) }
                        }
                        HStack(spacing: 5) {
                            count("map.fill", table.lands(seat))
                            count("person.fill", table.army(seat))
                        }
                        Text("\(table.lands(seat)) · \(table.army(seat))").font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                    }
                } else {
                    Text("Eliminado").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, isTight ? 5 : 7)
        .frame(minWidth: 0, maxWidth: 210, maxHeight: .infinity)
        .background(ContendaStyle.panel.opacity(isAlive ? 1 : 0.5), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isTurn ? ContendaStyle.piece(seat) : Theme.line.opacity(0.5), lineWidth: isTurn ? 2.5 : 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(describe(seat))
        .help(describe(seat))
    }

    private func count(_ symbol: String, _ value: Int) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 8)).foregroundStyle(.secondary)
            Text("\(value)").font(.caption.monospacedDigit())
        }
        .fixedSize()
    }

    private func describe(_ seat: Int) -> String {
        guard table.isAlive[seat] else { return "\(ContendaText.name(seat)): fora da partida" }
        let income = table.income(seat), next = income.free + income.regional.reduce(0, +)
        return "\(ContendaText.name(seat)): \(ContendaText.lands(table.lands(seat))), \(ContendaText.troops(table.army(seat))), \(quantity(table.cardCounts[seat], "carta", "cartas")). Receberia \(ContendaText.troops(next)) agora."
    }
}

private struct NewsList: View {
    let table: ContendaTable

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(table.news.enumerated()), id: \.offset) { _, event in
                    let isStart = if case .began = event { true } else { false }
                    Text(ContendaText.line(event, table))
                        .font(.callout)
                        .fontWeight(isStart ? .semibold : .regular)
                        .foregroundStyle(isStart ? .primary : .secondary)
                        .padding(.top, isStart ? 5 : 0)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
        .frame(width: 330, height: 320)
    }
}
