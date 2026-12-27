import MutiraoRules
import SuiteCore
import SuiteUI
import SwiftUI

typealias Move = MutiraoRules.Move

struct MutiraoTableView: View {
    let state: MutiraoRules.State
    let canPlay: Bool
    let play: (Move) -> Void

    private enum Mode: Equatable { case none, sharing, giving(Card), lifting(City), aid(Aid) }

    @State private var mode = Mode.none
    @State private var selected: City?
    /// O que falta de uma caminhada de várias ações. Em sala, cada passo espera a mesa confirmar o anterior.
    @State private var walk: [Move] = []
    @State private var showsHands = false
    @State private var showsThreats = false
    @FocusState private var isFocused: Bool

    private var me: Int { state.hero }
    private var here: City { state.places[me] }
    private var isDiscarding: Bool { canPlay && state.phase == .discard(me) }
    private var isActing: Bool { canPlay && state.phase == .act }
    private var legal: [Move] { canPlay ? MutiraoRules.legalMoves(in: state) : [] }

    var body: some View {
        GeometryReader { space in table(space.size) }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onAppear { isFocused = true }
            .onKeyPress(phases: .down, action: handleKey)
            .onChange(of: state.phase) { reset() }
            .onChange(of: state.turn) { reset() }
            .onChange(of: state.places) { selected = nil }
            .onChange(of: Moment(events: state.log.count, canPlay: canPlay)) { keepWalking() }
            .onChange(of: state.log.count) { old, new in
                guard new > old else { return }
                AccessibilityNotification.Announcement(state.log[old...].map(state.text).joined(separator: " ")).post()
            }
    }

    private struct Moment: Equatable {
        let events: Int
        let canPlay: Bool
    }

    private func reset() {
        mode = .none
        selected = nil
        walk = []
    }

    private func keepWalking() {
        guard canPlay, !walk.isEmpty else { return }
        let move = walk.removeFirst()
        if legal.contains(move) { play(move) } else { walk = [] }
    }

    private func table(_ size: CGSize) -> some View {
        let isNarrow = size.width < 690
        return Group {
            if isNarrow {
                VStack(spacing: 6) {
                    status
                    if showsHands { ScrollView { hands }.fadesCutLines().frame(maxHeight: .infinity) } else {
                        MutiraoMap(state: state, size: CGSize(width: size.width, height: max(150, size.height - 186)), open: open, selected: selected, choose: choose)
                        ViewThatFits(in: .vertical) {
                            stage(isTight: true)
                            ScrollView { stage(isTight: true) }.fadesCutLines()
                        }
                        .frame(maxHeight: .infinity)
                    }
                    HStack(spacing: 4) {
                        if isDiscarding, mode == .none { Spacer() } else {
                            ViewThatFits(in: .horizontal) {
                                hand(isBig: true)
                                hand(isBig: false)
                                Wrap(spacing: 3) { ForEach(state.hands[me], id: \.self) { chip($0, me, isBig: false) } }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        iconButton(showsHands ? "map" : "person.3.fill", showsHands ? "Mapa (M)" : "Cartas de todos (M)") { showsHands.toggle() }
                    }
                    .frame(height: 28)
                }
            } else {
                let side: CGFloat = size.width > 900 ? 320 : 276
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        status
                        MutiraoMap(state: state, size: CGSize(width: size.width - side - 12, height: size.height - 34), open: open, selected: selected, choose: choose)
                    }
                    // O que há para fazer fica sempre à vista: primeiro some a história, depois as mãos passam a rolar.
                    ViewThatFits(in: .vertical) {
                        VStack(spacing: 10) {
                            hands
                            stage(isTight: false)
                            history
                        }
                        VStack(spacing: 10) {
                            hands
                            stage(isTight: false)
                            Spacer(minLength: 0)
                        }
                        VStack(spacing: 10) {
                            ScrollView { hands }.fadesCutLines()
                            stage(isTight: false)
                        }
                    }
                    .frame(width: side)
                }
            }
        }
    }

    // MARK: Placar

    /// Com os nomes de cada número, se couberem; senão, cada vez mais junto.
    private var status: some View {
        ViewThatFits(in: .horizontal) {
            status(hasTitles: true, spacing: 8, padding: 6)
            status(hasTitles: false, spacing: 5, padding: 6)
            status(hasTitles: false, spacing: 2, padding: 3)
        }
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .frame(height: 26)
    }

    private func status(hasTitles: Bool, spacing: CGFloat, padding: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(Disease.allCases, id: \.self) { disease in
                let remedy = state.remedies[disease.rawValue], total = state.total(disease)
                HStack(spacing: 3) {
                    Mark(disease: disease).fill(MutiraoStyle.color(disease)).frame(width: 11, height: 11)
                    Text("\(total)").monospacedDigit().foregroundStyle(total > 18 ? MutiraoStyle.danger : Theme.ink)
                    if remedy != .none {
                        Image(systemName: remedy == .erased ? "checkmark.seal.fill" : "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.done)
                    }
                }
                .modifier(Tag(padding: padding))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(disease.name): \(quantity(total, "caso", "casos")), \(remedy == .none ? "sem cura" : remedy == .found ? "com cura" : "acabou")")
                .help("\(disease.name.capitalizedFirst): \(total) de \(MutiraoRules.State.casesPerDisease) casos, \(remedy == .none ? "sem cura" : remedy == .found ? "com cura" : "acabou de vez"). Passar de \(MutiraoRules.State.casesPerDisease) perde a partida.")
            }
            Spacer(minLength: 0)
            meter(padding, "burst.fill", "\(state.outbreaks)/\(MutiraoRules.State.maxOutbreaks)", hasTitles ? "surtos" : nil, state.outbreaks >= 6,
                  "Surtos: \(state.outbreaks). Com \(MutiraoRules.State.maxOutbreaks), a partida está perdida.")
            Button { showsThreats = true } label: {
                meter(padding, "aqi.medium", "\(state.isCalm ? 0 : state.rate)", hasTitles ? "por vez" : nil, false,
                      "Contágio: \(state.rate) cidades por vez. Clique para ver quais podem sair (I).")
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showsThreats) { ThreatList(state: state) }
            meter(padding, "exclamationmark.triangle.fill", "\(state.epidemics)/\(state.options.epidemics)", hasTitles ? "epidemias" : nil, false,
                  "Epidemias: \(state.epidemics) de \(state.options.epidemics) já vieram.")
            meter(padding, "rectangle.stack.fill", "\(state.cardsLeft)", hasTitles ? "cartas" : nil, state.cardsLeft < 10,
                  "Cartas no monte: \(state.cardsLeft). Se faltar carta para comprar, a partida está perdida.")
        }
    }

    private func meter(_ padding: CGFloat, _ symbol: String, _ value: String, _ title: String?, _ isBad: Bool, _ help: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11))
            Text(value).monospacedDigit()
            if let title { Text(title).fontWeight(.regular).lineLimit(1) }
        }
        .foregroundStyle(isBad ? MutiraoStyle.danger : Theme.ink)
        .modifier(Tag(padding: padding))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(help)
        .help(help)
    }

    private struct Tag: ViewModifier {
        let padding: CGFloat

        func body(content: Content) -> some View {
            content.fixedSize().padding(.horizontal, padding).frame(height: 24).background(MutiraoStyle.panel, in: .rect(cornerRadius: 7, style: .continuous))
        }
    }

    // MARK: Mãos

    private func hand(isBig: Bool) -> some View {
        HStack(spacing: isBig ? 4 : 3) { ForEach(state.hands[me], id: \.self) { chip($0, me, isBig: isBig) } }
    }

    private var hands: some View {
        VStack(spacing: 6) {
            ForEach(0..<state.players, id: \.self) { seat in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        RoleBadge(role: state.roles[seat], size: 19, isMine: seat == me)
                        Text(state.name(seat)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        if state.name(seat) != state.roles[seat].name {
                            Text(state.roles[seat].name).font(.system(size: 11)).foregroundStyle(Theme.faintInk).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text(state.places[seat].name).font(.system(size: 11)).foregroundStyle(Theme.faintInk).lineLimit(1)
                    }
                    .help(state.roles[seat].power)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(state.name(seat)), \(state.roles[seat].name), em \(state.places[seat].name)\(state.decider == seat ? ", na vez" : ""). \(state.roles[seat].power)")
                    if !state.hands[seat].isEmpty {
                        Wrap(spacing: 3) { ForEach(state.hands[seat], id: \.self) { chip($0, seat, isBig: false) } }
                    }
                }
                .padding(7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MutiraoStyle.panel, in: .rect(cornerRadius: 9, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(state.decider == seat ? Theme.selection : .clear, lineWidth: 2) }
            }
        }
    }

    private func chip(_ card: Card, _ seat: Int, isBig: Bool) -> some View {
        Button {
            isFocused = true
            if seat == me, isDiscarding, card.aid == nil { return play(.discard(card)) }
            if let city = card.city { selected = selected == city ? nil : city } else if let aid = card.aid, seat == me, canPlay { mode = mode == .aid(aid) ? .none : .aid(aid) }
        } label: {
            CardChip(card: card, isBig: isBig, isOn: card.city.map { $0 == selected } ?? (seat == me && mode == .aid(card.aid!)))
        }
        .buttonStyle(.plain)
    }

    // MARK: O que fazer

    private var open: Set<City> {
        guard canPlay else { return [] }
        if case .aid(let aid) = mode {
            return Set(legal.compactMap { if case .aid(aid, let city) = $0 { city } else { nil } })
        }
        guard isActing, state.actions > 0 else { return [] }
        return Set(legal.compactMap {
            switch $0 {
            case .drive(let city), .shuttle(let city): city
            default: nil
            }
        })
    }

    private func stage(isTight: Bool) -> some View {
        VStack(spacing: 7) {
            Text(prompt).font(isTight ? .callout.weight(.semibold) : .headline).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if isTight, isDiscarding, mode == .none { Wrap(spacing: 5, isCentered: true) { ForEach(state.hands[me], id: \.self) { chip($0, me, isBig: true) } } }
            if canPlay { choices(isTight) }
            if isTight {
                VStack(spacing: 0) {
                    ForEach(Array(news.suffix(canPlay ? 1 : 4).enumerated()), id: \.offset) { _, event in
                        Text(state.text(event)).foregroundStyle(isBad(event) ? MutiraoStyle.danger : Theme.ink).lineLimit(2)
                    }
                }
                .font(.system(size: 11))
                .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var prompt: String {
        let isMany = state.options.partners == .person
        switch (state.phase, mode) {
        case (.over, _): return "Fim da partida."
        case (_, .aid(let aid)) where canPlay: return "\(aid.name). \(aid.power)\(aid.needsCity ? " Escolha a cidade no mapa." : "")"
        case (_, .sharing) where canPlay: return "Qual carta passa de mão?"
        case (_, .giving(let card)) where canPlay: return "Passar \(card.name) a quem?"
        case (_, .lifting(let city)) where canPlay: return "Voar a \(city.name) gastando qual carta?"
        case (.act, _) where canPlay:
            let who = isMany ? "\(state.name(me)): " : "Sua vez: "
            return state.actions == 0 ? "\(who)agora compre duas cartas." : who + quantity(state.actions, "ação", "ações") + "."
        case (.discard(let seat), _):
            return canPlay ? "\(isMany ? state.name(seat) : "Você") tem cartas demais. Clique em uma para descartar, ou use uma ajuda." : "\(state.name(seat)) escolhe o que descartar."
        case (.infect, _) where canPlay: return "Falta o contágio: \(state.isCalm ? "a noite é tranquila" : "\(state.rate) cidades adoecem")."
        default: return "\(state.turnTitle(state.turn))."
        }
    }

    private struct Choice: Identifiable {
        let id: String
        let title: String
        var symbol: String?
        var disease: Disease?
        var key: String?
        var isMain = false
        let run: () -> Void
    }

    private func option(_ move: Move, _ title: String, symbol: String? = nil, disease: Disease? = nil, key: String? = nil, isMain: Bool = false) -> Choice {
        Choice(id: "\(move)", title: title, symbol: symbol, disease: disease, key: key, isMain: isMain) { play(move) }
    }

    /// Tudo o que dá para fazer agora, com a tecla de cada coisa.
    private var options: [Choice] {
        guard canPlay else { return [] }
        let moves = legal, back = Choice(id: "voltar", title: "Voltar", key: "esc") { reset() }
        switch mode {
        case .aid(let aid):
            if case .discard = state.phase {
                let use = aid.needsCity || !moves.contains(.aid(aid, nil)) ? [] : [option(.aid(aid, nil), "Usar", symbol: aid.symbol, key: "return", isMain: true)]
                return use + [option(.discard(Card(aid)), "Descartar", symbol: "trash"), back]
            }
            return (moves.contains(.aid(aid, nil)) ? [option(.aid(aid, nil), "Usar", symbol: aid.symbol, key: "return", isMain: true)] : []) + [back]
        case .sharing:
            var list: [Choice] = [], seen: Set<Card> = []
            for move in shares {
                let key = "\(list.count + 1)"
                switch move {
                case .give(let card, _):
                    guard seen.insert(card).inserted else { continue }
                    let others = givings(card)
                    if others.count == 1 { list.append(option(move, "Dar \(card.name)", disease: card.disease, key: key)) } else {
                        list.append(Choice(id: "dar \(card.rawValue)", title: "Dar \(card.name)…", disease: card.disease, key: key) { mode = .giving(card) })
                    }
                case .take(let card, _): list.append(option(move, "Pegar \(card.name)", disease: card.disease, key: key))
                default: continue
                }
            }
            return list + [back]
        case .giving(let card):
            return givings(card).enumerated().compactMap { index, move in
                guard case .give(_, let other) = move else { return nil }
                return option(move, state.name(other), symbol: state.roles[other].symbol, key: "\(index + 1)")
            } + [back]
        case .lifting(let city):
            return lifts(to: city, moves).enumerated().map { index, card in
                option(.lift(city, card), card.name, disease: card.disease, key: "\(index + 1)")
            } + [back]
        case .none: break
        }
        if state.phase == .infect { return [option(.infect, "Contágio", symbol: "aqi.medium", key: "espaço", isMain: true)] }
        guard state.phase == .act else { return [] }
        var list: [Choice] = []
        if let selected, selected != here { list += ways(to: selected, moves) }
        let isHome = list.isEmpty
        let sick = Disease.allCases.filter { moves.contains(.treat($0)) }
        for disease in Disease.allCases where moves.contains(.cure(disease)) {
            list.append(option(.cure(disease), "Achar a cura da \(disease.name)", disease: disease, key: "C", isMain: true))
        }
        for disease in sick { list.append(option(.treat(disease), "Tratar", disease: disease, key: sick.count == 1 ? "T" : "\(disease.rawValue + 1)")) }
        if moves.contains(.build) { list.append(option(.build, state.roles[me] == .builder ? "Erguer posto" : "Posto, gastando \(here.name)", symbol: "house.fill", key: "P")) }
        if !shares.isEmpty { list.append(Choice(id: "passar", title: "Passar carta…", symbol: "arrow.left.arrow.right", key: "G") { mode = .sharing }) }
        list.append(option(.draw, state.actions == 0 ? "Comprar cartas" : "Parar e comprar", symbol: "rectangle.stack.fill", key: "espaço", isMain: state.actions == 0 && isHome))
        return list
    }

    private var shares: [Move] {
        legal.filter { move in
            switch move {
            case .give, .take: true
            default: false
            }
        }
    }

    private func givings(_ card: Card) -> [Move] {
        shares.filter { if case .give(card, _) = $0 { true } else { false } }
    }

    /// Os jeitos de ir a uma cidade que não está ao lado.
    private func ways(to city: City, _ moves: [Move]) -> [Choice] {
        var list: [Choice] = []
        if let route = state.route(to: city), route.count <= state.actions {
            list.append(Choice(id: "andar", title: "\(city.name): \(quantity(route.count, "ação", "ações"))", symbol: "figure.walk", key: "return", isMain: true) {
                walk = route
                keepWalking()
            })
        }
        if moves.contains(.fly(city)) { list.append(option(.fly(city), "Voar, gastando \(city.name)", symbol: "airplane", key: "V")) }
        if moves.contains(.charter(city)) { list.append(option(.charter(city), "Voar, gastando \(here.name)", symbol: "airplane.departure", key: "F")) }
        if !lifts(to: city, moves).isEmpty {
            list.append(Choice(id: "piloto", title: "Voar com outra carta…", symbol: "airplane", key: "L") { mode = .lifting(city) })
        }
        return list
    }

    /// As cartas que só o piloto pode gastar para ir a esta cidade.
    private func lifts(to city: City, _ moves: [Move]) -> [Card] {
        moves.compactMap { move in
            guard case .lift(city, let card) = move, card != Card(city), card != Card(here) else { return nil }
            return card
        }
    }

    private func choices(_ isTight: Bool) -> some View {
        Wrap(spacing: 5, isCentered: true) {
            ForEach(options) { choice in
                Button {
                    choice.run()
                    isFocused = true
                } label: {
                    HStack(spacing: 4) {
                        if let disease = choice.disease { Mark(disease: disease).fill(choice.isMain ? MutiraoStyle.panel : MutiraoStyle.color(disease)).frame(width: 10, height: 10) }
                        if let symbol = choice.symbol { Image(systemName: symbol).font(.system(size: 11)) }
                        Text(choice.title).lineLimit(1)
                        if let key = choice.key, !isTight { KeyMark(key) }
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(choice.isMain ? MutiraoStyle.panel : Theme.ink)
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(choice.isMain ? Theme.ink : MutiraoStyle.paper, in: .rect(cornerRadius: 8, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(choice.isMain ? .clear : Theme.line, lineWidth: 1) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.disease.map { choice.title == "Tratar" ? "Tratar \($0.name)" : choice.title } ?? choice.title)
            }
        }
    }

    // MARK: O que aconteceu

    /// Andar pouco importa depois que passou.
    private var news: [MutiraoEvent] { state.log.filter { if case .moved(_, _, .road) = $0 { false } else { true } } }

    private func isBad(_ event: MutiraoEvent) -> Bool {
        switch event {
        case .epidemic, .outbreak: true
        default: false
        }
    }

    /// Do mais novo ao mais antigo.
    private var history: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(state.log.suffix(60).reversed().enumerated()), id: \.offset) { _, event in
                    Text(state.text(event))
                        .fontWeight(isBad(event) ? .semibold : .regular)
                        .foregroundStyle(isBad(event) ? MutiraoStyle.danger : Theme.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
        .fadesCutLines()
        .frame(minHeight: 60, idealHeight: 60, maxHeight: .infinity)
        .background(MutiraoStyle.panel.opacity(0.6), in: .rect(cornerRadius: 9, style: .continuous))
    }

    private func iconButton(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button {
            action()
            isFocused = true
        } label: {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: 34, height: 26)
                .background(MutiraoStyle.panel, in: .rect(cornerRadius: 7, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
    }

    // MARK: Ações

    private func choose(_ city: City) {
        isFocused = true
        guard canPlay else { return selected = selected == city ? nil : city }
        if case .aid(let aid) = mode {
            if legal.contains(.aid(aid, city)) { play(.aid(aid, city)) }
            return
        }
        guard state.phase == .act, city != here else { return selected = nil }
        if open.contains(city), let route = state.route(to: city), route.count == 1 { return play(route[0]) }
        selected = selected == city ? nil : city
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let key = press.characters.lowercased()
        switch key {
        case "m": showsHands.toggle(); return .handled
        case "i": showsThreats.toggle(); return .handled
        default: break
        }
        if press.key == .escape, mode != .none || selected != nil { reset(); return .handled }
        if let direction = [KeyEquivalent.upArrow: (0.0, -1.0), .downArrow: (0, 1), .leftArrow: (-1, 0), .rightArrow: (1, 0)][press.key] {
            selected = city(from: selected ?? here, toward: direction)
            return .handled
        }
        guard canPlay else { return .ignored }
        if case .discard = state.phase, mode == .none, let number = Int(key), state.hands[me].indices.contains(number - 1) {
            play(.discard(state.hands[me][number - 1]))
            return .handled
        }
        if key == "a" {
            // Passa de uma ajuda à outra.
            let aids = state.hands[me].compactMap(\.aid)
            guard !aids.isEmpty else { return .ignored }
            if case .aid(let aid) = mode, let index = aids.firstIndex(of: aid) { mode = index + 1 < aids.count ? .aid(aids[index + 1]) : .none } else { mode = .aid(aids[0]) }
            return .handled
        }
        if press.key == .return, let selected {
            if case .aid = mode { choose(selected); return .handled }
            if open.contains(selected) { choose(selected); return .handled }
        }
        let name = press.key == .return ? "return" : press.key == .space ? "espaço" : key.uppercased()
        guard let choice = options.first(where: { $0.key == name }) else { return .ignored }
        choice.run()
        return .handled
    }

    /// A cidade mais perto na direção da seta.
    private func city(from start: City, toward direction: (Double, Double)) -> City {
        let from = start.position
        var best: (city: City, cost: Double) = (start, .infinity)
        for city in City.all where city != start {
            let x = city.position.x - from.x, y = city.position.y - from.y
            let ahead = x * direction.0 + y * direction.1, aside = abs(x * direction.1) + abs(y * direction.0)
            guard ahead > 0.01, aside <= ahead * 1.6 else { continue }
            let cost = ahead + aside * 1.8
            if cost < best.cost { best = (city, cost) }
        }
        return best.city
    }
}

/// O que se sabe do monte de contágio.
private struct ThreatList: View {
    let state: MutiraoRules.State

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Contágio").font(.headline)
            Text(state.isCalm ? "O próximo contágio não acontece: a noite é tranquila." : "A cada vez, \(state.rate) cidades adoecem. Saem do primeiro grupo até ele acabar, em ordem sorteada.").font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(state.threatLayers.enumerated()), id: \.offset) { index, layer in
                        group(index < state.nextLayers ? "Podem sair agora" : index == max(1, state.nextLayers) || index == 0 ? "Depois" : "Mais tarde", layer)
                    }
                    if !state.threatDiscard.isEmpty { group("Já saíram: voltam para cima na próxima epidemia", state.threatDiscard.sorted { $0.rawValue < $1.rawValue }) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fadesCutLines()
        }
        .padding(14)
        .frame(width: 340, height: 400, alignment: .top)
    }

    private func group(_ title: String, _ cities: [City]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Wrap(spacing: 3) { ForEach(cities, id: \.self) { CardChip(card: Card($0)) } }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
