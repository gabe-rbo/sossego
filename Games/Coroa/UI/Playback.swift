import ChimeKit
import CoroaRules
import Observation
import SuiteCore
import SuiteUI
import SwiftUI

/// Mostra os acontecimentos de uma jogada de batalha, um depois do outro.
@MainActor @Observable
final class Playback {
    struct Pop: Identifiable, Equatable {
        let id: Int
        let slot: Slot
        let text: String
        let note: String?
        let color: Color
    }

    private(set) var replay: Replay?
    private(set) var caption = ""
    private(set) var pops: [Pop] = []
    private(set) var acting: Slot?
    private(set) var struck: Slot?
    private(set) var isPlaying = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var final: CoroaState?
    @ObservationIgnored private var count = 0

    /// Vai direto para a posição atual.
    func show(_ state: CoroaState) {
        task?.cancel()
        task = nil
        replay = Replay(state)
        pops = []
        acting = nil
        struck = nil
        caption = ""
        isPlaying = false
    }

    func skip() {
        if isPlaying, let final { show(final) }
    }

    func play(from old: CoroaState, to new: CoroaState, speed: Double, chimes: Chimes) {
        guard let battle = new.battle else { return show(new) }
        let isOpening = old.battle == nil
        guard let start = isOpening ? Replay(before: old, opening: new) : Replay(old) else { return show(new) }
        show(old)
        replay = start
        final = new
        isPlaying = true
        caption = isOpening ? Names(new.party, start.monsters).arrival : ""
        task = Task { [weak self] in
            if isOpening { try? await Task.sleep(for: .seconds(0.9 / speed)) }
            for event in battle.events {
                guard !Task.isCancelled, let self else { return }
                let pause = self.step(event, new.party, chimes)
                if pause > 0 { try? await Task.sleep(for: .seconds(pause / speed)) }
            }
            guard !Task.isCancelled, let self else { return }
            self.show(new)
        }
    }

    /// Mostra um acontecimento e diz quanto esperar depois dele.
    private func step(_ event: BattleEvent, _ party: [Hero], _ chimes: Chimes) -> Double {
        // Antes de aplicar: um monstro que se transforma ainda tem o nome de antes.
        let name = Names(party, replay?.monsters ?? [])[event.slot]
        withAnimation(.snappy(duration: 0.18)) {
            replay?.apply(event)
            struck = nil
        }
        switch event.kind {
        case .attack:
            act(event.slot, "\(name) ataca.")
            return 0.32
        case .skill(let skill):
            act(event.slot, "\(name): \(skill.name)!")
            chimes.play(.pluck, note: pentatonic(event.slot.isFoe ? 2 : 6))
            return 0.55
        case .item(let item):
            act(event.slot, "\(name) usa \(item.name.lowercased()).")
            chimes.play(.pluck, note: pentatonic(5))
            return 0.45
        case .defend:
            act(event.slot, "\(name) se defende.")
            return 0.35
        case .damage(let amount, let isCritical, let isWeak):
            struck = event.slot
            pop(event.slot, "\(amount)", isCritical ? "Crítico!" : isWeak ? "Fraqueza!" : nil, event.slot.isFoe ? Theme.ink : Theme.error)
            chimes.play(isCritical || isWeak ? .low : .wood, note: event.slot.isFoe ? 66 : 54)
            return 0.42
        case .heal(let amount):
            pop(event.slot, "+\(amount)", nil, Theme.done)
            chimes.play(.bell, note: pentatonic(7))
            return 0.42
        case .energy(let amount):
            pop(event.slot, "+\(amount)", "energia", Theme.selection)
            return 0.42
        case .miss:
            pop(event.slot, "Errou", nil, Theme.faintInk)
            return 0.42
        case .unaffected:
            pop(event.slot, "Nada", nil, Theme.faintInk)
            return 0.3
        case .ailment(let ailment, _):
            pop(event.slot, ailment.name.capitalized, nil, Ink.purple)
            return 0.42
        case .cured:
            pop(event.slot, "Curado", nil, Theme.done)
            return 0.42
        case .boon(let boon, _):
            pop(event.slot, boon.name.capitalized, nil, Theme.selection)
            return 0.35
        case .fall:
            caption = "\(name) cai."
            chimes.play(.low, note: 47)
            return 0.45
        case .rise:
            caption = "\(name) se levanta!"
            chimes.play(.bell, note: pentatonic(9))
            return 0.5
        case .sleeping:
            act(event.slot, "\(name) dorme.")
            return 0.45
        case .woke:
            caption = "\(name) acorda."
            return 0.4
        case .stole(let item):
            caption = "Nina tirou \(item.name.lowercased())!"
            return 0.8
        case .stoleGold(let gold):
            caption = "Nina tirou \(gold) moedas!"
            return 0.8
        case .stoleNothing:
            caption = "Não havia nada ao alcance."
            return 0.6
        case .fled:
            caption = "O grupo escapa!"
            return 0.7
        case .flightFailed:
            caption = "Não deu para escapar."
            return 0.6
        case .transform(let monster, _):
            caption = "Nerval cai, mas a sombra dele se levanta!"
            pop(event.slot, monster.name, nil, Ink.purple)
            chimes.play(.low, note: 40)
            return 1.6
        case .endTurn:
            withAnimation(.snappy(duration: 0.18)) { acting = nil }
            return 0.08
        }
    }

    private func act(_ slot: Slot, _ text: String) {
        withAnimation(.snappy(duration: 0.18)) { acting = slot }
        caption = text
    }

    private func pop(_ slot: Slot, _ text: String, _ note: String?, _ color: Color) {
        count += 1
        // Só o último número de cada um, e poucos no total.
        withAnimation(.snappy(duration: 0.2)) {
            pops.removeAll { $0.slot == slot }
            pops.append(Pop(id: count, slot: slot, text: text, note: note, color: color))
            if pops.count > 4 { pops.removeFirst() }
        }
    }
}

/// Nomes na batalha; monstros repetidos ganham letra.
struct Names {
    private let heroes: [String]
    private let foes: [String]

    init(_ party: [Hero], _ kinds: [Monster]) {
        heroes = party.map(\.kind.name)
        foes = kinds.indices.map { index in
            let kind = kinds[index]
            guard kinds.count(where: { $0 == kind }) > 1 else { return kind.name }
            let letter = kinds[..<index].count { $0 == kind }
            return "\(kind.name) \(["A", "B", "C", "D", "E"][letter])"
        }
    }

    subscript(slot: Slot) -> String { slot.isFoe ? foes[slot.index] : heroes[slot.index] }

    var arrival: String {
        foes.count == 1 ? "\(foes[0]) aparece!" : "Aparecem \(foes.dropLast().joined(separator: ", ")) e \(foes.last!)!"
    }
}
