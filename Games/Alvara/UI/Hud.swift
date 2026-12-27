import AlvaraRules
import SuiteUI
import SwiftUI

/// O que o ponteiro faz na cidade.
enum Tool: Equatable {
    case hand, eraser
    case build(Block)

    var block: Block? {
        switch self {
        case .hand: nil
        case .eraser: .empty
        case .build(let block): block
        }
    }

    static let keys: [(block: Block, key: String)] = [
        (.street, "1"), (.avenue, "2"), (.homes, "3"), (.shops, "4"), (.works, "5"), (.tower, "6"), (.coal, "7"), (.solar, "8"),
        (.park, "9"), (.school, "E"), (.clinic, "S"),
    ]
}

/// O que a barra de cima mostra.
struct TownValues: Equatable {
    var population, milestone, goal, start, money, change, tax: Int
    var homes, shops, works: Int
    var income, upkeep, appeal, comfort: Int
    var isLocked, isInDebt: Bool

    init(_ state: AlvaraState) {
        let survey = state.survey, forecast = state.forecast
        (population, milestone, money, tax) = (survey.population, state.milestone, state.money, state.tax)
        goal = state.milestone < state.goals.count ? state.goals[state.milestone] : 0
        start = state.milestone > 0 ? state.goals[state.milestone - 1] : 0
        (income, upkeep, change) = (forecast.income, forecast.upkeep, forecast.income - forecast.upkeep)
        (homes, shops, works) = (survey.homesWanted, survey.shopsWanted, survey.worksWanted)
        (appeal, comfort) = (survey.appeal, survey.comfort)
        (isLocked, isInDebt) = (state.isUnderIntervention, state.money < 0)
    }
}

struct TownBar: View {
    let values: TownValues
    let setTax: (Int) -> Void

    var body: some View {
        HStack(spacing: 14) {
            people
            Spacer(minLength: 0)
            cash
            demand
            tax
        }
        .lineLimit(1)
        .frame(height: 56)
    }

    private var people: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(Words.stages[values.milestone]).font(.headline)
                Text(Words.number(values.population)).font(.headline.monospacedDigit())
                Image(systemName: "person.2.fill").font(.callout).foregroundStyle(Theme.quietInk)
            }
            if values.goal > 0 {
                HStack(spacing: 8) {
                    let part = min(1, max(0, CGFloat(values.population - values.start) / CGFloat(max(1, values.goal - values.start))))
                    Capsule().fill(.quaternary).frame(width: 80, height: 6).overlay(alignment: .leading) {
                        Capsule().fill(Theme.done).frame(width: 80 * part)
                    }
                    ViewThatFits(in: .horizontal) {
                        Text("\(Words.stages[values.milestone + 1]) com \(Words.number(values.goal))")
                        Text(Words.number(values.goal))
                    }
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(Theme.quietInk)
                }
            } else {
                Text("Todos os marcos alcançados").font(.callout).foregroundStyle(Theme.quietInk)
            }
        }
        .help("Moradores. Bairros valem \(values.comfort) em média, e a cidade atrai \(values.appeal)% da gente que poderia vir.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(Words.stages[values.milestone]), \(quantity(values.population, "morador", "moradores"))"
                + (values.goal > 0 ? ". \(Words.stages[values.milestone + 1]) com \(Words.number(values.goal))" : ""))
    }

    private var cash: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(Words.money(values.money))
                .font(.headline.monospacedDigit())
                .foregroundStyle(values.isInDebt ? Theme.error : Theme.ink)
            Text("\(values.change < 0 ? "−" : "+")\(Words.number(abs(values.change))) por mês")
                .font(.callout.monospacedDigit())
                .foregroundStyle(values.change < 0 ? Theme.error : Theme.quietInk)
        }
        .fixedSize()
        .help("Arrecada \(Words.money(values.income)) e gasta \(Words.money(values.upkeep)) por mês")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Caixa: \(Words.money(values.money)). Arrecada \(Words.money(values.income)) e gasta \(Words.money(values.upkeep)) por mês")
    }

    private var demand: some View {
        HStack(spacing: 8) {
            wanted(.homes, values.homes, "moradores")
            wanted(.shops, values.shops, "empregos no comércio")
            wanted(.works, values.works, "empregos em oficinas")
        }
        .fixedSize()
    }

    private func wanted(_ block: Block, _ count: Int, _ unit: String) -> some View {
        let text = count > 0 ? "Procura: há lugar para mais \(count) \(unit)" : count == 0 ? "Sem procura por \(unit)" : "Sobram \(-count) vagas de \(unit)"
        return VStack(spacing: 2) {
            Image(systemName: BuildingArt.icon(block)).font(.callout)
            HStack(spacing: 1) {
                Image(systemName: count > 0 ? "arrow.up" : count < 0 ? "arrow.down" : "equal").font(.caption2.weight(.bold))
                Text("\(min(999, abs(count)))").font(.caption.monospacedDigit().weight(.medium))
            }
            .foregroundStyle(count > 0 ? Theme.done : Theme.quietInk)
        }
        .frame(minWidth: 34)
        .help("\(Words.block(block)). \(text)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Words.block(block)). \(text)")
    }

    private var tax: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                step("minus", "Baixar o imposto", values.tax - 1)
                Text("\(values.tax)%").font(.headline.monospacedDigit()).frame(width: 38)
                step("plus", "Subir o imposto", values.tax + 1)
            }
            Text(values.isLocked ? "Intervenção" : "Imposto").font(.caption2.weight(.medium)).foregroundStyle(Theme.quietInk)
        }
        .fixedSize()
        .help(values.isLocked ? "O Estado fixou o imposto até o fim da intervenção" : "Imposto alto rende mais e espanta gente e oficinas")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Imposto de \(values.tax)%")
    }

    private func step(_ symbol: String, _ name: String, _ tax: Int) -> some View {
        Button { setTax(tax) } label: {
            Image(systemName: symbol).font(.callout.weight(.semibold)).foregroundStyle(Theme.ink).frame(width: 24, height: 24).contentShape(.circle)
        }
        .buttonStyle(.drawn)
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(values.isLocked || !AlvaraState.taxes.contains(tax))
        .accessibilityLabel(name)
    }
}

/// O pedido dos moradores.
struct RequestView: View, Equatable {
    let request: Request
    let now: Int
    let isShort: Bool
    let refuse: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.request == b.request && a.now == b.now && a.isShort == b.isShort }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "megaphone.fill").font(.callout)
            if !isShort { Text(Words.request(request)).font(.callout.weight(.medium)) }
            Text(Words.progress(request, now)).font(.callout.monospacedDigit()).foregroundStyle(Theme.quietInk)
            Text("+\(Words.money(request.reward))").font(.callout.monospacedDigit().weight(.medium)).foregroundStyle(Theme.done)
            Button(action: refuse) { Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 20, height: 20).contentShape(.circle) }
                .buttonStyle(.plain)
                .help("Recusar. Outro pedido vem na virada do mês.")
                .accessibilityLabel("Recusar o pedido")
        }
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: .capsule)
        .help(Words.request(request))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pedido dos moradores")
    }
}

struct ToolBar: View, Equatable {
    let milestone: Int
    let tool: Tool
    let lens: Lens
    let canUndo: Bool
    let width: CGFloat
    let choose: (Tool) -> Void
    let look: (Lens) -> Void
    let undo: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.milestone == b.milestone && a.tool == b.tool && a.lens == b.lens && a.canUndo == b.canUndo && a.width == b.width
    }

    private var tools: [(block: Block, key: String)] { Tool.keys.filter { $0.block.milestone <= milestone } }
    private var side: CGFloat { min(66, max(30, (width - 24) / CGFloat(tools.count + 4) - 5)) }

    var body: some View {
        HStack(spacing: 5) {
            button("Mão", "H", "hand.raised.fill", note: "Arraste para passear. Pare sobre uma casa para saber o que há nela.", isActive: tool == .hand) { choose(.hand) }
            ForEach(tools, id: \.block) { item in
                button(Words.short(item.block), item.key, BuildingArt.icon(item.block), title: Words.block(item.block),
                       note: "\(Words.money(item.block.price)), \(Words.money(item.block.upkeep)) por mês. \(Words.note(item.block))",
                       isActive: tool == .build(item.block)) { choose(.build(item.block)) }
            }
            Spacer(minLength: 0)
            button("Demolir", "B", "hammer.fill", note: "Arraste sobre o que vai abaixo. O botão direito também demole.", isActive: tool == .eraser) { choose(.eraser) }
            button("Desfazer", "Z", "arrow.uturn.backward", note: "Volta a última obra e devolve o dinheiro, por alguns dias.", isActive: false, action: undo)
                .disabled(!canUndo)
                .available(canUndo)
            lenses
        }
        .frame(height: 50)
    }

    private var lenses: some View {
        Menu {
            ForEach(Lens.allCases, id: \.self) { item in
                Button { look(item) } label: { Label(item.name, systemImage: lens == item ? "checkmark" : item.symbol) }
            }
        } label: {
            face(lens == .none ? "Mapas" : lens.name, "M", lens == .none ? "square.3.layers.3d" : lens.symbol)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
        .overlay { if lens != .none { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection, lineWidth: 2.5).allowsHitTesting(false) } }
        .help("Mapas (M): luz, água, valor do terreno, fumaça, trânsito, escola e posto")
        .accessibilityLabel("Mapas")
        .accessibilityValue(lens.name)
    }

    private func face(_ name: String, _ key: String, _ symbol: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(.body).frame(height: 20)
            // Sem largura para o nome, fica a tecla.
            Text(side >= 48 ? name : key).font(.caption2.weight(.medium))
        }
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .frame(width: side, height: 44)
        .contentShape(.rect(cornerRadius: 12))
    }

    private func button(
        _ name: String, _ key: String, _ symbol: String, title: String? = nil, note: String, isActive: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { face(name, key, symbol) }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
            .overlay { if isActive { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection, lineWidth: 2.5) } }
            .help("\(title ?? name) (\(key)): \(note)")
            .accessibilityLabel(title ?? name)
            .accessibilityHint(note)
            .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// A linha entre o mapa e as ferramentas: o aviso do momento e o pedido dos moradores, sem cobrir a cidade.
struct InfoRow: View, Equatable {
    static let height: CGFloat = 30

    let text: String?
    let request: Request?
    let now: Int
    let refuse: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.text == b.text && a.request == b.request && a.now == b.now }

    var body: some View {
        Group {
            if let request {
                // Sem largura para os dois por extenso, o pedido se resume ao andamento.
                ViewThatFits(in: .horizontal) {
                    row(request, isShort: false).fixedSize(horizontal: true, vertical: false)
                    row(request, isShort: true)
                }
            } else {
                hint
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
    }

    private func row(_ request: Request, isShort: Bool) -> some View {
        HStack(spacing: 14) {
            hint
            RequestView(request: request, now: now, isShort: isShort, refuse: refuse).fixedSize()
        }
    }

    private var hint: some View {
        Text(text ?? " ")
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .help(text ?? "")
            .accessibilityHidden(text == nil)
    }
}
