import CorreioRules
import SuiteUI
import SwiftUI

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

/// As cartas que alguém já jogou, em ordem.
struct Discards: View {
    let guests: [Guest]
    let width: CGFloat

    var body: some View {
        HStack(spacing: guests.count > 4 ? -width * 0.35 : 3) {
            ForEach(Array(guests.enumerated()), id: \.offset) { _, guest in NoteCard(guest: guest, width: width) }
        }
        .frame(height: width * 1.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(guests.isEmpty ? "Nada jogado" : "Jogou " + guests.map(\.name).joined(separator: ", "))
    }
}

struct CorreioSeatView: View {
    let state: CorreioRules.State
    let seat: Int
    /// Quando dá para escolher este lugar.
    let choose: (() -> Void)?
    let cardWidth: CGFloat

    private var isIn: Bool { state.isIn(seat) }
    private var isRoundOver: Bool { state.phase != .play }
    private var isTurn: Bool { !isRoundOver && state.turn == seat }
    /// A carta, se a pessoa a viu ou se a rodada acabou.
    private var guest: Guest? { isRoundOver ? state.guest(of: seat) : state.known(by: 0, of: seat) }

    var body: some View {
        if let choose {
            Button(action: choose) { content }.buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                if choose != nil { KeyMark("\(seat)") }
                Text(name(seat)).font(.callout).fontWeight(isTurn ? .bold : .medium).lineLimit(1)
                if state.isProtected(seat), isIn {
                    Image(systemName: Guest.godmother.symbol)
                        .font(.system(size: 11))
                        .foregroundStyle(CorreioStyle.color(.godmother))
                        .help("Protegido até jogar de novo")
                }
            }
            Hearts(count: state.wins[seat], goal: state.options.goal)
            ZStack {
                if isIn {
                    NoteCard(guest: guest, width: cardWidth)
                        .overlay(alignment: .bottomTrailing) {
                            if guest != nil, !isRoundOver {
                                Image(systemName: "eye.circle.fill").foregroundStyle(Theme.ink).background(CorreioStyle.paper, in: .circle)
                                    .offset(x: 4, y: 4).help("Você viu esta carta")
                            }
                        }
                } else {
                    Text("Fora").font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(height: cardWidth * 1.4)
            Discards(guests: state.discardedGuests(of: seat), width: cardWidth * 0.5)
        }
        .padding(8)
        .frame(maxWidth: 200)
        .background(CorreioStyle.panel, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(choose != nil ? Theme.error
                    : isRoundOver && state.roundWinners.contains(seat) ? CorreioStyle.heart
                    : isTurn ? Theme.selection : .clear, lineWidth: 2)
        }
        .opacity(isIn ? 1 : 0.6)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(choose == nil ? [] : .isButton)
    }

    private var label: String {
        var parts = [name(seat), "\(state.wins[seat]) de \(state.options.goal) rodadas"]
        if !isIn { parts.append("fora da rodada") } else if let guest { parts.append("tem \(guest.withArticle)") }
        if state.isProtected(seat), isIn { parts.append("protegido") }
        let discards = state.discardedGuests(of: seat)
        if !discards.isEmpty { parts.append("jogou " + discards.map(\.name).joined(separator: ", ")) }
        if isTurn { parts.append("na vez") }
        return parts.joined(separator: ", ")
    }
}

/// Todas as cartas do baralho e quantas ainda não apareceram.
struct GuestList: View {
    let state: CorreioRules.State

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Quem está na festa").font(.headline)
            ForEach(Guest.allCases, id: \.self) { guest in
                let seen = state.seenCount(of: guest)
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("\(guest.rawValue)")
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(CorreioStyle.color(guest))
                        .frame(width: 15)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(guest.name).font(.callout.weight(.semibold))
                            Spacer(minLength: 2)
                            ForEach(0..<guest.copies, id: \.self) { index in
                                Image(systemName: index < seen ? "circle" : "circle.fill")
                                    .font(.system(size: 7))
                                    .foregroundStyle(index < seen ? Theme.faintInk : CorreioStyle.color(guest))
                            }
                        }
                        Text(guest.summary).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                }
                .opacity(seen == guest.copies ? 0.45 : 1)
                .help(guest.power)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(guest.rawValue), \(guest.name): \(guest.summary). \(seen) de \(guest.copies) já saíram")
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(CorreioStyle.panel, in: .rect(cornerRadius: 12, style: .continuous))
    }
}

/// A mesma lista em uma linha, para quando não cabe ao lado. Um clique abre a lista inteira.
struct GuestStrip: View {
    let state: CorreioRules.State
    @State private var showsList = false

    var body: some View {
        Button { showsList = true } label: {
            HStack(spacing: 0) {
                ForEach(Guest.allCases, id: \.self) { guest in
                    let seen = state.seenCount(of: guest)
                    VStack(spacing: 2) {
                        HStack(spacing: 3) {
                            Text("\(guest.rawValue)").font(.system(size: 13, weight: .heavy, design: .rounded))
                            Image(systemName: guest.symbol).font(.system(size: 10))
                        }
                        .frame(height: 15)
                        HStack(spacing: 2) {
                            ForEach(0..<guest.copies, id: \.self) { index in
                                Image(systemName: index < seen ? "circle" : "circle.fill").font(.system(size: 5))
                            }
                        }
                    }
                    .foregroundStyle(CorreioStyle.color(guest))
                    .opacity(seen == guest.copies ? 0.4 : 1)
                    .frame(maxWidth: .infinity)
                    .help("\(guest.name): \(guest.power)")
                }
            }
            .padding(.vertical, 4)
            .background(CorreioStyle.panel, in: .rect(cornerRadius: 9, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quem está na festa")
        .popover(isPresented: $showsList, arrowEdge: .bottom) { GuestList(state: state).frame(width: 236, height: 400) }
    }
}
