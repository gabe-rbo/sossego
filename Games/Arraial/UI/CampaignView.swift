import ArraialRules
import DefenseKit
import SuiteUI
import SwiftUI

/// Tela da campanha: fases, escolhas para a partida e melhorias. Cobre toda a área de detalhe.
struct CampaignView: View {
    @Binding var progress: CampaignProgress
    /// Fase da partida aberta, se há uma em andamento.
    let ongoingStage: Int?
    let onContinue: () -> Void
    let onPlay: (Int) -> Void

    @State private var selected: Int
    @State private var width: CGFloat = 520
    @State private var gridWidth: CGFloat = 488
    @FocusState private var isGridFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spacing: CGFloat = 12
    private static let minCard: CGFloat = 150

    init(
        progress: Binding<CampaignProgress>, ongoingStage: Int?,
        onContinue: @escaping () -> Void, onPlay: @escaping (Int) -> Void
    ) {
        _progress = progress
        self.ongoingStage = ongoingStage
        self.onContinue = onContinue
        self.onPlay = onPlay
        _selected = State(initialValue: ongoingStage ?? progress.wrappedValue.frontier)
    }

    /// Quantas colunas cabem; no máximo quatro, para as oito fases fecharem em duas linhas.
    private var columnCount: Int {
        let fit = Int((gridWidth + Self.spacing) / (Self.minCard + Self.spacing))
        return min(4, max(1, fit))
    }

    /// A seleção, desde que a fase exista e esteja aberta.
    private var current: Int {
        Stage.all.indices.contains(selected) && progress.isUnlocked(selected) ? selected : progress.frontier
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CampaignHeader(earned: progress.earned, ongoingStage: ongoingStage, onContinue: onContinue)
                    grid
                    panels
                }
                .padding(16)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: selected) { _, stage in scroller.scrollTo(stage) }
        }
        .safeAreaInset(edge: .bottom) { playBar }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width = $0 })
        .background(Theme.backdrop)
    }

    /// Sempre à vista, para jogar sem rolar a tela.
    private var playBar: some View {
        Button { onPlay(current) } label: {
            Label("Jogar \(Stage.all[current].name) no \(progress.difficulty.name)", systemImage: "play.fill")
                .frame(minWidth: 220)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.extraLarge)
        .keyboardShortcut(.defaultAction)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var grid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: Self.spacing, alignment: .top), count: columnCount)
        return LazyVGrid(columns: columns, spacing: Self.spacing) {
            ForEach(Stage.all.indices, id: \.self) { index in
                StageCard(
                    number: index + 1, stage: Stage.all[index], stars: progress.stars[index],
                    hasMedal: progress.medals[index], isUnlocked: progress.isUnlocked(index),
                    isSelected: index == current,
                    onSelect: {
                        selected = index
                        isGridFocused = true
                    },
                    onPlay: { onPlay(index) })
                    .id(index)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { gridWidth = $0 })
        .focusable()
        .focused($isGridFocused)
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear { isGridFocused = true }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: selected)
    }

    private var panels: some View {
        let layout = width >= 800
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            : AnyLayout(VStackLayout(spacing: 16))
        return layout {
            StageDetails(progress: $progress, stage: Stage.all[current])
            UpgradeList(progress: $progress)
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let step: Int
        switch press.key {
        case .leftArrow: step = -1
        case .rightArrow: step = 1
        case .upArrow: step = -columnCount
        case .downArrow: step = columnCount
        default: return .ignored
        }
        let target = current + step
        // Sem destino, a seta para cima ou para baixo fica livre para rolar a tela.
        guard Stage.all.indices.contains(target), progress.isUnlocked(target) else { return .ignored }
        selected = target
        return .handled
    }
}

private struct CampaignHeader: View {
    let earned: Int
    let ongoingStage: Int?
    let onContinue: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Campanha").font(.title.bold())
                Label("\(earned) de \(CampaignProgress.maximum) estrelas", systemImage: "star.fill")
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if let ongoingStage {
                Button("Continuar em \(Stage.all[ongoingStage].name)", systemImage: "play.fill", action: onContinue)
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
            }
        }
    }
}

private struct StageCard: View {
    let number: Int
    let stage: Stage
    let stars: Int
    let hasMedal: Bool
    let isUnlocked: Bool
    let isSelected: Bool
    let onSelect: () -> Void
    let onPlay: () -> Void

    @State private var isHovered = false

    private var spokenState: String {
        guard isUnlocked else { return "Bloqueada. Vença a fase anterior para abrir." }
        let medal = hasMedal ? "com medalha do Difícil" : "sem medalha"
        return "\(stars) de 3 estrelas, \(medal)"
    }

    private var borderColor: Color {
        if isSelected { return Theme.selection }
        return isHovered && isUnlocked ? Theme.faintInk : Theme.line
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                StageThumbnail(stage: stage)
                    .overlay {
                        if !isUnlocked {
                            Image(systemName: "lock.fill")
                                .font(.title2)
                                .foregroundStyle(Theme.ink)
                                .padding(8)
                                .background(Theme.cell, in: Circle())
                        }
                    }
                    .accessibilityHidden(true)
                HStack(spacing: 4) {
                    Text(stage.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.selection) }
                }
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { index in
                        Image(systemName: index < stars ? "star.fill" : "star")
                    }
                    Spacer(minLength: 0)
                    if hasMedal { Image(systemName: "medal.fill") }
                }
                .foregroundStyle(Theme.ink)
            }
            .padding(8)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(borderColor, lineWidth: isSelected ? 3 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .opacity(isUnlocked ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { if isUnlocked { onPlay() } })
        .disabled(!isUnlocked)
        .onHover { isHovered = $0 }
        .help(isUnlocked ? "Clique duas vezes para jogar" : "Vença a fase anterior para abrir")
        .accessibilityLabel("Fase \(number), \(stage.name)")
        .accessibilityValue(spokenState)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Jogar") { if isUnlocked { onPlay() } }
    }
}

/// Miniatura da fase, desenhada a partir das próprias rotas.
private struct StageThumbnail: View {
    let stage: Stage

    private static let sand = Color(light: 0xE6CF9C, dark: 0xA8905F)
    private static let sandEdge = Color(light: 0x9C8456, dark: 0x5C4C30)
    private static let spot = Color(light: 0xFFFFFF, dark: 0xE4E6E9)
    private static let spotEdge = Color(light: 0x3E4650, dark: 0x0E1013)

    private var ground: Color {
        switch stage.scenery {
        case .field: Color(light: 0xB5D199, dark: 0x33472C)
        case .river: Color(light: 0xA9CFD6, dark: 0x26434C)
        case .marsh: Color(light: 0xAFBF9C, dark: 0x343F31)
        case .coffee: Color(light: 0xC9B08F, dark: 0x473427)
        case .crossroads: Color(light: 0xD3C6A0, dark: 0x45402C)
        case .mountain: Color(light: 0xC2C5C6, dark: 0x3A3E43)
        case .stream: Color(light: 0xA6D2C0, dark: 0x244439)
        case .night: Color(light: 0xA9ADCB, dark: 0x252842)
        }
    }

    var body: some View {
        Canvas { context, size in
            let scale: CGFloat = size.width / CGFloat(ArraialState.width)
            func screen(_ place: Place) -> CGPoint {
                CGPoint(x: CGFloat(place.x) * scale, y: CGFloat(place.y) * scale)
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground))

            let paths: [Path] = stage.routes.map { route in
                var path = Path()
                guard let first = route.samples.first, let last = route.samples.last else { return path }
                path.move(to: screen(first))
                for index in stride(from: 8, to: route.samples.count, by: 8) {
                    path.addLine(to: screen(route.samples[index]))
                }
                path.addLine(to: screen(last))
                return path
            }
            let road: CGFloat = CGFloat(Stage.pathWidth) * scale
            // Todas as bordas primeiro, para os encontros de rotas ficarem lisos.
            let edge = StrokeStyle(lineWidth: road + 2, lineCap: .round, lineJoin: .round)
            for path in paths { context.stroke(path, with: .color(Self.sandEdge), style: edge) }
            let fill = StrokeStyle(lineWidth: road, lineCap: .round, lineJoin: .round)
            for path in paths { context.stroke(path, with: .color(Self.sand), style: fill) }

            let radius: CGFloat = 0.35 * scale
            for place in stage.spots {
                let center = screen(place)
                let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                let dot = Path(ellipseIn: box)
                context.fill(dot, with: .color(Self.spot))
                context.stroke(dot, with: .color(Self.spotEdge), lineWidth: 1)
            }
        }
        .aspectRatio(CGFloat(ArraialState.width / ArraialState.height), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Fase escolhida, dificuldade e herói.
private struct StageDetails: View {
    @Binding var progress: CampaignProgress
    let stage: Stage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(stage.name).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(stage.intro)
                Text("\(stage.waves.count) ondas").foregroundStyle(.secondary)
            }
            heading("Dificuldade")
            Picker("Dificuldade", selection: $progress.difficulty) {
                ForEach(Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            note("Vencer no Difícil dá uma medalha, que vale mais uma estrela.")
            heading("Herói")
            Picker("Herói", selection: $progress.hero) {
                ForEach(HeroKind.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            note(progress.hero.note)
            note("Habilidade: \(progress.hero.skillName). \(progress.hero.skillNote)")
        }
        .modifier(PanelStyle())
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.headline).accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct UpgradeList: View {
    @Binding var progress: CampaignProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Melhorias").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Label("\(progress.available)", systemImage: "star.fill")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Estrelas disponíveis: \(progress.available)")
            }
            ForEach(Talents.Track.allCases, id: \.self) { track in
                UpgradeRow(progress: $progress, track: track)
            }
            Button("Redistribuir", systemImage: "arrow.counterclockwise") { progress.resetTalents() }
                .buttonStyle(.glass)
                .disabled(progress.talents.cost == 0)
                .help("Devolve todas as estrelas gastas")
        }
        .modifier(PanelStyle())
    }
}

private struct UpgradeRow: View {
    @Binding var progress: CampaignProgress
    let track: Talents.Track

    private var symbol: String {
        switch track {
        case .watch: "binoculars.fill"
        case .barracks: "shield.fill"
        case .healer: "leaf.fill"
        case .mortar: "burst.fill"
        case .storm: "cloud.bolt.rain.fill"
        case .militia: "person.3.fill"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(track.name).font(.headline)
                    pips
                }
                Text(track.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(track.name), grau \(progress.talents[track]) de \(Talents.maxGrade). \(track.note)")
            buyButton
        }
    }

    private var pips: some View {
        HStack(spacing: 2) {
            ForEach(0..<Talents.maxGrade, id: \.self) { index in
                Image(systemName: index < progress.talents[track] ? "circle.fill" : "circle")
                    .font(.system(size: 8))
            }
        }
    }

    @ViewBuilder private var buyButton: some View {
        if let price = progress.talents.price(track) {
            let unit = price == 1 ? "estrela" : "estrelas"
            Button { progress.buy(track) } label: {
                HStack(spacing: 3) {
                    Text("\(price)")
                    Image(systemName: "star.fill")
                }
                .frame(minWidth: 44)
            }
            .buttonStyle(.glass)
            .disabled(!progress.canAfford(track))
            .accessibilityLabel("Melhorar \(track.name) por \(price) \(unit)")
        } else {
            Button("Completa") {}
                .buttonStyle(.glass)
                .disabled(true)
                .accessibilityLabel("\(track.name): completa")
        }
    }
}

/// Cartão opaco dos painéis de baixo.
private struct PanelStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
    }
}
