import ArraialRules
import DefenseKit
import SuiteUI
import SwiftUI

/// As escolhas em volta de um ponto de construção.
struct SpotMenu: View, Equatable {
    /// O que o menu precisa saber. Não muda a cada quadro.
    struct Values: Equatable {
        var spot: Int
        var tower: Tower?
        var gold: Int
        var refund: Int
        var talents: Talents

        init(_ state: ArraialState, spot: Int) {
            self.spot = spot
            tower = state.towers[spot]
            // O tempo de recarga muda sempre e não aparece no menu.
            tower?.cooldown = 0
            tower?.blindTicks = 0
            gold = state.gold
            refund = state.refund(at: spot)
            talents = state.options.talents
        }
    }

    let values: Values
    let center: CGPoint
    let field: CGSize
    let send: (ArraialInput) -> Void
    let setRally: () -> Void
    /// Opção sob o ponteiro, para mostrar o alcance no campo.
    @Binding var preview: Int?

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.values == b.values && a.center == b.center && a.field == b.field
    }

    fileprivate struct Choice: Identifiable {
        enum Face { case sprite(SpriteBook.Key), symbol(String) }

        var id: Int
        var face: Face
        var label: String
        var title: String
        var note: String
        var stats: TowerStats?
        var price: Int?
        var angle: Double
        var action: () -> Void
    }

    private var choices: [Choice] {
        let spot = values.spot
        guard let tower = values.tower else {
            return TowerKind.allCases.enumerated().map { index, kind in
                Choice(id: index, face: .sprite(.tower(kind, level: 1, path: nil)), label: "\(kind.price(level: 1))",
                       title: kind.name, note: kind.note,
                       stats: kind.stats(level: 1, path: nil, talent: 0), price: kind.price(level: 1),
                       angle: [-135, -45, 135, 45][index]) { send(.build(spot: spot, kind)) }
            }
        }
        var result: [Choice] = []
        if let price = tower.upgradePrice {
            let paths: [TowerPath?] = tower.needsPath ? tower.kind.paths : [tower.path]
            for (index, path) in paths.enumerated() {
                result.append(Choice(
                    id: index, face: .sprite(.tower(tower.kind, level: tower.level + 1, path: path)), label: "\(tally(price))",
                    title: path?.name ?? "\(tower.kind.name) \(tower.level + 1)",
                    note: path?.note ?? tower.kind.note,
                    stats: tower.kind.stats(level: tower.level + 1, path: path, talent: 0), price: price,
                    angle: paths.count == 2 ? [-135, -45][index] : -90
                ) { send(tower.needsPath ? .choosePath(spot: spot, path!) : .upgrade(spot: spot)) })
            }
        }
        if tower.kind == .barracks {
            result.append(Choice(id: 10, face: .symbol("flag.fill"), label: "Reunir", title: "Ponto de reunião",
                                 note: "Muda onde a guarda espera.", angle: 45, action: setRally))
        } else {
            let all = Targeting.allCases
            let next = all[(all.firstIndex(of: tower.targeting)! + 1) % all.count]
            result.append(Choice(id: 11, face: .symbol("scope"), label: tower.targeting.name, title: "Alvo: \(tower.targeting.name)",
                                 note: "Clique para mudar para \(next.name.lowercased()).",
                                 angle: 45) { send(.setTargeting(spot: spot, next)) })
        }
        result.append(Choice(id: 12, face: .symbol("trash.fill"), label: "+\(tally(values.refund))", title: "Vender",
                             note: "Devolve \(quantity(values.refund, "moeda", "moedas")).", angle: 135) { send(.sell(spot: spot)) })
        return result
    }

    var body: some View {
        // Em volta de uma torre o anel abre mais, para não cobrir o desenho.
        let radius: CGFloat = values.tower == nil ? 60 : 72
        let choices = choices
        // Perto da borda o anel inteiro se desloca para caber.
        let middle = CGPoint(
            x: min(max(center.x, radius + 14), field.width - radius - 14),
            y: min(max(center.y, radius + 14), field.height - radius - 22))
        ZStack(alignment: .topLeading) {
            ForEach(choices) { choice in
                ChoiceButton(choice: choice, isAffordable: (choice.price ?? 0) <= values.gold) { isInside in
                    if isInside { preview = choice.id } else if preview == choice.id { preview = nil }
                }
                .position(x: middle.x + cos(choice.angle * .pi / 180) * radius,
                          y: middle.y + sin(choice.angle * .pi / 180) * radius)
            }
            MenuCard(choice: choices.first { $0.id == preview }, tower: values.tower, talents: values.talents)
                .position(x: middle.x < field.width / 2 ? middle.x + radius + 134 : middle.x - radius - 134,
                          y: min(max(middle.y, 62), field.height - 62))
                .allowsHitTesting(false)
        }
        .frame(width: field.width, height: field.height)
    }
}

private struct ChoiceButton: View {
    let choice: SpotMenu.Choice
    let isAffordable: Bool
    let hover: (Bool) -> Void

    @State private var isInside = false

    var body: some View {
        Button(action: choice.action) {
            VStack(spacing: -1) {
                switch choice.face {
                case .sprite(let key): SpriteIcon(key: key, span: 2.3, ground: 0.84).equatable().frame(width: 36, height: 34)
                case .symbol(let name): Image(systemName: name).font(.body).frame(width: 36, height: 28)
                }
                Text(choice.label).font(.caption2.weight(.bold).monospacedDigit()).lineLimit(1)
            }
            .frame(width: 54, height: 54)
            .foregroundStyle(Theme.ink)
            // Fundo cheio: por cima do campo, o vidro deixaria o preço ilegível.
            .background(Theme.cell, in: .circle)
            .overlay { Circle().strokeBorder(isInside && isAffordable ? Theme.selection : Theme.faintInk, lineWidth: isInside && isAffordable ? 2.5 : 1) }
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .contentShape(.circle)
        }
        .buttonStyle(.drawn)
        .disabled(!isAffordable)
        .onHover {
            isInside = $0
            hover($0)
        }
        .accessibilityLabel(choice.price.map { "\(choice.title), \(quantity($0, "moeda", "moedas"))" } ?? choice.title)
        .accessibilityHint(choice.note)
    }
}

/// Explica a opção sob o ponteiro, ou a torre escolhida.
private struct MenuCard: View {
    let choice: SpotMenu.Choice?
    let tower: Tower?
    let talents: Talents

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let choice {
                Text(choice.title).font(.headline)
                Text(choice.note).font(.caption).foregroundStyle(Theme.ink.opacity(0.75))
                if let stats = choice.stats { StatsLine(stats: stats) }
            } else if let tower {
                Text(tower.path?.name ?? tower.kind.name).font(.headline)
                Text(tower.level == Tower.topLevel ? "Nível máximo" : "Nível \(tower.level)")
                    .font(.caption).foregroundStyle(Theme.ink.opacity(0.75))
                StatsLine(stats: tower.stats(talents))
            } else {
                Text("Construir").font(.headline)
                Text("Passe o ponteiro por uma torre para saber mais.").font(.caption).foregroundStyle(Theme.ink.opacity(0.75))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .frame(width: 184, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .background(Theme.cell, in: .rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
    }
}

private struct StatsLine: View {
    let stats: TowerStats

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if stats.guardHealth > 0 {
                Label("\(Int(stats.guardHealth)) de vida, \(Int(stats.damage)) por golpe", systemImage: "shield.fill")
            } else {
                Label("\(stats.damagePerSecond.formatted(.number.locale(.init(identifier: "pt_BR")).precision(.fractionLength(0)))) por segundo, \(kind)", systemImage: "burst.fill")
                Label("Alcance \(stats.range.formatted(.number.locale(.init(identifier: "pt_BR")).precision(.fractionLength(1)))) · \(stats.hitsAir ? "acerta o ar" : "só no chão")",
                      systemImage: "circle.dashed")
            }
        }
        .font(.caption)
        .labelStyle(.titleAndIcon)
    }

    private var kind: String {
        switch stats.damageKind {
        case .physical: "físico"
        case .magic: "mágico"
        case .blast: "explosão"
        case .pure: "puro"
        }
    }
}
