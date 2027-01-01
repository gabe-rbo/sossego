import BuracoRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}

/// Os painéis atrás dos jogos de cada lado, com o placar no título.
struct BuracoAreas: View {
    let state: BuracoRules.State
    var draft: BuracoRules.Draft?
    let layout: BuracoLayout

    var body: some View {
        let names = BuracoNames(state.options)
        ZStack(alignment: .topLeading) {
            ForEach(0..<2, id: \.self) { team in
                let area = layout.areas[team]
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.primary.opacity(team == 0 ? 0.07 : 0.035))
                    .placed(in: area)
                Text(title(team, names))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.quietInk)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .placed(in: CGRect(x: area.minX, y: area.minY, width: area.width,
                                       height: BuracoLayout.headerHeight), alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func title(_ team: Int, _ names: BuracoNames) -> String {
        // O placar da partida já está no título; aqui vale o que está na mesa agora.
        let points = state.melds[team].reduce(0) {
            $0 + state.options.points($1.cards) + $1.bonus(state.options)
        }
        var parts = [names.melds(of: team)]
        if team == 0, let draft {
            return "\(parts[0]) · montando: \(tally(draft.points)) de \(tally(state.options.openingMinimum)) pontos"
        }
        if points > 0 { parts.append("\(tally(points)) na mesa") }
        if state.tookMorto[team] { parts.append("pegou o morto") }
        if state.needsOpening(team: team) { parts.append("primeira baixada: \(state.options.openingMinimum)") }
        return parts.joined(separator: " · ")
    }
}

/// Uma etiqueta opaca sobre as cartas.
struct Pill: View {
    let text: String
    var symbol: String?
    var size: CGFloat = 10

    var body: some View {
        HStack(spacing: 2) {
            if let symbol { Image(systemName: symbol).font(.system(size: size * 0.8, weight: .bold)) }
            Text(text)
        }
        .font(.system(size: size, weight: .bold, design: .rounded))
        .foregroundStyle(Theme.onBlock)
        .lineLimit(1)
        .padding(.horizontal, 4)
        .padding(.vertical, 1.5)
        .background(Theme.block, in: .capsule)
    }
}

/// O contorno do curinga de um jogo.
struct WildRing: View {
    let radius: CGFloat
    /// Visível no papel claro das cartas nos dois modos, e diferente da seleção e do cursor.
    static let color = Color(light: 0x7A4FB0, dark: 0x7A4FB0)

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Self.color, lineWidth: 2)
    }
}

/// Etiquetas, contagens, nomes e o cursor. Nada aqui recebe cliques: a mesa é quem os trata.
struct BuracoOverlays: View {
    let state: BuracoRules.State
    /// Os jogos montados e ainda não baixados. Eles já estão em `state`, que aqui é só o desenho.
    let draft: BuracoRules.Draft?
    let layout: BuracoLayout
    let showsNumbers: Bool
    /// Os lugares que podem receber as cartas escolhidas, enquanto o jogador decide.
    let targets: Set<BuracoRules.Target>
    let cursor: BuracoCursor
    let tapMeld: (_ team: Int, _ index: Int) -> Void
    let draw: () -> Void
    let tapPile: () -> Void

    /// Visível no papel claro das cartas e no pano dos dois modos.
    private static let cursorColor = Color(light: 0xC2620A, dark: 0xF08C1E)

    private var names: BuracoNames { BuracoNames(state.options) }
    private var pill: CGFloat { BuracoLayout.pillSize(layout.metrics) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.melds) { meld($0) }
            if targets.contains(.new), let slot = layout.zones.first(where: { $0.id == .newMeld }) { targetRing.placed(in: slot.frame.insetBy(dx: -2, dy: -2)) }
            ForEach(layout.badges) { badge($0) }
            center
            cursorMark
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func meld(_ box: BuracoLayout.MeldBox) -> some View {
        let labels = box.meld.labels(isStacked: BuracoLayout.stacksPills(layout.metrics), options: state.options)
        let number = box.team == 0 && showsNumbers && box.index < 9
        let isTarget = box.team == 0 && targets.contains(.meld(box.index))
        let isDraft = box.team == 0 && draft != nil
        let label = "\(box.team == 0 ? "Jogo \(box.index + 1)\(isDraft ? " montado, ainda não baixado" : "")" : "Jogo adversário"): "
            + box.meld.spokenDescription(state.options)
        return Color.clear
            .overlay(alignment: .topLeading) {
                if let wild = box.wildFrame {
                    WildRing(radius: layout.metrics.cornerRadius)
                        .placed(in: wild.offsetBy(dx: -box.frame.minX, dy: -box.frame.minY))
                }
            }
            .overlay { if isTarget { targetRing.padding(-2) } else if isDraft { draftRing.padding(-2) } }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(labels.indices, id: \.self) { index in
                        Pill(text: labels[index].text, symbol: labels[index].symbol, size: pill)
                    }
                }
                .fixedSize()
                .padding(2)
            }
            .overlay(alignment: .topTrailing) {
                if number {
                    Text("\(box.index + 1)")
                        .font(.system(size: pill, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.cell)
                        .frame(width: pill * 1.5, height: pill * 1.5)
                        .background(Theme.selection, in: .circle)
                        .offset(x: 3, y: -3)
                }
            }
            .placed(in: box.frame)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(isTarget ? "Pode receber as cartas escolhidas" : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tapMeld(box.team, box.index) }
    }

    /// Em volta do jogo inteiro; o curinga e a seleção marcam uma carta só.
    private var targetRing: some View {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 2, style: .continuous)
            .strokeBorder(Theme.selection, lineWidth: 3)
    }

    /// Tracejado: o jogo está montado, mas ainda não foi baixado.
    private var draftRing: some View {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 2, style: .continuous)
            .strokeBorder(Theme.ink, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
    }

    private func badge(_ badge: BuracoLayout.Badge) -> some View {
        let seat = badge.seat
        let count = state.hands[seat].count
        let isTurn = state.phase != .over && state.turn == seat
        let summary = state.turnSummary(of: seat)
        return ZStack(alignment: .topLeading) {
            Pill(text: "\(count)", size: pill + 1)
                .placed(in: badge.stack, alignment: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    if isTurn { Image(systemName: "play.fill").font(.system(size: 8)) }
                    PersonName(names.seat(seat)).font(.system(size: 11.5, weight: .semibold))
                }
                .lineLimit(1)
                Text(summary ?? (isTurn ? "Jogando" : BuracoNames.cards(count)))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.quietInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.96)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background {
                if isTurn {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Theme.cell)
                        .strokeBorder(Theme.selection, lineWidth: 2)
                }
            }
            .placed(in: badge.text, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(names.seat(seat)), \(BuracoNames.cards(count)). \(summary ?? "")\(isTurn ? ". É a vez dele" : "")")
    }

    private var center: some View {
        ZStack(alignment: .topLeading) {
            caption("Monte \(state.stock.count)", under: layout.stockFrame)
                .accessibilityLabel("Monte, \(BuracoNames.cards(state.stock.count)). Comprar")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { draw() }
            if !state.mortos.isEmpty {
                caption(state.mortos.count == 1 ? "1 morto" : "\(state.mortos.count) mortos", under: layout.mortoFrame)
                    .accessibilityLabel("Mortos restantes: \(state.mortos.count)")
            }
            caption("Lixo \(state.pile.count)", under: layout.pileFrame, alignment: .leading)
                .accessibilityLabel(pileLabel)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { tapPile() }
        }
    }

    /// Embaixo das cartas, para não cobrir nenhuma.
    private func caption(_ text: String, under frame: CGRect, alignment: Alignment = .center) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(Theme.quietInk)
            .lineLimit(1)
            .placed(in: CGRect(x: frame.minX, y: frame.maxY + 1, width: frame.width, height: BuracoLayout.captionHeight), alignment: alignment)
    }

    private var pileLabel: String {
        if draft?.usesTop == true { return "Lixo, a carta de cima está em um jogo montado" }
        guard let top = state.pile.last else { return "Lixo vazio" }
        return "Lixo, \(BuracoNames.cards(state.pile.count)), em cima \(top.name)"
    }

    /// Contorno tracejado e seta, para não se confundir com a seleção.
    @ViewBuilder private var cursorMark: some View {
        if cursor.isVisible, let item = layout.handFrames.first(where: { $0.card == cursor.card }) {
            let lift = cursor.isSelected ? layout.metrics.height * 0.08 : 0
            RoundedRectangle(cornerRadius: layout.metrics.cornerRadius, style: .continuous)
                .strokeBorder(Self.cursorColor, style: StrokeStyle(lineWidth: 2.5, dash: [4, 3]))
                .placed(in: item.frame.offsetBy(dx: 0, dy: -lift))
            Image(systemName: "arrowtriangle.up.fill")
                .font(.system(size: 9))
                .foregroundStyle(Self.cursorColor)
                .placed(in: CGRect(x: item.frame.minX, y: item.frame.maxY - lift, width: item.frame.width, height: 8))
        }
    }
}

struct BuracoCursor {
    var card: Card?
    var isVisible = false
    var isSelected = false
}
