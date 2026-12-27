import SuiteUI
import SwiftUI
import XepaRules

/// O que a barra de cima mostra. Só muda quando algum destes números muda.
struct TopValues: Equatable {
    var health: Int, maxHealth: Int, level: Int, growth: Int, seconds: Int, kills: Int, coins: Int, revivals: Int

    init(_ state: XepaState) {
        health = Int(state.hero.health.rounded(.up))
        maxHealth = Int(state.power.maxHealth.rounded())
        level = state.level
        growth = state.seedsHeld * 100 / max(1, state.seedsNeeded)
        seconds = state.seconds
        kills = state.kills
        coins = state.coins
        revivals = state.revivals
    }

    var clock: String { "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)" }
}

struct TopBar: View, Equatable {
    let values: TopValues

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill").foregroundStyle(Theme.error)
                    Meter(fraction: Double(values.health) / Double(max(1, values.maxHealth)), color: Theme.error).frame(width: 110, height: 10)
                    Text("\(values.health)").font(.callout.monospacedDigit())
                    if values.revivals > 0 { Image(systemName: "arrow.uturn.up.circle.fill").foregroundStyle(Theme.done).help("Fiado: levanta uma vez") }
                }
                Spacer(minLength: 0)
                Text(values.clock).font(.title2.weight(.semibold).monospacedDigit())
                Spacer(minLength: 0)
                Label("\(values.kills)", systemImage: "carrot.fill").help("Bichados derrubados")
                Label("\(values.coins)", systemImage: "circle.circle.fill").help("Trocados")
            }
            .font(.callout.monospacedDigit())
            .lineLimit(1)
            HStack(spacing: 8) {
                Text("Nível \(values.level)").font(.caption.weight(.semibold).monospacedDigit())
                Meter(fraction: Double(values.growth) / 100, color: Theme.done).frame(height: 7)
            }
        }
        .frame(height: 46)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vida \(values.health) de \(values.maxHealth), nível \(values.level), tempo \(values.clock), \(values.kills) derrubados, \(values.coins) trocados")
    }
}

private struct Meter: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(color).frame(width: max(0, proxy.size.width * min(1, fraction)))
            }
        }
    }
}

/// As armas e os apetrechos que você já tem.
struct KitValues: Equatable {
    struct Item: Equatable, Identifiable {
        var id: String
        var icon: SpriteIcon.Subject
        var name: String
        var note: String
        var level: Int
        var top: Int
        var isSpecial = false
        /// Falta só um caixote para virar especial.
        var isRipe = false
    }

    var arms: [Item]
    var gear: [Item]
    var found: Offer?

    init(_ state: XepaState) {
        arms = state.arms.map { own in
            let isSpecial = own.level == Arm.special
            return Item(
                id: own.kind.rawValue, icon: .arm(own.kind), name: isSpecial ? own.kind.specialName : own.kind.name,
                note: isSpecial ? own.kind.specialNote : "\(own.kind.note) Combina com \(own.kind.partner.name).",
                level: own.level, top: Arm.topLevel, isSpecial: isSpecial, isRipe: state.isRipe(own))
        }
        gear = state.gear.map { own in
            Item(id: own.kind.rawValue, icon: .gear(own.kind), name: own.kind.name,
                 note: "\(own.kind.note) Combina com \(own.kind.partner.name).", level: own.level, top: Gear.topLevel)
        }
        found = state.found
    }
}

struct KitBar: View, Equatable {
    let values: KitValues

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<XepaState.slots, id: \.self) { slot(values.arms, $0) }
            Spacer(minLength: 6)
            if let found = values.found {
                HStack(spacing: 6) {
                    SpriteIcon(found).equatable().frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(found.level == Arm.special ? "Virou especial!" : "No caixote").font(.caption2).foregroundStyle(.secondary)
                        Text(found.name).font(.callout.weight(.semibold))
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 6)
            }
            ForEach(0..<XepaState.slots, id: \.self) { slot(values.gear, $0) }
        }
        .frame(height: 50)
    }

    @ViewBuilder private func slot(_ items: [KitValues.Item], _ index: Int) -> some View {
        let item = items.indices.contains(index) ? items[index] : nil
        VStack(spacing: 2) {
            if let item {
                SpriteIcon(item.icon).equatable().frame(width: 30, height: 30)
                if item.isSpecial {
                    Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Theme.done)
                } else {
                    HStack(spacing: 2) {
                        ForEach(0..<item.top, id: \.self) { step in
                            Circle().fill(step < item.level ? Theme.ink : Theme.line).frame(width: 4, height: 4)
                        }
                    }
                    .frame(height: 8)
                }
            }
        }
        .frame(width: 44, height: 48)
        .background(Theme.cell, in: .rect(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(item?.isSpecial == true || item?.isRipe == true ? Theme.done : Theme.line, lineWidth: item?.isRipe == true ? 2 : 1)
        }
        .help(item.map { "\($0.name). \($0.note)\($0.isRipe ? " Pronta: o próximo caixote a torna especial." : "")" } ?? "Vazio")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.map { "\($0.name), nível \($0.level)" } ?? "Vazio")
    }
}

/// O chefe tem uma barra só dele.
struct BossValues: Equatable {
    var name: String
    var percent: Int

    init?(_ state: XepaState) {
        guard let boss = state.boss else { return nil }
        name = boss.kind.stats.name
        percent = Int((boss.health / boss.maxHealth * 100).rounded(.up))
    }
}

struct BossBar: View, Equatable {
    let values: BossValues?

    var body: some View {
        if let values {
            VStack(spacing: 3) {
                Text(values.name).font(.headline)
                Meter(fraction: Double(values.percent) / 100, color: Theme.error).frame(width: 260, height: 9)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.cell.opacity(0.92), in: .rect(cornerRadius: 12))
            .padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(values.name): \(values.percent)% de vida")
        }
    }
}

/// As cartas de um novo nível.
struct ChoiceValues: Equatable {
    struct Card: Equatable {
        var offer: Offer
        var tag: String
        var partner: String?
    }

    var level: Int
    var swaps: Int
    /// Escolhas ainda por fazer.
    var waiting: Int
    var cards: [Card]

    init?(_ state: XepaState) {
        guard state.isChoosing else { return nil }
        level = state.level
        swaps = state.swaps
        waiting = state.pendingLevels
        cards = state.offers.map { offer in
            var partner: String?
            switch offer {
            case .arm(let kind, _) where state.gear.contains { $0.kind == kind.partner }: partner = "Combina com \(kind.partner.name)"
            case .gear(let kind, _) where state.arms.contains { $0.kind == kind.partner }: partner = "Combina com \(kind.partner.name)"
            default: break
            }
            return Card(offer: offer, tag: offer.level.map { $0 == 1 ? "Novo" : "Nível \($0)" } ?? "Agora", partner: partner)
        }
    }
}

struct ChoiceCards: View, Equatable {
    let values: ChoiceValues
    /// Carta apontada pelas setas.
    let focus: Int?
    /// Logo que aparecem, as cartas ainda não aceitam clique: a mão podia estar no meio do jogo.
    let isReady: Bool
    let choose: (Int) -> Void
    let swap: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values && a.focus == b.focus && a.isReady == b.isReady }

    var body: some View {
        VStack(spacing: 14) {
            Text("Nível \(values.level)! Escolha um").font(.title2.weight(.semibold))
            HStack(alignment: .top, spacing: 10) {
                ForEach(values.cards.indices, id: \.self) { index in card(index) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Button("Trocar as cartas (\(values.swaps))", systemImage: "arrow.triangle.2.circlepath", action: swap)
                .buttonStyle(.glass)
                .disabled(values.swaps == 0 || !isReady)
                .help("Trocar todas (R)")
        }
        .padding(18)
        .background(Theme.backdrop.opacity(0.95), in: .rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.line) }
        .padding(8)
    }

    private func card(_ index: Int) -> some View {
        let card = values.cards[index]
        return Button { choose(index) } label: {
            VStack(spacing: 6) {
                SpriteIcon(card.offer).equatable().frame(width: 62, height: 62)
                Text(card.offer.name).font(.headline).lineLimit(2)
                Text(card.tag).font(.caption.weight(.semibold))
                    .foregroundStyle(card.tag == "Novo" ? AnyShapeStyle(Theme.done) : AnyShapeStyle(.secondary))
                Text(card.offer.note).font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let partner = card.partner {
                    Label(partner, systemImage: "star.fill").font(.caption2).foregroundStyle(Theme.done)
                }
                Text("\(index + 1)").font(.caption.monospaced().weight(.semibold)).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(10)
            .frame(minWidth: 104, maxWidth: 176, maxHeight: .infinity)
            .background(Theme.cell, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(focus == index ? Theme.selection : Theme.line, lineWidth: focus == index ? 3 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isReady)
        .accessibilityLabel("\(card.offer.name), \(card.tag). \(card.offer.note)")
    }
}
