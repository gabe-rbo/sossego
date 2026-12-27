import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

/// Placar, peça da vez e botões, ao lado da paisagem.
struct VeredasPanel: View {
    let state: VeredasRules.State
    let canPlay: Bool
    @Binding var draft: VeredasDraft?
    @Binding var view: VeredasZoom
    let turn: () -> Void
    let confirm: () -> Void

    @State private var showsRemaining = false

    private var names: VeredasNames { VeredasNames(state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            players
            Divider()
            if let kind = state.current {
                tile(kind)
                buttons
                Text(hint)
                    .font(.callout)
                    .foregroundStyle(Theme.quietInk)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                remaining
            } else {
                breakdown
                Spacer(minLength: 0)
            }
            zoomButtons
        }
        .padding(12)
        .frame(width: 214)
        .background(Theme.cell, in: .rect(cornerRadius: 12, style: .continuous))
    }

    // MARK: Placar

    private var players: some View {
        VStack(spacing: 3) {
            ForEach(0..<state.options.players, id: \.self) { player in
                let isTurn = state.current != nil && state.turn == player
                HStack(spacing: 7) {
                    BannerIcon(player: player).frame(width: 17, height: 21)
                    Text(names.name(player)).fontWeight(isTurn ? .bold : .regular).lineLimit(1)
                    Spacer(minLength: 2)
                    Label("\(state.table.flags[player])", systemImage: "flag.fill")
                        .labelStyle(CompactLabel())
                        .foregroundStyle(Theme.quietInk)
                        .help("Bandeirinhas na mão")
                    Text("\(state.table.scores[player])")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .frame(minWidth: 34, alignment: .trailing)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background {
                    if isTurn { RoundedRectangle(cornerRadius: 7).fill(Theme.selection.opacity(0.18)).strokeBorder(Theme.selection) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(names.name(player)): \(points(state.table.scores[player])), "
                    + "\(quantity(state.table.flags[player], "bandeirinha", "bandeirinhas")) na mão" + (isTurn ? ", na vez" : ""))
            }
        }
    }

    /// De onde vieram os pontos, no fim.
    private var breakdown: some View {
        Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Text("")
                ForEach(0..<state.options.players, id: \.self) { BannerIcon(player: $0).frame(width: 15, height: 19) }
            }
            ForEach(Landmark.allCases, id: \.self) { landmark in
                if landmark != .meadow || state.options.scoresMeadows {
                    GridRow {
                        Image(systemName: landmark.symbol)
                            .help(landmark.name)
                            .accessibilityLabel(landmark.name)
                            .gridColumnAlignment(.leading)
                        ForEach(0..<state.options.players, id: \.self) {
                            Text("\(state.table.points(of: $0, from: landmark))").monospacedDigit()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Peça da vez

    private func tile(_ kind: Int) -> some View {
        let side: CGFloat = state.options.players > 3 ? 132 : 158
        let rotation = draft?.rotation ?? 0
        return ZStack(alignment: .topLeading) {
            Canvas { context, size in
                VeredasStyle.drawTile(context, kind, rotation: rotation, in: CGRect(origin: .zero, size: size))
            }
            if canPlay, let draft {
                ForEach(Array(draft.claims.enumerated()), id: \.element) { number, claim in
                    let spot = TileArt.all[kind].spot(claim, rotation: rotation)
                    ClaimButton(number: number + 1, player: state.turn, isOn: draft.claim == claim,
                                label: Tile.all[kind].segments[claim].landmark.name) { self.draft?.toggle(claim) }
                        .position(x: spot.x * side, y: spot.y * side)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1) }
        .frame(maxWidth: .infinity)
        .available(canPlay)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Peça da vez")
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button("Girar", systemImage: "rotate.right", action: turn)
                .labelStyle(.iconOnly)
                .help("Girar (R)")
                .disabled(!canPlay || draft == nil)
            Button(action: confirm) { Text("Confirmar").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
                .help("Confirmar a jogada (Return)")
                .disabled(!canPlay || draft == nil)
        }
        .buttonStyle(.glass)
    }

    private var zoomButtons: some View {
        HStack(spacing: 6) {
            Button("Afastar", systemImage: "minus.magnifyingglass") { view.zoom(by: 1 / 1.3) }.help("Afastar (−)")
            Button("Aproximar", systemImage: "plus.magnifyingglass") { view.zoom(by: 1.3) }.help("Aproximar (+)")
            Spacer(minLength: 0)
            Button("Ver tudo") { view = VeredasZoom() }.disabled(view == VeredasZoom())
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .controlSize(.small)
    }

    private var hint: String {
        guard canPlay else { return [state.news, "Vez de \(names.name(state.turn))."].compactMap { $0 }.joined(separator: "\n") }
        guard let draft else {
            return [state.news, "Escolha uma das casas marcadas."].compactMap { $0 }.joined(separator: "\n")
        }
        if let claim = draft.claim, let kind = state.current {
            return switch Tile.all[kind].segments[claim].landmark {
            case .trail: "Trilha: 1 ponto por peça."
            case .forest: "Mata: 2 pontos por peça e por ipê quando fechar."
            case .lookout: "Mirante: 1 ponto por peça em volta, contando a dele."
            case .meadow: "Campo: 3 pontos no fim por mata fechada que encosta nele. A bandeirinha não volta."
            }
        }
        if state.table.flags[state.turn] == 0 { return "Você está sem bandeirinhas na mão." }
        return draft.claims.isEmpty
            ? "Tudo aqui já tem dono: confirme sem bandeirinha."
            : "Se quiser, ponha uma bandeirinha em um dos números."
    }

    private var remaining: some View {
        Button(state.remaining == 1 ? "Falta 1 peça" : "Faltam \(state.remaining) peças", systemImage: "square.stack.3d.up") {
            showsRemaining = true
        }
        .buttonStyle(.plain)
        .font(.callout)
        .help("Ver quais peças ainda faltam")
        .popover(isPresented: $showsRemaining, arrowEdge: .leading) { RemainingTiles(counts: state.remainingByKind) }
    }
}

private struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 8))
            configuration.title.font(.caption).monospacedDigit()
        }
    }
}

private struct ClaimButton: View {
    let number: Int
    let player: Int
    let isOn: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isOn {
                BannerIcon(player: player).frame(width: 34, height: 42)
            } else {
                Text("\(number)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: 24, height: 24)
                    .background(.white.opacity(0.92), in: .circle)
                    .overlay { Circle().strokeBorder(VeredasStyle.banners[player].color, lineWidth: 2.5) }
            }
        }
        .buttonStyle(.plain)
        .contentShape(.circle)
        .help(label)
        .accessibilityLabel("Bandeirinha: \(label)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// As peças que faltam no saco. É o que qualquer um saberia contando as que já saíram.
private struct RemainingTiles: View {
    let counts: [Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Peças que faltam").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 10), count: 7), spacing: 8) {
                ForEach(counts.indices.filter { counts[$0] > 0 }, id: \.self) { kind in
                    VStack(spacing: 2) {
                        Canvas { context, size in
                            VeredasStyle.drawTile(context, kind, rotation: 0, in: CGRect(origin: .zero, size: size))
                        }
                        .frame(width: 44, height: 44)
                        Text("\(counts[kind])").font(.caption).monospacedDigit()
                    }
                }
            }
        }
        .padding(16)
    }
}
