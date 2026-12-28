import CardCore
import CardUI
import FairRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O meio da mesa: o que a escolha forma e, depois de jogar, a conta parcela a parcela.
struct FairCounter: View {
    let state: FairState
    let selection: [Card]
    /// Quantas parcelas já apareceram; `nil` mostra a escolha ou a conta pronta.
    let counting: Int?
    let width: CGFloat

    private var tally: Tally? { counting != nil || selection.isEmpty ? state.lastTally : nil }

    var body: some View {
        VStack(spacing: 10) {
            if let tally {
                let steps = Array(tally.steps.prefix(counting ?? tally.steps.count))
                title(tally.kind, level: tally.level)
                line(tally.played, scoring: tally.scoring,
                     lit: counting == nil ? nil : steps.last?.source)
                sum(points: steps.last?.points ?? tally.basePoints, mult: steps.last?.mult ?? Double(tally.baseMult))
                if counting == nil {
                    Text("\(tally.total.formatted(.number.locale(.init(identifier: "pt_BR")))) \(tally.total == 1 ? "ponto" : "pontos")" + (tally.money > 0 ? " e R$ \(tally.money)" : ""))
                        .font(.title3.weight(.semibold))
                } else {
                    Text(steps.last.map(describe) ?? " ").font(.title3).foregroundStyle(Theme.quietInk)
                }
            } else if !selection.isEmpty {
                // Antes de jogar aparecem o tipo e o que ele vale; a conta inteira é surpresa.
                let preview = FairScoring.score(selection, in: state)
                title(preview.kind, level: preview.level)
                line(selection, scoring: preview.scoring, lit: nil)
                sum(points: preview.basePoints, mult: Double(preview.baseMult))
                Text("\(selection.count) de 5 cartas, na ordem em que contam")
                    .font(.caption)
                    .foregroundStyle(Theme.quietInk)
            } else {
                Text("Escolha até cinco cartas. A ordem da escolha é a ordem da fila.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.quietInk)
            }
        }
    }

    /// A fila, com as cartas que não pontuam apagadas.
    private func line(_ cards: [Card], scoring: [Card], lit: ScoreStep.Source?) -> some View {
        HStack(spacing: 6) {
            ForEach(cards, id: \.self) { card in
                FairCardView(card: state.card(card) ?? FairCard(card), width: width,
                             isDimmed: !scoring.contains(card))
                    .offset(y: lit == .card(card) ? -10 : 0)
            }
        }
    }

    private func title(_ kind: HandKind, level: Int) -> some View {
        Text("\(kind.name) · nível \(level)").font(.headline)
    }

    private func sum(points: Int, mult: Double) -> some View {
        HStack(spacing: 10) {
            number(points.formatted(.number.locale(.init(identifier: "pt_BR"))), Theme.selection)
                .accessibilityLabel("\(quantity(points, "ponto", "pontos"))")
            Text("×").font(.title)
            number(mult.formatted(.number.locale(.init(identifier: "pt_BR")).precision(.fractionLength(0...2))), Theme.error)
                .accessibilityLabel("multiplicador \(mult.formatted(.number.locale(.init(identifier: "pt_BR"))))")
        }
    }

    private func number(_ text: String, _ tint: Color) -> some View {
        Text(text)
            .font(.system(size: 30, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText())
            // Fundo claro no modo escuro pede texto escuro.
            .foregroundStyle(Color(light: 0xFFFFFF, dark: 0x14181D))
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(minWidth: 90)
            .background(tint, in: .rect(cornerRadius: 12))
    }

    private func describe(_ step: ScoreStep) -> String {
        let name: String =
            switch step.source {
            case .card(let card): card.name
            case .trinket(let slot): state.trinkets.indices.contains(slot) ? state.trinkets[slot].kind.name : "prenda"
            case .auction: "Leilão"
            }
        let effect =
            switch step.effect {
            case .points(let value): "+\(quantity(value, "ponto", "pontos"))"
            case .mult(let value): "+\(value.formatted(.number.locale(.init(identifier: "pt_BR")))) de mult"
            case .times(let value): "×\(value.formatted(.number.locale(.init(identifier: "pt_BR"))))"
            case .money(let value): "+R$ \(value)"
            }
        return "\(name): \(effect)"
    }
}

/// A barraca entre as rodadas.
struct FairShop: View {
    let state: FairState
    let session: GameSession<FairRules>
    var isNarrow = false

    var body: some View {
        VStack(spacing: 8) {
            list
            buttons
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: isNarrow ? 6 : 14) {
                if let reward = state.lastReward {
                    Text("Rodada vencida: +R$ \(tally(reward.total))")
                        .font((isNarrow ? Font.headline : .title3).weight(.semibold))
                    Text("Prêmio \(reward.stage) · mãos que sobraram \(reward.hands) · sobra de pontos \(reward.surplus)"
                        + (reward.extra != 0 ? " · extras \(reward.extra)" : ""))
                        .font(.caption)
                        .foregroundStyle(Theme.quietInk)
                }
                // Na menor janela, o título daria lugar à segunda fileira de ofertas.
                if !isNarrow { Text("Barraca").font(.headline) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: isNarrow ? 190 : 160), spacing: 10, alignment: .top),
                                         count: isNarrow ? 2 : 4), spacing: isNarrow ? 6 : 10) {
                    ForEach(state.offers.indices, id: \.self) { offer(state.offers[$0], at: $0) }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, isNarrow ? 0 : 8)
        }
    }

    private var buttons: some View {
        GlassEffectContainer {
            HStack(spacing: 12) {
                Button("Renovar por R$ \(state.rerollPrice)", systemImage: "arrow.clockwise") {
                    session.play(.reroll)
                }
                .buttonStyle(.action)
                .disabled(state.money < state.rerollPrice)
                Button("Próxima rodada", systemImage: "arrow.right") { session.play(.leaveShop) }
                    .buttonStyle(.glassProminent)
            }
            .controlSize(.large)
        }
    }

    private func offer(_ offer: Offer, at number: Int) -> some View {
        let isFull = if case .trinket = offer.item { state.trinkets.count >= FairState.trinketSlots } else { false }
        return VStack(spacing: isNarrow ? 3 : 8) {
            face(offer.item)
            Spacer(minLength: 0)
            Button(offer.isSold ? "Vendido" : "R$ \(offer.price)") { session.play(.buy(number)) }
                .buttonStyle(.action)
                .disabled(offer.isSold || state.money < offer.price || isFull)
                .help(isFull ? "Venda uma prenda para abrir vaga" : "Comprar")
        }
        .padding(isNarrow ? 6 : 10)
        .frame(maxWidth: isNarrow ? 190 : 160, minHeight: isNarrow ? nil : 190)
        .background(Theme.cell, in: .rect(cornerRadius: 14))
        .available(!offer.isSold)
    }

    @ViewBuilder private func face(_ item: Offer.Item) -> some View {
        switch item {
        case .trinket(let kind):
            sheet(kind.symbol, kind.tint, kind.name, "Prenda \(kind.rarity.name)", kind.text)
        case .recipe(let kind):
            let level = state.levels[kind.rawValue]
            let next = kind.base(level: level + 1)
            sheet("scroll.fill", Theme.done, "Receita: \(kind.name)", "Sobe para o nível \(level + 1)",
                  "Passa a valer \(tally(next.points)) × \(next.mult).")
        case .pack:
            sheet("shippingbox.fill", Theme.selection, "Pacote de cartas", "Baralho",
                  "Três cartas enfeitadas; leve uma.")
        case .removal:
            sheet("minus.circle.fill", Theme.error, "Faxina", "Baralho", "Tire uma carta do baralho.")
        case .enhance(let enhancement):
            sheet(enhancement.symbol, Theme.selection, enhancement.name, "Enfeite para uma carta", enhancement.text)
        }
    }

    private func sheet(_ symbol: String, _ tint: Color, _ name: String, _ kind: String, _ text: String)
        -> some View
    {
        VStack(spacing: isNarrow ? 2 : 4) {
            // Na menor janela, o desenho vai ao lado do nome para as quatro ofertas caberem sem rolar.
            let title = isNarrow ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))
            title {
                Image(systemName: symbol).font(isNarrow ? .body : .title).foregroundStyle(tint)
                    .frame(height: isNarrow ? 18 : 34)
                Text(name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            }
            Text(kind).font(.caption2).foregroundStyle(Theme.quietInk)
            Text(text).font(.caption).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A escolha de carta que uma compra ainda espera.
struct FairPicker: View {
    let state: FairState
    let session: GameSession<FairRules>

    var body: some View {
        VStack(spacing: 10) {
            Text(title).font(.headline)
            switch state.pending {
            case .pack(let cards):
                HStack(spacing: 14) {
                    ForEach(cards, id: \.card) { card in
                        Button { session.play(.pick(card.card)) } label: {
                            VStack(spacing: 6) {
                                FairCardView(card: card, width: 90)
                                Text(card.enhancement?.name ?? "").font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
            default:
                ScrollView {
                    FairCardGrid(cards: state.deck) { session.play(.pick($0)) }
                }
            }
            Button("Deixar para lá") { session.play(.skip) }
                .buttonStyle(.glass)
        }
    }

    private var title: String {
        switch state.pending {
        case .pack: "Leve uma carta para o baralho"
        case .removal: "Qual carta sai do baralho?"
        case .enhance(let enhancement): "\(enhancement.name): \(enhancement.text) Em qual carta?"
        case nil: ""
        }
    }
}

/// As cartas do baralho, um naipe por linha.
struct FairCardGrid: View {
    let cards: [FairCard]
    var action: ((Card) -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Suit.allCases, id: \.self) { suit in
                let row = cards.filter { $0.card.suit == suit }.sorted {
                    ($0.card.rank == .ace ? 14 : $0.card.rank!.rawValue, $0.card.deck)
                        > ($1.card.rank == .ace ? 14 : $1.card.rank!.rawValue, $1.card.deck)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40, maximum: 40), spacing: 4)], alignment: .leading,
                          spacing: 4) {
                    ForEach(row, id: \.card) { card in
                        if let action {
                            Button { action(card.card) } label: { FairCardView(card: card, width: 40) }
                                .buttonStyle(.plain)
                        } else {
                            FairCardView(card: card, width: 40)
                        }
                    }
                }
            }
        }
    }
}

struct FairDeckList: View {
    let state: FairState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(quantity(state.deck.count, "carta", "cartas")), \(state.pile.count) no monte").font(.headline)
            ScrollView { FairCardGrid(cards: state.deck) }
        }
        .padding(12)
        .frame(width: 600, height: 340)
    }
}

/// Os tipos de mão, com o nível e o que valem.
struct FairHandList: View {
    let state: FairState

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
            GridRow {
                Text("Mão")
                Text("Nível")
                Text("Pontos × mult")
                Text("Jogadas")
            }
            .font(.caption.weight(.semibold))
            ForEach(HandKind.allCases.reversed(), id: \.self) { kind in
                // Os tipos que dependem de cartas repetidas só aparecem depois de jogados.
                if kind < .quints || state.plays[kind.rawValue] > 0 {
                    let level = state.levels[kind.rawValue]
                    GridRow {
                        Text(kind.name)
                        Text("\(level)")
                        Text("\(kind.base(level: level).points) × \(kind.base(level: level).mult)")
                        Text("\(state.plays[kind.rawValue])")
                    }
                    .monospacedDigit()
                }
            }
        }
        .padding(14)
    }
}
