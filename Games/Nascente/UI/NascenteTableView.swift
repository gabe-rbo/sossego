import NascenteRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Um botão da barra de baixo.
private struct Order: Identifiable {
    let id: Int
    let title: String
    let cost: Int?
    let help: String
    /// Nulo quando não dá para fazer agora.
    let move: NascenteMove?
    var kind: UnitKind?
}

/// Os povos, o mapa e a barra de baixo. Tudo sai da visão de quem olha.
struct NascenteTableView: View {
    let state: NascenteState
    let canPlay: Bool
    let play: (NascenteMove) -> Bool

    /// O que está escolhido. Uma tropa e uma vila podem dividir a mesma casa.
    private enum Pick {
        case troop(Troop)
        case village(Village)
        case land(Int)
    }

    @AppStorage(Pace.key) private var isFast = false
    @State private var selected: Int?
    /// Olha a casa, e não a tropa que está nela.
    @State private var prefersGround = false
    @State private var cursor: Int?
    @State private var hovered: Int?
    @State private var strike: Strike?
    @State private var isShowingNews = false
    @State private var isShowingSkills = false
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { space in
            let isNarrow = space.size.width < 800
            VStack(spacing: 8) {
                PeopleStrip(state: state)
                NascenteBoard(state: state, highlights: highlights, cursor: canPlay ? cursor : nil, hovered: $hovered, strike: strike, forecast: forecast, describe: describe, act: act)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                bar(isNarrow)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: canPlay) {
            clear()
            if !canPlay { isShowingSkills = false }
        }
        .onChange(of: state) { old, new in
            let news = News.fresh(from: old.news, to: new.news)
            if old.troops != new.troops || !news.isEmpty { strike = news.compactMap { if case .struck(let strike) = $0.event { strike } else { nil } }.last }
            if !news.isEmpty { AccessibilityNotification.Announcement(news.map { NascenteText.line($0.event, new) }.joined(separator: " ")).post() }
            // Desfazer, ou a tropa cair, pode deixar a escolha sem sentido.
            if pick == nil { clear() }
            // Depois do trabalho, a casa sem mais nada a oferecer solta a escolha.
            if case .land = pick, orders.isEmpty { clear() }
        }
    }

    // MARK: Escolha

    private var pick: Pick? {
        guard canPlay, state.phase == .act, let selected else { return nil }
        if !prefersGround, let troop = state.troop(at: selected), troop.owner == 0 { return .troop(troop) }
        if let village = state.village(at: selected) { return village.owner == 0 ? .village(village) : nil }
        return state.owner[selected] == 0 || NascenteRules.canPlace(.road, at: selected, state) ? .land(selected) : nil
    }

    private var isActing: Bool { canPlay && state.phase == .act }

    /// O que uma tropa ainda pode fazer nesta vez.
    private func isReady(_ troop: Troop) -> Bool {
        guard troop.owner == 0, !troop.hasStruck else { return false }
        return !state.targets(of: troop).isEmpty || (!troop.hasMoved && !state.reach(of: troop).isEmpty) || claim(of: troop) != nil
    }

    /// Fundar ou tomar a vila onde a tropa está.
    private func claim(of troop: Troop) -> NascenteMove? {
        [.found(troop.tile), .take(troop.tile)].first { NascenteRules.applying($0, to: state) != nil }
    }

    private var highlights: Highlights {
        var next = Highlights()
        guard isActing else {
            if canPlay, case .choose(let tile) = state.phase { next.selected = tile }
            return next
        }
        next.ready = Set(state.troops.filter(isReady).map(\.tile))
        next.workable = Set(state.terrain.indices.filter { tile in
            [Work.gather, .farm, .mine].contains { $0.cost <= state.food[0] && NascenteRules.canPlace($0, at: tile, state) }
        })
        switch pick {
        case .troop(let troop):
            next.selected = troop.tile
            next.reach = Set(state.reach(of: troop))
            next.targets = Set(state.targets(of: troop).map(\.tile))
        case .village(let village): next.selected = village.tile
        case .land(let tile): next.selected = tile
        case nil: break
        }
        return next
    }

    private func forecast(_ tile: Int) -> Strike? {
        guard case .troop(let troop) = pick, let target = state.targets(of: troop).first(where: { $0.tile == tile }) else { return nil }
        return state.forecast(troop, on: target)
    }

    private func act(_ tile: Int) {
        isFocused = true
        guard isActing else { return }
        if case .troop(let troop) = pick {
            if state.targets(of: troop).contains(where: { $0.tile == tile }) {
                if play(.strike(from: troop.tile, to: tile)) { clear() }
                return
            }
            if state.reach(of: troop).contains(tile) {
                // Quem chegou continua escolhido, para atacar ou fundar em seguida.
                if play(.step(from: troop.tile, to: tile)) { selected = tile }
                return
            }
        }
        if tile == selected {
            // Outro clique passa da tropa para a casa, e da casa para nada.
            prefersGround.toggle()
            if !prefersGround || pick == nil { clear() }
        } else {
            select(tile)
        }
    }

    private func select(_ tile: Int) {
        selected = tile
        // Uma tropa sem mais nada a fazer dá lugar à casa.
        prefersGround = state.troop(at: tile).map { $0.owner == 0 && !isReady($0) } ?? false
        if pick == nil { prefersGround = false }
        if pick == nil { selected = nil }
    }

    private func clear() {
        selected = nil
        prefersGround = false
    }

    private func run(_ order: Order) {
        isFocused = true
        guard let move = order.move, play(move) else { return }
        switch move {
        case .found, .take: prefersGround = true
        case .recruit: prefersGround = true
        default: break
        }
    }

    // MARK: Barra

    private func bar(_ isNarrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                if !state.isOver { purse }
                Text(sentence)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                if !state.isOver { skillsButton }
                if canPlay, state.phase == .act {
                    Button {
                        isFocused = true
                        _ = play(.endTurn)
                    } label: {
                        HStack(spacing: 6) {
                            Text("Passar a vez")
                            Text("P").font(.caption).opacity(0.85).accessibilityHidden(true)
                        }
                        .fixedSize()
                    }
                    .buttonStyle(.glassProminent)
                }
                extras
            }
            row(isNarrow).frame(height: 38)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(NascenteStyle.panel, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line.opacity(0.6)) }
    }

    private var purse: some View {
        HStack(spacing: 5) {
            Image(systemName: "basket.fill").foregroundStyle(NascenteStyle.earth)
            Text("\(state.food[0])").font(.title3.weight(.bold).monospacedDigit())
            Text("+\(state.income(0))").font(.callout.monospacedDigit()).foregroundStyle(Theme.quietInk)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(NascenteText.food(state.food[0])), mais \(state.income(0)) por vez")
        .help("Seus víveres, e quantos chegam no começo da sua vez")
    }

    private var skillsButton: some View {
        Button {
            isFocused = true
            isShowingSkills.toggle()
        } label: {
            HStack(spacing: 6) {
                Text("Saberes")
                Text("S").font(.caption).opacity(0.85).accessibilityHidden(true)
            }
            .fixedSize()
        }
        .buttonStyle(.glass)
        .popover(isPresented: $isShowingSkills, arrowEdge: .top) {
            SkillsPanel(state: state, canPlay: isActing) { skill in _ = play(.study(skill)) }
        }
    }

    private var extras: some View {
        HStack(spacing: 12) {
            Toggle("Acelerar os outros", systemImage: "forward.fill", isOn: $isFast)
                .toggleStyle(.button)
                .help(isFast ? "Os outros jogam depressa (F)" : "Acelerar as jogadas dos outros (F)")
            Button("Acontecimentos", systemImage: "list.bullet") { isShowingNews.toggle() }
                .help("O que você viu acontecer (L)")
                .popover(isPresented: $isShowingNews, arrowEdge: .top) { NewsList(state: state) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private var sentence: String {
        if case .over(let winners) = state.phase {
            return winners.contains(0) ? "Você venceu!" : winners.count > 1 ? "Empate entre os outros povos." : "Os \(NascenteText.name(winners[0], state)) venceram."
        }
        guard canPlay else { return state.news.last.map { NascenteText.line($0.event, state) } ?? "Os outros povos estão jogando." }
        if case .choose(let tile) = state.phase { return "Sua vila chegou ao nível \(state.village(at: tile)?.level ?? 2). O que ela ganha?" }
        switch pick {
        case .troop(let troop):
            let name = NascenteText.unit(troop.kind), health = "\(troop.health) de \(UnitKind.health) de vida"
            if case .found? = claim(of: troop) { return "\(name) em uma nascente: funde uma vila aqui." }
            if case .take? = claim(of: troop) { return "\(name) dentro da vila: tome-a para você." }
            if state.goods[troop.tile] == .spring, !troop.hasStruck { return "Fundar uma vila custa \(NascenteText.food(NascenteRules.foundingCost))." }
            if let village = state.village(at: troop.tile), village.owner > 0, !troop.hasStruck { return "Vila cercada: ela será sua na próxima vez, se \(name.lowercased()) aguentar." }
            if !isReady(troop) { return "\(name), \(health). Já fez o que podia." }
            return "\(name), \(health). " + (state.targets(of: troop).isEmpty ? "Para onde?" : "Ande ou ataque.")
        case .village(let village):
            let growth = village.needed.map { " (\(village.growth) de \($0) moradores)" } ?? "", isTaken = state.troop(at: village.tile) != nil
            return "\(village.isCapital ? "Capital" : "Vila"), nível \(village.level)\(growth). Tropas: \(state.supported(by: village.tile)) de \(village.capacity)." + (isTaken ? " Para recrutar, a de dentro precisa sair." : "")
        case .land(let tile): return ground(tile) + "."
        case nil:
            let ready = highlights.ready.count
            let can = ready > 0 ? "\(quantity(ready, "tropa pode agir", "tropas podem agir"))." : ""
            if let warning { return can.isEmpty ? warning : warning + " " + can }
            return ready > 0 ? can : "Nada mais a mover. Gaste os víveres ou passe a vez."
        }
    }

    /// O que não pode passar despercebido no começo da vez: vilas cercadas e vilas perdidas.
    private var warning: String? {
        let besieged = state.villages.filter { $0.owner == 0 && state.isBesieged($0) }
        if besieged.contains(where: \.isCapital) { return "Sua capital está cercada! Derrube o invasor agora, ou seu povo cai." }
        if !besieged.isEmpty { return besieged.count == 1 ? "Uma vila sua está cercada." : "\(besieged.count) vilas suas estão cercadas." }
        // Só o que houve desde a minha última vez: a lista também guarda o resto da rodada passada.
        let players = state.options.players, mine = (players - state.first) % players
        let losses = state.news.filter { news in
            guard case .took(let seat, from: 0, _) = news.event else { return false }
            let place = (seat - state.first + players) % players
            return news.round == state.round ? place < mine : place > mine
        }
        return losses.isEmpty ? nil : losses.count == 1 ? NascenteText.line(losses[0].event, state) : "Você perdeu \(losses.count) vilas."
    }

    private func ground(_ tile: Int) -> String {
        var text = NascenteText.terrain(state.terrain[tile])
        if let goods = NascenteText.goods(state.goods[tile]) { text += " com \(goods)" }
        if let work = state.works[tile] { text += ", \(NascenteText.work(work).lowercased())" }
        if state.roads.contains(tile) { text += ", estrada" }
        return text
    }

    @ViewBuilder private func row(_ isNarrow: Bool) -> some View {
        let orders = orders
        if case .choose(let tile) = state.phase, canPlay, let village = state.village(at: tile) {
            HStack(spacing: 8) {
                ForEach(Array(Reward.choices(level: village.level).enumerated()), id: \.element) { index, reward in
                    let text = NascenteText.reward(reward)
                    Button {
                        isFocused = true
                        _ = play(.choose(reward))
                    } label: {
                        HStack(spacing: 7) {
                            Text("\(index + 1)").font(.caption).opacity(0.85).accessibilityHidden(true)
                            Text("\(Text(text.title).fontWeight(.semibold))  \(text.note)").lineLimit(1).minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: 330)
                    }
                    .buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !orders.isEmpty {
            HStack(spacing: 6) { ForEach(orders) { order in chip(order, isNarrow: isNarrow && orders.count > 5) } }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(hint).font(.callout).foregroundStyle(Theme.quietInk).lineLimit(2).minimumScaleFactor(0.92).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chip(_ order: Order, isNarrow: Bool) -> some View {
        Button { run(order) } label: {
            HStack(spacing: 4) {
                if let kind = order.kind {
                    Canvas { context, size in NascenteStyle.drawFigure(context, kind, at: CGPoint(x: size.width / 2, y: size.height / 2), size: 6.5, color: NascenteStyle.ink) }.frame(width: 17, height: 17)
                }
                Text(order.title).font(isNarrow ? .caption : .callout).lineLimit(1)
                if let cost = order.cost { Text("\(cost)").font((isNarrow ? Font.caption : .callout).weight(.bold).monospacedDigit()) }
            }
            .fixedSize()
        }
        .buttonStyle(.glass)
        .controlSize(isNarrow ? .small : .regular)
        .disabled(order.move == nil)
        .help(order.help + (order.id < 9 ? " (\(order.id + 1))" : ""))
        .accessibilityLabel(order.title + (order.cost.map { ", \(NascenteText.food($0))" } ?? ""))
        .accessibilityHint(order.help)
    }

    /// O que está sob o ponteiro ou o cursor, ou uma dica.
    private var hint: String {
        if let tile = hovered ?? (canPlay ? cursor : nil), state.terrain[tile] != .unknown { return describe(tile) }
        if state.isOver { return "O mapa inteiro está à vista. Passe o ponteiro sobre uma casa para saber o que há nela." }
        guard canPlay else { return " " }
        if case .land(let tile) = pick {
            let missing: Skill? = switch state.goods[tile] {
            case .soil: .farming
            case .ore: .mining
            case .fish: .fishing
            default: nil
            }
            if let missing, !state.knows(missing, 0) { return "Para usar esta casa é preciso aprender \(NascenteText.skill(missing))." }
            return "Nada a fazer nesta casa agora."
        }
        if state.round == 1 { return "Leve tropas às nascentes, as gotas azuis, para fundar vilas. O sinal de mais marca o que dá para colher." }
        return "Clique em uma tropa, em uma vila ou em uma casa do seu território."
    }

    private var orders: [Order] {
        guard isActing else { return [] }
        let food = state.food[0]
        var result: [Order] = []
        func add(_ title: String, _ cost: Int?, _ help: String, _ move: NascenteMove, _ isPossible: Bool, _ kind: UnitKind? = nil) {
            result.append(Order(id: result.count, title: title, cost: cost, help: help, move: isPossible ? move : nil, kind: kind))
        }
        func offer(_ work: Work, at tile: Int) {
            guard NascenteRules.canPlace(work, at: tile, state) else { return }
            let yield = work == .market ? "Rende \(NascenteText.food(state.marketIncome(at: tile))) por vez com as roças e minas vizinhas de agora" : NascenteText.effect(work)
            add(NascenteText.work(work, state.goods[tile]), work.cost, yield, .work(work, at: tile), work.cost <= food)
        }
        switch pick {
        case .troop(let troop):
            if let move = claim(of: troop) {
                if case .found = move { add("Fundar vila", NascenteRules.foundingCost, "Uma vila nova, com as casas em volta", move, true) } else { add("Tomar a vila", nil, "A vila e o território dela passam a ser seus", move, true) }
            }
            offer(.road, at: troop.tile)
        case .village(let village):
            let isFull = state.supported(by: village.tile) >= village.capacity, isTaken = state.troop(at: village.tile) != nil
            for kind in UnitKind.allCases where kind.skill.map({ state.knows($0, 0) }) ?? true {
                let why = isTaken ? " Tire a tropa que está na vila primeiro." : isFull ? " Esta vila já sustenta todas as tropas que pode." : ""
                add(NascenteText.unit(kind), kind.stats.cost, NascenteText.describe(kind) + why, .recruit(kind, at: village.tile), !isFull && !isTaken && kind.stats.cost <= food, kind)
            }
            offer(.feast, at: village.tile)
            offer(.wall, at: village.tile)
        case .land(let tile): for work in [Work.gather, .farm, .mine, .market, .road] { offer(work, at: tile) }
        case nil: break
        }
        return result
    }

    /// Uma casa em palavras, para a dica e para o VoiceOver.
    private func describe(_ tile: Int) -> String {
        guard state.terrain[tile] != .unknown else { return "Não descoberta" }
        var parts = [ground(tile)]
        if let village = state.village(at: tile) {
            let owner = village.owner < 0 ? "Vila sem povo" : village.owner == 0 ? "Sua vila" : "Vila dos \(NascenteText.name(village.owner, state))"
            parts.append("\(owner), nível \(village.level)" + (village.isCapital ? ", capital" : "") + (village.hasWall ? ", com muralha" : ""))
        } else if state.owner[tile] >= 0 {
            parts.append(state.owner[tile] == 0 ? "Território seu" : "Território dos \(NascenteText.name(Int(state.owner[tile]), state))")
        }
        if let troop = state.troop(at: tile) {
            parts.append("\(NascenteText.unit(troop.kind)) \(troop.owner == 0 ? "seu" : "dos \(NascenteText.name(troop.owner, state))"), \(troop.health) de \(UnitKind.health) de vida" + (isActing && isReady(troop) ? ", pode agir" : ""))
        }
        if case .troop(let troop) = pick {
            if let result = forecast(tile) { parts.append(result.killsDefender ? "Atacar derruba" : "Atacar tira \(result.damage) e leva \(result.answer)") } else if state.reach(of: troop).contains(tile) { parts.append("Dá para ir até aqui") }
        }
        return parts.joined(separator: ". ") + "."
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let text = press.characters.lowercased()
        switch text {
        case "f": isFast.toggle(); return .handled
        case "l": isShowingNews.toggle(); return .handled
        case "s" where !state.isOver: isShowingSkills.toggle(); return .handled
        default: break
        }
        guard canPlay, !state.isOver else { return .ignored }
        if let digit = Int(text), digit > 0 {
            if case .choose(let tile) = state.phase, let village = state.village(at: tile) {
                let choices = Reward.choices(level: village.level)
                guard digit <= choices.count else { return .ignored }
                _ = play(.choose(choices[digit - 1]))
                return .handled
            }
            guard digit <= orders.count else { return .ignored }
            run(orders[digit - 1])
            return .handled
        }
        switch press.key {
        case .leftArrow, .rightArrow, .upArrow, .downArrow: step(press.key)
        case .return, .space: if let cursor { act(cursor) } else { step(press.key) }
        case .tab: advance(press.modifiers.contains(.shift) ? -1 : 1)
        case .escape:
            guard selected != nil else { return .ignored }
            clear()
        default:
            // Com Shift, o Tab chega como outro caractere.
            if press.characters == "\u{19}" { advance(-1); return .handled }
            guard text == "p", state.phase == .act else { return .ignored }
            _ = play(.endTurn)
        }
        return .handled
    }

    /// Passa à próxima tropa que ainda pode agir; sem nenhuma, às vilas.
    private func advance(_ direction: Int) {
        guard isActing else { return }
        var stops = state.troops.filter(isReady).map(\.tile)
        let isTroop = !stops.isEmpty
        if stops.isEmpty { stops = state.villages.filter { $0.owner == 0 }.map(\.tile) }
        guard !stops.isEmpty else { return }
        let index = (selected ?? cursor).flatMap(stops.firstIndex)
        let next = stops[((index ?? (direction > 0 ? -1 : 0)) + direction + stops.count) % stops.count]
        (selected, prefersGround, cursor, hovered) = (next, !isTroop, next, nil)
        AccessibilityNotification.Announcement(describe(next)).post()
    }

    /// Leva o cursor à casa vizinha. Para cima e para baixo, as fileiras desencontradas alternam o lado.
    private func step(_ key: KeyEquivalent) {
        guard let cursor else {
            self.cursor = selected ?? state.villages.first { $0.owner == 0 && $0.isCapital }?.tile ?? state.grid.count / 2
            hovered = nil
            return
        }
        let width = state.grid.width, row = cursor / width, column = cursor % width
        let next: (Int, Int) = switch key {
        case .leftArrow: (row, column - 1)
        case .rightArrow: (row, column + 1)
        case .upArrow: (row - 1, column)
        default: (row + 1, column)
        }
        guard (0..<state.grid.height).contains(next.0), (0..<width).contains(next.1) else { return }
        hovered = nil
        self.cursor = next.0 * width + next.1
        AccessibilityNotification.Announcement(describe(next.0 * width + next.1)).post()
    }
}

/// Uma ficha por povo, em uma linha só. Tudo nela é público.
private struct PeopleStrip: View {
    let state: NascenteState

    var body: some View {
        HStack(spacing: 6) { ForEach(state.seats, id: \.self, content: chip) }.frame(height: 44)
    }

    private func chip(_ seat: Int) -> some View {
        let isTurn = state.turn == seat && !state.isOver, isAlive = state.isAlive[seat]
        return HStack(spacing: 7) {
            Canvas { context, size in
                let shape = NascenteStyle.token(seat, CGPoint(x: size.width / 2, y: size.height / 2), 7.5)
                context.fill(shape, with: .color(NascenteStyle.people(seat)))
                context.stroke(shape, with: .color(NascenteStyle.onPeople), lineWidth: 1)
            }
            .frame(width: 20, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(NascenteText.name(seat, state)).font(.caption.weight(.semibold)).lineLimit(1).strikethrough(!isAlive)
                if isAlive {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Theme.quietInk)
                        Text("\(state.prestige[seat])").font(.caption.monospacedDigit())
                    }
                    .fixedSize()
                } else {
                    Text("Fora").font(.caption).foregroundStyle(Theme.quietInk)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 0, maxWidth: 210, maxHeight: .infinity)
        .background(NascenteStyle.panel.opacity(isAlive ? 1 : 0.5), in: .rect(cornerRadius: 10, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isTurn ? NascenteStyle.people(seat) : Theme.line.opacity(0.5), lineWidth: isTurn ? 2.5 : 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(describe(seat))
        .help(describe(seat))
    }

    private func describe(_ seat: Int) -> String {
        let name = NascenteText.name(seat, state), people = seat == 0 ? "Você, dos \(NascenteText.people(state.origin[0]))" : name
        guard state.isAlive[seat] else { return "\(people): fora da partida" }
        let count = state.villageCount(seat), villages = quantity(count, "vila", "vilas")
        return "\(people): \(state.prestige[seat]) de prestígio, \(villages)\(seat == 0 || state.isOver ? "" : " que você conhece")"
    }
}

/// Os doze saberes, em quatro ramos.
private struct SkillsPanel: View {
    let state: NascenteState
    let canPlay: Bool
    let study: (Skill) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Saberes").font(.headline)
                Spacer()
                Text(state.lessons[0] > 0 ? "\(NascenteText.food(state.food[0])) · \(quantity(state.lessons[0], "saber", "saberes")) pela metade" : NascenteText.food(state.food[0])).foregroundStyle(Theme.quietInk)
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(0..<4, id: \.self) { branch in
                    VStack(spacing: 6) {
                        Text(NascenteText.branches[branch]).font(.caption.weight(.semibold)).foregroundStyle(Theme.quietInk)
                        ForEach(Skill.allCases.filter { $0.branch == branch }, id: \.self, content: cell)
                    }
                }
            }
            Text("Cada saber fica mais caro a cada vila sua, e pede o de cima.").font(.caption).foregroundStyle(Theme.quietInk)
        }
        .padding(14)
        .frame(width: 620)
    }

    private func cell(_ skill: Skill) -> some View {
        let isKnown = state.knows(skill, 0), cost = state.cost(of: skill, for: 0), isOpen = state.canStudy(skill, 0)
        return Button { study(skill) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(NascenteText.skill(skill)).font(.callout.weight(.semibold))
                    Spacer(minLength: 0)
                    if isKnown { Image(systemName: "checkmark").font(.caption.weight(.bold)) } else { Text("\(cost)").font(.callout.weight(.bold).monospacedDigit()) }
                }
                Text(NascenteText.effect(skill)).font(.caption).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isKnown ? NascenteStyle.onPeople : isOpen ? Theme.ink : Theme.faintInk)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isKnown ? NascenteStyle.people(0) : Theme.cell, in: .rect(cornerRadius: 8, style: .continuous))
            .overlay {
                let isReady = canPlay && isOpen && cost <= state.food[0]
                RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(isReady ? Theme.selection : Theme.line, lineWidth: isReady ? 2 : 1)
            }
            .contentShape(.rect)
        }
        // O estilo comum apaga o que está desligado, e aqui tudo precisa ser lido.
        .buttonStyle(Undimmed())
        .disabled(!canPlay || !isOpen || cost > state.food[0])
        .accessibilityLabel("\(NascenteText.skill(skill)): \(NascenteText.effect(skill)). " + (isKnown ? "Você já sabe." : "Custa \(NascenteText.food(cost))." + (isOpen ? "" : " Falta \(skill.parent.map(NascenteText.skill) ?? "").")))
    }
}

private struct Undimmed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1) }
}

private struct NewsList: View {
    let state: NascenteState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                if state.news.isEmpty { Text("Nada aconteceu à sua vista nas últimas rodadas.").foregroundStyle(Theme.quietInk) }
                ForEach(Array(state.news.enumerated()), id: \.offset) { index, news in
                    if index == 0 || state.news[index - 1].round != news.round { Text("Rodada \(news.round)").font(.callout.weight(.semibold)).padding(.top, index == 0 ? 0 : 6) }
                    Text(NascenteText.line(news.event, state)).font(.callout).foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
        .frame(width: 330, height: 300)
    }
}
