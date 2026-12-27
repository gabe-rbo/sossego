import SuiteUI
import SwiftUI
import TropeadaRules

/// Os tropeiros: pontos, mulas, cartas, encomendas e de quem é a vez.
struct TropeadaPlayers: View {
    let table: TropeadaTable
    let played: [TropeadaState.Played?]
    /// Os pontos finais, com encomendas e bônus. Durante a partida só contam as trilhas.
    let totals: [Int]?
    let isWide: Bool
    let width: CGFloat

    var body: some View {
        let layout = isWide ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(table.players.indices, id: \.self) { chip($0) }
        }
    }

    private func action(_ seat: Int) -> String? {
        guard seat != 0, let last = played[seat] else { return nil }
        return TropeadaWords.deed(last)
    }

    private func chip(_ seat: Int) -> some View {
        let player = table.players[seat], isTurn = !table.isOver && table.turn == seat
        let roomy = isWide || width / CGFloat(table.players.count) > 200
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                TropeadaSign(seat: seat)
                Text(tropeadaSeats[seat]).font(.system(size: 11, weight: .bold)).lineLimit(1)
                if isTurn { Image(systemName: "arrowtriangle.left.fill").font(.system(size: 6)) }
                Spacer(minLength: 2)
                Text("\(tally(totals?[seat] ?? player.points)) pt").font(.system(size: 11, weight: .bold).monospacedDigit())
            }
            HStack(spacing: table.players.count == 4 && !isWide ? 5 : 8) {
                fact(player.mules) {
                    TropeadaArt.mule(in: CGRect(x: 0, y: 0, width: 13, height: 10)).fill(TropeadaArt.ink)
                        .frame(width: 13, height: 10)
                }
                fact(player.handCount) { Image(systemName: "rectangle.portrait.fill").font(.system(size: 8)) }
                fact(player.orderCount) { Image(systemName: "envelope.fill").font(.system(size: 8)) }
                if roomy, let action = action(seat) {
                    Text(action).font(.system(size: 9)).foregroundStyle(TropeadaArt.soft).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(TropeadaArt.ink)
        .background(TropeadaArt.panel, in: .rect(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7)
            .strokeBorder(isTurn ? TropeadaArt.owner[seat] : TropeadaArt.edge, lineWidth: isTurn ? 2.5 : 1))
        .help(action(seat).map { "\(tropeadaSeats[seat]) \($0)" } ?? "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(seat))
    }

    private func fact(_ value: Int, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 2) {
            icon()
            Text("\(value)").font(.system(size: 10, weight: .medium).monospacedDigit())
        }
    }

    private func spoken(_ seat: Int) -> String {
        let player = table.players[seat]
        var text = "\(tropeadaSeats[seat]), \(TropeadaArt.signNames[seat]): \(totals.map { "\(quantity($0[seat], "ponto", "pontos")) no total" } ?? "\(quantity(player.points, "ponto", "pontos")) de trilhas"), "
            + "\(quantity(player.mules, "mula", "mulas")), \(quantity(player.handCount, "carta", "cartas")), \(quantity(player.orderCount, "encomenda", "encomendas"))."
        if !table.isOver, table.turn == seat { text += " É a vez." }
        if let action = action(seat) { text += " Por último, \(action)." }
        return text
    }
}

/// As cinco cartas abertas e o monte.
struct TropeadaMarket: View {
    let table: TropeadaTable
    let canAct: Bool
    /// Lugar marcado pelo teclado; 5 é o monte.
    let cursor: Int?
    let draw: (Int?) -> Void
    let hover: (Int?) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<5, id: \.self) { slot in open(slot) }
            deck
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func open(_ slot: Int) -> some View {
        let card = table.market[slot]
        return Button { draw(slot) } label: {
            Group {
                if let card {
                    TropeadaCardArt(kind: card)
                } else {
                    RoundedRectangle(cornerRadius: 5).strokeBorder(TropeadaArt.edge, style: StrokeStyle(dash: [4, 3]))
                }
            }
            .frame(width: 36, height: 50)
            .opacity(canAct && !table.canDraw(open: slot) ? 0.4 : 1)
            .overlay(ring(slot))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hover($0 ? slot : nil) }
        .accessibilityLabel(card.map { "Carta aberta \(slot + 1): \(TropeadaArt.name($0))" } ?? "Lugar vazio \(slot + 1)")
    }

    private var deck: some View {
        Button { draw(nil) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(TropeadaArt.leather)
                RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.55), lineWidth: 1).padding(2.5)
                VStack(spacing: 2) {
                    TropeadaArt.mule(in: CGRect(x: 0, y: 0, width: 24, height: 18)).fill(.white)
                        .frame(width: 24, height: 18)
                    Text("\(table.deckCount)").font(.system(size: 11, weight: .bold).monospacedDigit())
                    Text("monte").font(.system(size: 7.5, weight: .semibold))
                }
                .foregroundStyle(.white)
            }
            .frame(width: 36, height: 50)
            .opacity(canAct && !table.canDrawDeck ? 0.4 : 1)
            .overlay(ring(5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hover($0 ? 5 : nil) }
        .accessibilityLabel("Monte de cargas: \(quantity(table.deckCount, "carta", "cartas"))")
    }

    private func ring(_ slot: Int) -> some View {
        RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.selection, lineWidth: cursor == slot ? 3 : 0)
            .padding(-2)
    }
}

/// A mão de quem joga, agrupada por carga.
struct TropeadaHand: View {
    let hand: Load

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0...Load.lead, id: \.self) { kind in
                let count = hand[kind]
                ZStack {
                    if count > 0 {
                        TropeadaCardArt(kind: kind)
                    } else {
                        RoundedRectangle(cornerRadius: 5).strokeBorder(TropeadaArt.edge, style: StrokeStyle(dash: [3, 2]))
                        Canvas { context, size in
                            TropeadaArt.glyph(&context, kind, in: CGRect(x: size.width / 2 - 7, y: 12, width: 14, height: 14),
                                              color: TropeadaArt.soft.opacity(0.55))
                        }
                    }
                }
                .frame(width: 32, height: 46)
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 10.5, weight: .heavy).monospacedDigit())
                            .foregroundStyle(TropeadaArt.panel)
                            .padding(.horizontal, 3.5)
                            .background(TropeadaArt.ink, in: .capsule)
                            .offset(x: 3, y: -4)
                    }
                }
                .help("\(TropeadaArt.name(kind)): \(count)")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Na sua mão, \(TropeadaArt.name(kind)): \(count)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }
}

/// Uma encomenda em ficha: as vilas, os pontos e se já está cumprida.
struct TropeadaOrderChip: View {
    let order: Int
    let isDone: Bool
    let isOver: Bool
    let isMarked: Bool
    let isWide: Bool

    var body: some View {
        let goal = TropeadaMap.orders[order]
        HStack(spacing: 5) {
            Image(systemName: isDone ? "checkmark.circle.fill" : isOver ? "xmark.circle.fill" : "circle.dashed")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(isDone ? Theme.done : isOver ? Theme.error : TropeadaArt.soft)
            VStack(alignment: .leading, spacing: 0) {
                Text(TropeadaMap.towns[goal.from].name)
                Text(TropeadaMap.towns[goal.to].name)
            }
            .font(.system(size: 9.5, weight: .medium))
            .lineLimit(1)
            if isWide { Spacer(minLength: 0) }
            Text("\(goal.points)").font(.system(size: 13, weight: .heavy, design: .serif))
        }
        .foregroundStyle(TropeadaArt.ink)
        .padding(.horizontal, 6)
        .frame(height: 27)
        .background(isDone ? Theme.done.opacity(0.18) : TropeadaArt.panel, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6)
            .strokeBorder(isMarked ? Theme.selection : TropeadaArt.edge, lineWidth: isMarked ? 2.5 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Encomenda \(TropeadaWords.order(order)), \(goal.points) pontos, "
            + (isDone ? "cumprida" : isOver ? "perdida" : "pendente"))
    }
}

/// O placar do fim.
struct TropeadaScoreView: View {
    let state: TropeadaState
    let close: () -> Void

    var body: some View {
        let table = state.seen(by: 0), scores = state.scores ?? [], winners = state.winners ?? []
        VStack(spacing: 6) {
            HStack {
                Text("Placar").font(.system(size: 17, weight: .bold, design: .serif))
                Spacer()
                Button("Ver o mapa", action: close).controlSize(.small).focusable(false)
            }
            let rows = VStack(spacing: 7) {
                ForEach(scores.indices, id: \.self) { seat in
                    row(seat, scores[seat], table, won: winners.contains(seat))
                }
            }
            // Só rola se não couber.
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
            }
        }
        .foregroundStyle(TropeadaArt.ink)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(TropeadaArt.panel.shadow(.drop(radius: 8))))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(TropeadaArt.edge, lineWidth: 2))
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func points(_ orders: [Int]) -> Int { orders.reduce(0) { $0 + TropeadaMap.orders[$1].points } }

    private func row(
        _ seat: Int, _ score: TropeadaState.Score, _ table: TropeadaTable, won: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                TropeadaSign(seat: seat, side: 11)
                Text(tropeadaSeats[seat]).font(.system(size: 13, weight: .bold))
                if won { Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(TropeadaArt.gold) }
                Spacer()
                Text("Total \(tally(score.total))").font(.system(size: 14, weight: .heavy, design: .serif))
            }
            HStack(spacing: 10) {
                Text("Trilhas \(score.trails)")
                Text("Cumpridas \(score.done.count): \(score.done.isEmpty ? "0" : "+\(points(score.done))")").foregroundStyle(Theme.done)
                Text("Perdidas \(score.missed.count): \(score.missed.isEmpty ? "0" : "−\(points(score.missed))")").foregroundStyle(Theme.error)
                Text(state.options.hasTrailBonus
                     ? "Maior tropeada \(score.longest): \(score.bonus == 0 ? "0" : "+\(score.bonus)")" : "Maior tropeada \(score.longest)")
            }
            .font(.system(size: 10.5, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            // Espaços que não quebram: a marca fica sempre na mesma linha do nome.
            Text((score.done.map { "✓ " + TropeadaWords.order($0) } + score.missed.map { "✗ " + TropeadaWords.order($0) })
                .map { $0.replacingOccurrences(of: " ", with: "\u{A0}") }.joined(separator: "   "))
                .font(.system(size: 9.5))
                .foregroundStyle(TropeadaArt.soft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(won ? TropeadaArt.gold.opacity(0.16) : TropeadaArt.paper.opacity(0.6), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}
