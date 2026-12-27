import AzulejariaRules
import SuiteUI
import SwiftUI

/// O que o ponteiro faz na planta.
enum Tool: Equatable {
    case hand, eraser
    case build(Machine)

    var machine: Machine? { if case .build(let machine) = self { machine } else { nil } }

    /// Na ordem da barra, que é a das teclas 1 a 9. O túnel não aparece: a esteira o faz sozinha.
    static let machines: [Machine] = [.belt, .pottery, .saw, .rubble, .splitter, .lathe, .press, .glazer, .mixer]
}

/// O que a barra de cima mostra. Ela só é refeita quando um destes valores muda.
struct OrderValues: Equatable {
    var title: String
    var tile: Tile
    var amount, progress, perMinute, coins, completed: Int
    var unlocks: [Machine]
    var levels: [Int]
    var prices: [Int?]
    var affordable: [Bool]

    init(_ state: AzulejariaState) {
        (title, tile, amount, unlocks) = (state.order.title, state.order.tile, state.order.amount, state.order.unlocks)
        (progress, perMinute, coins, completed) = (state.progress, state.perMinute, state.coins, state.completed)
        levels = Upgrade.allCases.map(state.level)
        prices = Upgrade.allCases.map(state.price)
        affordable = prices.map { $0.map { $0 <= state.coins } ?? false }
    }
}

/// A encomenda, as moedas e as melhorias.
struct OrderBar: View {
    let values: OrderValues
    let upgrade: (Upgrade) -> Void

    var body: some View {
        HStack(spacing: 12) {
            OrderView(values: values).equatable()
            UpgradeBar(levels: values.levels, prices: values.prices, affordable: values.affordable, upgrade: upgrade).equatable()
        }
        .frame(height: 60)
    }
}

private struct OrderView: View, Equatable {
    let values: OrderValues

    private var reward: String? {
        let names = values.unlocks.filter { $0 != .tunnelOut }.map(Words.machine)
        return names.isEmpty ? nil : "Libera: " + names.joined(separator: " e ").lowercased()
    }

    var body: some View {
        HStack(spacing: 12) {
            TileView(tile: values.tile)
                .equatable()
                .frame(width: 44, height: 44)
                .padding(7)
                .background(Palette.depot, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                // Sem largura para dizer o que ela libera, fica só o nome; o resto está na dica.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text(values.title).font(.headline)
                        if let reward { Text(reward).font(.callout).foregroundStyle(.secondary) }
                    }
                    .fixedSize()
                    Text(values.title).font(.headline)
                }
                Text(Words.tile(values.tile).firstUppercased).font(.callout).foregroundStyle(.secondary)
                // Na janela estreita, o ritmo sai antes de a contagem ser cortada.
                ViewThatFits(in: .horizontal) {
                    progress(bar: 110, showsRate: true)
                    progress(bar: 80, showsRate: false)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            Label("\(values.coins)", systemImage: "centsign.circle.fill")
                .font(.headline.monospacedDigit())
                .fixedSize()
                .help("Moedas: o depósito paga por qualquer peça, e em dobro pelas da encomenda")
        }
        .help("Encomenda \(values.completed + 1): \(Words.tile(values.tile))" + (reward.map { ". \($0)" } ?? ""))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Encomenda \(values.completed + 1), \(values.title): \(Words.tile(values.tile)). \(values.progress) de \(values.amount) entregues, "
                + "\(values.perMinute) por minuto. \(reward.map { "\($0). " } ?? "")\(quantity(values.coins, "moeda", "moedas"))")
    }

    private func progress(bar: CGFloat, showsRate: Bool) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(.quaternary).frame(width: bar, height: 6).overlay(alignment: .leading) {
                Capsule().fill(Theme.done).frame(width: bar * CGFloat(values.progress) / CGFloat(values.amount))
            }
            Text("\(values.progress) de \(values.amount)").font(.callout.monospacedDigit().weight(.medium))
            if showsRate { Text("\(values.perMinute) por minuto").font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
        }
        .fixedSize()
    }
}

extension String {
    var firstUppercased: String { prefix(1).uppercased() + dropFirst() }
}

private struct UpgradeBar: View, Equatable {
    let levels: [Int]
    let prices: [Int?]
    let affordable: [Bool]
    let upgrade: (Upgrade) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.levels == b.levels && a.prices == b.prices && a.affordable == b.affordable }

    private static let names = ["Esteiras", "Olarias", "Máquinas"]
    private static let symbols = ["arrow.right.to.line", "hammer.fill", "gearshape.2.fill"]
    private static let notes = [
        "As peças andam mais depressa e cabem mais por minuto.", "As jazidas rendem mais.",
        "Serra, torno, prensa, esmalte e misturador trabalham mais depressa.",
    ]

    var body: some View {
        HStack(spacing: 6) { ForEach(Upgrade.allCases, id: \.self, content: button) }
    }

    private func button(_ item: Upgrade) -> some View {
        let index = item.rawValue, isReady = affordable[index], price = prices[index]
        return Button { upgrade(item) } label: {
            VStack(spacing: 1) {
                HStack(spacing: 3) {
                    Image(systemName: Self.symbols[index]).font(.callout)
                    Text("\(levels[index] + 1)").font(.callout.monospacedDigit().weight(.semibold))
                }
                .frame(height: 18)
                Text(Self.names[index]).font(.caption2.weight(.medium))
                HStack(spacing: 2) {
                    if price != nil { Image(systemName: "centsign.circle.fill") }
                    Text(price.map { "\($0)" } ?? "completo")
                }
                .font(.caption2.monospacedDigit())
            }
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 60, height: 50)
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
        .disabled(!isReady)
        .opacity(isReady ? 1 : 0.5)
        .help("\(Self.names[index]), nível \(levels[index] + 1): \(Self.notes[index])")
        .accessibilityLabel("Melhorar \(Self.names[index].lowercased()), nível \(levels[index] + 1), " + (price.map { "\($0) moedas" } ?? "completo"))
        .accessibilityHint(Self.notes[index])
    }
}

/// Ferramentas de construção, desfazer e a vista.
struct ToolBar: View, Equatable {
    let tools: Set<Machine>
    let tool: Tool
    let canUndo: Bool
    let width: CGFloat
    let choose: (Tool) -> Void
    let undo: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.tools == b.tools && a.tool == b.tool && a.canUndo == b.canUndo && a.width == b.width
    }

    private var machines: [Machine] { Tool.machines.filter(tools.contains) }
    private var side: CGFloat { min(66, max(34, (width - 30) / CGFloat(machines.count + 3) - 6)) }

    var body: some View {
        HStack(spacing: 6) {
            button("Mão", "H", "hand.raised.fill", note: "Arraste para passear pela planta. Pare sobre uma casa para saber o que há nela.", isActive: tool == .hand) { choose(.hand) }
            ForEach(machines, id: \.self) { machine in
                button(Words.machine(machine), "\(Tool.machines.firstIndex(of: machine)! + 1)", MachineArt.icon(machine),
                       note: Words.note(machine), isActive: tool == .build(machine)) { choose(.build(machine)) }
            }
            Spacer(minLength: 0)
            button("Borracha", "B", "eraser.fill", note: "Apaga. O botão direito também apaga, com qualquer ferramenta.", isActive: tool == .eraser) { choose(.eraser) }
            button("Desfazer", "Z", "arrow.uturn.backward", note: "Volta a última obra. Shift e Z refaz.", isActive: false, action: undo)
                .disabled(!canUndo)
                .opacity(canUndo ? 1 : 0.45)
        }
        .frame(height: 50)
    }

    private func button(_ name: String, _ key: String, _ symbol: String, note: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.body).frame(height: 20)
                // Sem largura para o nome, fica a tecla.
                Text(side >= 52 ? name : key).font(.caption2.weight(.medium))
            }
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: side, height: 44)
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
        .overlay { if isActive { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection, lineWidth: 2.5) } }
        .help("\(name) (\(key)): \(note)")
        .accessibilityLabel(name)
        .accessibilityHint(note)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Aviso curto sobre a planta.
struct HintView: View, Equatable {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .glassEffect(.regular, in: .capsule)
                .padding(10)
                .allowsHitTesting(false)
        }
    }
}
