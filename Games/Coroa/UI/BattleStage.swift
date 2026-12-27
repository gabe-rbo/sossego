import CoroaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O campo de batalha: monstros à esquerda, grupo à direita.
struct BattleStage: View {
    let state: CoroaState
    let playback: Playback
    /// Quem está marcado como alvo no menu.
    let aimed: Slot?
    let onTap: (Slot) -> Void
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let replay = playback.replay ?? Replay(state)
            ZStack {
                Backdrop(look: state.spot.place.look, isCold: isCold).equatable()
                if let replay, let battle = state.battle {
                    let names = Names(state.party, replay.monsters)
                    ForEach(replay.monsters.indices, id: \.self) { index in
                        foe(index, replay, names[.foe(index)], size)
                    }
                    ForEach(replay.heroes.indices, id: \.self) { index in hero(index, replay, battle, size) }
                    ForEach(playback.pops) { pop in
                        let place = spot(pop.slot, replay, size)
                        PopLabel(pop: pop)
                            .position(x: place.center.x, y: max(24, place.center.y - place.unit * 0.62))
                            .transition(reducesMotion ? .opacity : .asymmetric(insertion: .offset(y: 14).combined(with: .opacity), removal: .opacity))
                    }
                }
                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 0)
                }
                .padding(8)
            }
        }
        .clipShape(.rect(cornerRadius: 16))
    }

    private var isCold: Bool { state.spot.place == .world && state.spot.point.row < 14 }

    @ViewBuilder private var header: some View {
        if playback.isPlaying {
            Text(playback.caption.isEmpty ? " " : playback.caption)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Theme.cell, in: .capsule)
                .opacity(playback.caption.isEmpty ? 0 : 1)
        } else if state.battle?.outcome == nil {
            HStack(spacing: 3) {
                Text("Ordem").font(.caption).foregroundStyle(Theme.quietInk)
                ForEach(Array(state.turnOrder(7).enumerated()), id: \.offset) { index, slot in
                    portrait(slot).opacity(index == 0 ? 1 : 0.8)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(Theme.cell, in: .capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(orderLabel)
        }
    }

    private var orderLabel: String {
        guard let battle = state.battle else { return "" }
        let names = Names(state.party, battle.foes.map(\.kind))
        return "Ordem: " + state.turnOrder(7).map { names[$0] }.joined(separator: ", ")
    }

    private func portrait(_ slot: Slot) -> some View {
        Canvas { context, size in
            var pen = Pen(context: context, unit: size.width * (slot.isFoe ? 0.92 : 1.25))
            pen.context.translateBy(x: size.width / 2, y: size.height * (slot.isFoe ? 0.5 : 0.72))
            if slot.isFoe { MonsterArt.draw(state.battle!.foes[slot.index].kind, with: pen) }
            else { PeopleArt.draw(.hero(state.party[slot.index].kind), facing: .down, with: pen) }
        }
        .frame(width: 24, height: 24)
        .background(slot.isFoe ? Theme.error.opacity(0.16) : Theme.selection.opacity(0.18), in: .circle)
        .clipShape(.circle)
    }

    // MARK: Lugares

    private func spot(_ slot: Slot, _ replay: Replay, _ size: CGSize) -> (center: CGPoint, unit: CGFloat) {
        let base = min(size.height * 0.42, size.width * 0.2, 130)
        if slot.isFoe {
            if replay.monsters.count == 1 {
                let isBoss = replay.monsters[0].isBoss
                return (CGPoint(x: size.width * 0.3, y: size.height * (isBoss ? 0.54 : 0.58)), min(size.height * 0.66, base * (isBoss ? 1.7 : 1.2)))
            }
            let places: [(Double, Double)] = switch replay.monsters.count {
            case 2: [(0.2, 0.42), (0.38, 0.66)]
            case 3: [(0.13, 0.32), (0.36, 0.5), (0.13, 0.76)]
            default: [(0.12, 0.32), (0.34, 0.32), (0.16, 0.76), (0.38, 0.76)]
            }
            let place = places[min(slot.index, places.count - 1)]
            // Cabem dois, um sobre o outro, com nome e barra de vida.
            let unit = replay.monsters.count == 2 ? base * 0.82 : min(base * 0.82, (size.height * 0.46 - 22) / 1.2)
            return (CGPoint(x: size.width * place.0, y: size.height * place.1), unit)
        }
        // Em zigue-zague, para ninguém cobrir ninguém.
        let places: [(Double, Double)] = switch replay.heroes.count {
        case 2: [(0.7, 0.42), (0.84, 0.7)]
        case 3: [(0.68, 0.36), (0.85, 0.52), (0.7, 0.76)]
        default: [(0.66, 0.34), (0.85, 0.38), (0.69, 0.74), (0.88, 0.78)]
        }
        let place = places[min(slot.index, places.count - 1)]
        let unit = replay.heroes.count == 2 ? base * 0.8 : min(base * 0.8, size.height * 0.36)
        return (CGPoint(x: size.width * place.0, y: size.height * place.1), unit)
    }

    private func foe(_ index: Int, _ replay: Replay, _ name: String, _ size: CGSize) -> some View {
        let place = spot(.foe(index), replay, size), fighter = replay.foes[index], kind = replay.monsters[index]
        let isActing = playback.acting == .foe(index), isStruck = playback.struck == .foe(index)
        return VStack(spacing: 1) {
            Figure(kind: .monster(kind), unit: place.unit)
                .equatable()
                .offset(x: reducesMotion ? 0 : isActing ? place.unit * 0.18 : isStruck ? -place.unit * 0.08 : 0)
                .brightness(isStruck ? 0.25 : 0)
            if fighter.life > 0 {
                HStack(spacing: 3) {
                    Text(name).font(.caption).lineLimit(1).fixedSize()
                    Marks(condition: fighter.condition)
                }
                .padding(.horizontal, 6)
                .background(aimed == .foe(index) ? Theme.selection.opacity(0.35) : Theme.cell.opacity(0.85), in: .capsule)
                Bar(share: Double(fighter.life) / Double(fighter.topLife), color: Theme.error).frame(width: place.unit * 0.8)
            }
        }
        .contentShape(.rect)
        .onTapGesture { onTap(.foe(index)) }
        .overlay(alignment: .top) { if aimed == .foe(index) { pointer } }
        .opacity(fighter.life > 0 ? 1 : 0)
        .allowsHitTesting(fighter.life > 0)
        .position(place.center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), vida \(fighter.life) de \(fighter.topLife)")
        .accessibilityHidden(fighter.life == 0)
    }

    private var pointer: some View {
        Image(systemName: "arrowtriangle.down.fill").font(.title3).foregroundStyle(Theme.selection).offset(y: -12).accessibilityHidden(true)
    }

    private func hero(_ index: Int, _ replay: Replay, _ battle: Battle, _ size: CGSize) -> some View {
        let place = spot(.hero(index), replay, size), fighter = replay.heroes[index]
        let isActing = playback.acting == .hero(index) || (!playback.isPlaying && battle.turn == index)
        let isStruck = playback.struck == .hero(index)
        return Figure(kind: .hero(state.party[index].kind, isActing: isActing, isDown: fighter.life == 0), unit: place.unit)
            .equatable()
            .offset(x: isStruck && !reducesMotion ? place.unit * 0.1 : 0)
            .brightness(isStruck ? 0.2 : 0)
            .contentShape(.rect)
            .onTapGesture { onTap(.hero(index)) }
            .overlay(alignment: .top) { if aimed == .hero(index) { pointer } }
            .position(place.center)
            .accessibilityHidden(true)
    }
}

/// Um desenho parado, refeito só quando muda de pose.
private struct Figure: View, Equatable {
    enum Kind: Equatable {
        case monster(Monster)
        case hero(HeroKind, isActing: Bool, isDown: Bool)
    }

    let kind: Kind
    let unit: CGFloat

    nonisolated static func == (a: Self, b: Self) -> Bool { a.kind == b.kind && a.unit == b.unit }

    var body: some View {
        // Asas, armas e chapéus passam da casa.
        Canvas { context, size in
            var pen = Pen(context: context, unit: unit)
            pen.context.translateBy(x: size.width / 2, y: size.height - unit * 0.5)
            switch kind {
            case .monster(let monster): MonsterArt.draw(monster, with: pen)
            case .hero(let hero, let isActing, let isDown): PeopleArt.fighter(hero, isActing: isActing, isDown: isDown, with: pen)
            }
        }
        .frame(width: unit * 1.8, height: unit * 1.2)
    }
}

private struct PopLabel: View {
    let pop: Playback.Pop

    var body: some View {
        VStack(spacing: -2) {
            Text(pop.text).font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit()
            if let note = pop.note { Text(note).font(.caption2.weight(.semibold)) }
        }
        .foregroundStyle(pop.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 1)
        .background(Theme.cell.opacity(0.92), in: .rect(cornerRadius: 9))
        .fixedSize()
        .allowsHitTesting(false)
    }
}

/// O fundo da batalha, conforme o lugar.
private struct Backdrop: View, Equatable {
    let look: Place.Look
    let isCold: Bool

    nonisolated static func == (a: Self, b: Self) -> Bool { a.look == b.look && a.isCold == b.isCold }

    private var colors: (back: Color, far: Color, floor: Color, detail: Color) {
        switch look {
        case .field, .town:
            isCold
                ? (Color(light: 0xCFE3F0, dark: 0x2B3A4A), Color(light: 0xA9C0D0, dark: 0x3B4C5C), Color(light: 0xF1F6F9, dark: 0x6F7F8C), Color(light: 0xD5E2EA, dark: 0x60707C))
                : (Color(light: 0xBFE1F2, dark: 0x22384A), Color(light: 0x8DB878, dark: 0x35502F), Color(light: 0xB9D88A, dark: 0x4E6E3C), Color(light: 0x9CC26D, dark: 0x43602F))
        case .ruins: (Color(light: 0x97A084, dark: 0x30372A), Color(light: 0x7F8A6D, dark: 0x272C22), Color(light: 0xD8D2BE, dark: 0x4C4A40), Color(light: 0xC5BEA7, dark: 0x3F3D35))
        case .cave: (Color(light: 0x8A7A6A, dark: 0x2D2621), Color(light: 0x75675A, dark: 0x221D19), Color(light: 0xCBBFAE, dark: 0x4A423A), Color(light: 0xB7A995, dark: 0x3C352F))
        case .tower: (Color(light: 0x8199AD, dark: 0x273440), Color(light: 0x6B8297, dark: 0x1C252E), Color(light: 0xD3DEE6, dark: 0x414C57), Color(light: 0xBCCAD5, dark: 0x35404A))
        case .castle: (Color(light: 0x75648B, dark: 0x282033), Color(light: 0x615176, dark: 0x19141F), Color(light: 0xCFC6D9, dark: 0x3F3849), Color(light: 0xB9AEC6, dark: 0x342D3D))
        }
    }

    var body: some View {
        Canvas { context, size in
            let colors = colors, horizon = size.height * 0.34
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colors.back))
            var far = Path()
            if look == .field || look == .town {
                far.move(to: CGPoint(x: 0, y: horizon))
                for step in 0...8 {
                    let x = size.width * Double(step) / 8
                    let y = horizon - size.height * [0.05, 0.14, 0.07, 0.18, 0.1, 0.2, 0.08, 0.15, 0.06][step]
                    if isCold { far.addLine(to: CGPoint(x: x, y: y)) }
                    else { far.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - size.width / 16, y: y - size.height * 0.05)) }
                }
                far.addLine(to: CGPoint(x: size.width, y: horizon))
            } else {
                // Colunas ao fundo.
                for step in 0..<6 {
                    far.addRect(CGRect(x: size.width * (Double(step) / 6 + 0.055), y: 0, width: size.width * 0.055, height: horizon))
                }
            }
            context.fill(far, with: .color(colors.far))
            context.fill(Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)), with: .color(colors.floor))
            for index in 0..<14 {
                let x = size.width * (Double((index * 37) % 100) / 100), depth = Double((index * 53) % 100) / 100
                let y = horizon + (size.height - horizon) * (0.1 + 0.85 * depth), width = size.width * (0.03 + 0.05 * depth)
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: width, height: width * 0.22)), with: .color(colors.detail))
            }
        }
        .accessibilityHidden(true)
    }
}
