import ConchavoRules
import SuiteUI
import SwiftUI

/// Um adversário: moedas, aliados que restam, os que caíram e o que disse ter.
struct ConchavoSeatView: View {
    let state: ConchavoRules.State
    let seat: Int
    /// Número da tecla e ação, quando dá para escolher este lugar como alvo.
    let choose: (number: Int, action: () -> Void)?
    let cardWidth: CGFloat

    private var isAlive: Bool { state.isAlive(seat) }
    private var isOver: Bool { state.phase == .over }
    private var isTurn: Bool { !isOver && state.turn == seat }
    private var isDeciding: Bool { state.decider == seat }

    var body: some View {
        if let choose {
            Button(action: choose.action) { content }.buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                if let choose { KeyMark("\(choose.number)") }
                Text(name(seat)).font(.callout).fontWeight(isTurn ? .bold : .medium).lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(spacing: 4) {
                // No fim, quem venceu mostra o que tinha.
                ForEach(Array(state.hands[seat].roles.enumerated()), id: \.offset) { _, role in
                    AllyCard(role: isOver ? role : nil, width: cardWidth)
                }
                ForEach(Array(state.fallenRoles(of: seat).enumerated()), id: \.offset) { _, role in
                    AllyCard(role: role, width: cardWidth, isFallen: true)
                }
            }
            Group {
                if isAlive { CoinCount(count: state.coins[seat]) } else { Text("Fora").font(.callout).foregroundStyle(.secondary) }
            }
            .frame(height: 20)
            HStack(spacing: 4) {
                ForEach(isAlive ? state.claimedRoles(of: seat) : [], id: \.self) { role in
                    Image(systemName: role.symbol).foregroundStyle(ConchavoStyle.color(role))
                }
            }
            .font(.system(size: 11))
            .frame(height: 14)
            .help("Disse ter, e ninguém desmentiu")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .frame(maxWidth: cardWidth * 4.4)
        .background(ConchavoStyle.panel, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(choose != nil ? Theme.error : isTurn ? Theme.selection : isDeciding ? Theme.faintInk : .clear,
                              style: StrokeStyle(lineWidth: 2, dash: isDeciding && !isTurn && choose == nil ? [4, 3] : []))
        }
        .opacity(isAlive ? 1 : 0.55)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(choose == nil ? [] : .isButton)
    }

    private var label: String {
        var parts = [name(seat)]
        if isAlive {
            parts.append(coins(state.coins[seat]))
            parts.append(state.hands[seat].count == 1 ? "1 aliado" : "2 aliados")
        } else { parts.append("fora") }
        let fallen = state.fallenRoles(of: seat).map(\.name), claimed = state.claimedRoles(of: seat).map(\.name)
        if !fallen.isEmpty { parts.append("perdeu " + fallen.joined(separator: " e ")) }
        if isAlive, !claimed.isEmpty { parts.append("disse ter " + claimed.joined(separator: ", ")) }
        if isTurn { parts.append("na vez") }
        return parts.joined(separator: ", ")
    }
}

/// A tecla que faz a mesma coisa.
struct KeyMark: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 17)
            .background(Theme.ink.opacity(0.12), in: .rect(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}

/// O que já aconteceu, do mais antigo ao mais novo.
struct ConchavoLogView: View {
    let events: [ConchavoEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("História").font(.headline)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(events.indices, id: \.self) { index in
                        Text(events[index].text)
                            .font(.callout)
                            .fontWeight(events[index].isImportant ? .semibold : .regular)
                            .foregroundStyle(events[index].opensTurn || events[index].isImportant ? Theme.ink : Theme.faintInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, events[index].opensTurn && index > 0 ? 7 : 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.automatic)
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(ConchavoStyle.panel, in: .rect(cornerRadius: 12, style: .continuous))
    }
}
