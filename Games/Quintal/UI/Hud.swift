import DefenseKit
import QuintalRules
import SuiteUI
import SwiftUI

/// O que a barra de cima mostra, já arredondado: ela só é refeita quando um destes valores muda.
struct TopValues: Equatable {
    struct Arrival: Equatable, Identifiable {
        var id: CritterKind { kind }
        var kind: CritterKind
        var count: Int
    }

    var gold, lives, score, wave: Int
    var totalWaves: Int?
    /// Segundos até a próxima onda, ou `nil`.
    var countdown: Int?
    var bonus: Int
    var arrivals: [Arrival]

    init(_ state: QuintalState) {
        gold = state.gold
        lives = state.lives
        score = state.score
        wave = state.wave
        totalWaves = state.totalWaves
        countdown = state.countdown > 0 ? (state.countdown + 59) / 60 : nil
        bonus = state.earlyBonus
        arrivals = []
        guard state.canCallWave, state.lives > 0 else { return }
        for group in Waves.groups(state.wave + 1, crossings: state.options.difficulty.crossings.count) {
            if let index = arrivals.firstIndex(where: { $0.kind == group.kind }) { arrivals[index].count += group.count } else {
                arrivals.append(Arrival(kind: group.kind, count: group.count))
            }
        }
    }
}

/// Vidas, moedas, onda e pontos, com o que vem na próxima e o botão de chamá-la.
struct TopBar: View, Equatable {
    let values: TopValues
    let callWave: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        // Na janela pequena saem primeiro o rótulo e o bônus, depois os pontos.
        ViewThatFits(in: .horizontal) {
            bar(showsScore: true, isWordy: true)
            bar(showsScore: true, isWordy: false)
            bar(showsScore: false, isWordy: false)
        }
        .font(.headline.monospacedDigit())
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .frame(height: 34)
    }

    private func bar(showsScore: Bool, isWordy: Bool) -> some View {
        HStack(spacing: 13) {
            Label("\(values.lives)", systemImage: "heart.fill")
                .foregroundStyle(values.lives > 5 ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.error))
                .accessibilityLabel(quantity(values.lives, "vida", "vidas"))
            Label("\(tally(values.gold))", systemImage: "circle.circle.fill")
                .accessibilityLabel(quantity(values.gold, "moeda", "moedas"))
            Label(values.totalWaves.map { "\(values.wave)/\($0)" } ?? "\(values.wave)", systemImage: "flag.fill")
                .accessibilityLabel(values.totalWaves.map { "Onda \(values.wave) de \($0)" } ?? "Onda \(values.wave)")
            if showsScore {
                Label("\(tally(values.score))", systemImage: "star.fill")
                    .foregroundStyle(Theme.quietInk)
                    .accessibilityLabel(quantity(values.score, "ponto", "pontos"))
            }
            Spacer(minLength: 4)
            if !values.arrivals.isEmpty {
                HStack(spacing: 7) {
                    if isWordy { Text("Vem aí").font(.caption).foregroundStyle(Theme.quietInk) }
                    ForEach(values.arrivals) { arrival in
                        HStack(spacing: 2) {
                            SpriteIcon(subject: .critter(arrival.kind)).equatable().frame(width: 28, height: 28)
                            Text("\(arrival.count)").font(.caption.weight(.semibold))
                        }
                        .fixedSize()
                        .help("\(arrival.kind.stats.name): \(arrival.kind.stats.note)")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(arrival.count) \(arrival.kind.stats.name). \(arrival.kind.stats.note)")
                    }
                }
                Button(action: callWave) {
                    HStack(spacing: 5) {
                        Image(systemName: "forward.fill")
                        if let countdown = values.countdown {
                            Text(isWordy && values.bonus > 0 ? "\(countdown) s · +\(tally(values.bonus))" : "\(countdown) s")
                        } else {
                            Text(values.wave == 0 ? "Começar" : "Onda")
                        }
                    }
                }
                .buttonStyle(.glassProminent)
                .fixedSize()
                .help("Chamar a próxima onda (N). Adiantar rende moedas e pontos.")
            }
        }
    }
}

/// O que a barra de baixo mostra: as torres à venda, ou a torre escolhida.
struct ShopValues: Equatable {
    var gold: Int
    var building: TowerKind?
    var tower: Tower?
    var refund = 0

    init(_ state: QuintalState, building: TowerKind?, selection: Int?) {
        gold = state.gold
        self.building = building
        guard let selection, let tower = state.tower(selection) else { return }
        refund = state.refund(tower)
        // Recarga e mira mudam sempre e não aparecem aqui.
        self.tower = tower
        self.tower?.cooldown = 0
        self.tower?.angle = 0
    }
}

struct ShopBar: View, Equatable {
    let values: ShopValues
    let choose: (TowerKind) -> Void
    let upgrade: () -> Void
    let retarget: () -> Void
    let sell: () -> Void

    @State private var hovered: TowerKind?

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 14) {
                // Na janela pequena não cabem os dois: a torre escolhida toma o lugar da loja.
                if values.tower == nil || proxy.size.width > 640 {
                    HStack(spacing: 5) {
                        ForEach(Array(TowerKind.allCases.enumerated()), id: \.element) { index, kind in shopButton(kind, key: index + 1) }
                    }
                    .fixedSize()
                }
                Group {
                    if let tower = values.tower { towerPanel(tower) } else { kindPanel(hovered ?? values.building) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: proxy.size.height)
        }
        .frame(height: 60)
    }

    private func shopButton(_ kind: TowerKind, key: Int) -> some View {
        let isChosen = values.building == kind
        let isAffordable = values.gold >= kind.price
        return Button { choose(kind) } label: {
            VStack(spacing: 0) {
                SpriteIcon(subject: .tower(kind, level: 1)).equatable().frame(width: 34, height: 34)
                Text("\(tally(kind.price))").font(.caption.weight(.semibold).monospacedDigit())
            }
            .frame(width: 44, height: 56)
            .available(isAffordable)
            .foregroundStyle(Theme.ink)
            .background(Theme.cell, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isChosen ? Theme.selection : Theme.line, lineWidth: isChosen ? 3 : 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { if $0 { hovered = kind } else if hovered == kind { hovered = nil } }
        .help("\(kind.name) (\(key)): \(kind.note)")
        .accessibilityLabel("\(kind.name), \(tally(kind.price)) moedas")
        .accessibilityHint(kind.note)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder private func kindPanel(_ kind: TowerKind?) -> some View {
        if let kind {
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.name).font(.headline)
                Text(kind.note).lineLimit(2)
                Text(summary(kind.stats(level: 1))).foregroundStyle(Theme.quietInk).lineLimit(1)
            }
            .font(.caption)
        } else {
            Text("Escolha uma torre e clique no quintal. Arraste para erguer uma parede inteira.")
                .font(.callout).foregroundStyle(Theme.quietInk).lineLimit(3).minimumScaleFactor(0.85)
        }
    }

    private func towerPanel(_ tower: Tower) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(tower.kind.name) \(tower.level)").font(.headline)
                Text(summary(tower.stats)).foregroundStyle(Theme.quietInk)
                if tower.boost > 0 { Text("Arruda: +\(Int((tower.boost * 100).rounded()))%").foregroundStyle(Theme.done) }
            }
            .font(.caption)
            .lineLimit(2)
            Spacer(minLength: 0)
            Group {
                if let price = tower.upgradePrice {
                    action("arrow.up", "\(tally(price))", "Melhorar (U): \(summary(tower.kind.stats(level: tower.level + 1)))", action: upgrade)
                        .disabled(values.gold < price)
                }
                if tower.kind != .herb && tower.kind != .slipper {
                    action("scope", tower.targeting.name, "Mudar o alvo (T)", action: retarget)
                }
                action("trash", "+\(tally(values.refund))", "Vender (X)", action: sell)
            }
            .fixedSize()
        }
    }

    private func action(_ symbol: String, _ title: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.body.weight(.semibold)).frame(height: 18)
                Text(title).font(.caption.weight(.semibold).monospacedDigit())
            }
            .frame(minWidth: 44)
            .frame(height: 38)
        }
        .buttonStyle(.action)
        .help(help)
        .accessibilityLabel(help)
    }

    private func summary(_ stats: TowerStats) -> String {
        if stats.boost > 0 { return "+\(Int((stats.boost * 100).rounded()))% de força para as vizinhas" }
        let power = stats.damagePerSecond.formatted(.number.locale(.init(identifier: "pt_BR")).precision(.fractionLength(0)))
        let reach = stats.range.formatted(.number.locale(.init(identifier: "pt_BR")).precision(.fractionLength(1)))
        let field = !stats.hitsGround ? "só no ar" : !stats.hitsAir ? "só no chão" : "chão e ar"
        return "\(power) por segundo · alcance \(reach) · \(field)"
    }
}
