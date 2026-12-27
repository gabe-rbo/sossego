import CoroaRules
import SuiteUI
import SwiftUI

/// Vida e energia do grupo, em cartões lado a lado.
struct PartyStrip: View {
    let party: [Hero]
    let fighters: [Replay.Fighter]
    /// Quem decide agora, na batalha.
    var turn: Int?

    init(party: [Hero], replay: Replay?, turn: Int? = nil) {
        self.party = party
        self.turn = turn
        fighters = replay?.heroes ?? []
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(party.indices, id: \.self) { index in card(index) }
        }
        .frame(maxWidth: 720)
    }

    private func card(_ index: Int) -> some View {
        let hero = party[index], stats = hero.stats
        let shown = fighters.indices.contains(index) ? fighters[index] : nil
        let life = shown?.life ?? hero.life, energy = shown?.energy ?? hero.energy
        let topLife = shown?.topLife ?? stats.life, topEnergy = shown?.topEnergy ?? stats.energy
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(hero.kind.name).font(.callout.weight(.semibold))
                Spacer(minLength: 0)
                if let shown { Marks(condition: shown.condition) } else {
                    Text("Nv \(hero.level)").font(.caption).foregroundStyle(.secondary)
                }
            }
            bar(life, topLife, "Vida", life * 4 <= topLife ? Theme.error : Theme.done)
            bar(energy, topEnergy, "Energia", Theme.selection)
        }
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: 200)
        .background(Theme.cell, in: .rect(cornerRadius: 11))
        .overlay {
            RoundedRectangle(cornerRadius: 11).strokeBorder(turn == index ? Theme.selection : Theme.line, lineWidth: turn == index ? 2 : 1)
        }
        .opacity(life == 0 ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hero.kind.name), nível \(hero.level), vida \(life) de \(topLife), energia \(energy) de \(topEnergy)")
    }

    private func bar(_ value: Int, _ total: Int, _ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Bar(share: Double(value) / Double(max(1, total)), color: color)
            Text("\(value)").font(.caption).monospacedDigit().frame(minWidth: 24, alignment: .trailing)
        }
        .help("\(name): \(value) de \(total)")
    }
}

struct Bar: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(Theme.line.opacity(0.7))
            Capsule().fill(color).frame(width: proxy.size.width * min(1, max(0, share)))
        }
        .frame(height: 5)
    }
}

/// Efeitos em vigor, cada um com seu símbolo.
struct Marks: View {
    let condition: Condition

    private var marks: [(String, String, Color)] {
        var list: [(String, String, Color)] = []
        if condition.isPoisoned { list.append(("drop.triangle", "Veneno", Ink.purple)) }
        if condition.sleep > 0 { list.append(("moon.zzz", "Sono", Theme.selection)) }
        if condition.blind > 0 { list.append(("eye.slash", "Cegueira", Theme.faintInk)) }
        if condition.might > 0 { list.append(("arrow.up", "Força", Theme.error)) }
        if condition.guarded > 0 || condition.isDefending { list.append(("shield.fill", "Proteção", Theme.done)) }
        if condition.taunt > 0 { list.append(("exclamationmark", "Provocação", Theme.error)) }
        return list
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(marks, id: \.0) { mark in
                Image(systemName: mark.0).font(.system(size: 9, weight: .bold)).foregroundStyle(mark.2).help(mark.1).accessibilityLabel(mark.1)
            }
        }
    }
}
