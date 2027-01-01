import FloodRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A grade e, embaixo, as jogadas que restam e um botão por cor.
struct FloodBoardView: View {
    let state: FloodState
    let hint: FloodHint?
    let session: GameSession<FloodRules>
    let requestHint: () -> Void

    var body: some View {
        let painter = FloodPainter(state: state), reachable = state.reachable, area = state.area
        GeometryReader { proxy in
            // As cores ficam onde o tabuleiro perde menos: ao lado em janelas largas, embaixo nas altas.
            let isWide = proxy.size.width - 128 > proxy.size.height - 58
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 14))
            let palette = isWide ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
            let buttons = isWide ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                GridBoard(
                    size: state.size, label: { label($0, area) },
                    onPointer: { event in
                        if event.phase == .began, let cell = event.cell { fill(state.cells[state.size.index(cell)]) }
                    }, onKey: key, draw: painter.draw)
                palette {
                    VStack(spacing: 0) {
                        Text("\(state.movesLeft)")
                            .font(.title2.weight(.semibold).monospacedDigit())
                        Text(state.movesLeft == 1 ? "jogada" : "jogadas")
                            .font(.callout)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(width: 64)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(state.movesLeft == 1 ? "Resta 1 jogada" : "Restam \(state.movesLeft) jogadas")
                    buttons {
                        ForEach(0..<state.colors, id: \.self) { color in button(color, canFill: reachable.contains(color)) }
                    }
                }
                .frame(width: isWide ? 64 : nil, height: isWide ? nil : 44)
            }
        }
    }

    private func button(_ color: Int, canFill: Bool) -> some View {
        let isCurrent = state.color == color, isHinted = hint?.move == .fill(color)
        return Button { fill(color) } label: {
            Canvas { context, size in
                let whole = CGRect(origin: .zero, size: size)
                // A cor que não encosta na área fica menor, além de mais clara.
                let edge: CGFloat = canFill || isCurrent ? 5 : 10
                let shape = Path(roundedRect: whole.insetBy(dx: edge, dy: edge), cornerRadius: 9)
                context.fill(shape, with: .color(FloodInk.fill(color)))
                context.fill(FloodInk.symbol(color, in: whole.insetBy(dx: 12 + edge / 2, dy: 12 + edge / 2)), with: .color(FloodInk.mark(color)))
                if isHinted {
                    context.stroke(Path(roundedRect: whole.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 12), with: .color(Theme.selection), lineWidth: 3)
                } else if isCurrent {
                    context.stroke(Path(roundedRect: whole.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 12), with: .color(Theme.ink), lineWidth: 1.5)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.drawn)
        // A cor da área fica nítida: ela não se escolhe, mas informa.
        .disabled(!canFill && !isCurrent || !session.acceptsInput)
        .help("\(FloodInk.plainName(color).capitalized) (\(color + 1))")
        .accessibilityLabel("\(FloodInk.plainName(color)), \(FloodInk.symbolName(color))")
        .accessibilityValue(isCurrent ? "a cor da sua área" : canFill ? isHinted ? "a dica é esta cor" : "" : "não encosta na sua área")
    }

    private func fill(_ color: Int) {
        guard session.acceptsInput, FloodRules.applying(.fill(color), to: state) != nil else { return }
        session.play(.fill(color))
    }

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let key = press.characters.lowercased(), action: () -> Void
        if key == " " {
            action = { fill(state.cells[state.size.index(point)]) }
        } else if key == "h" {
            action = requestHint
        } else if let number = Int(key), (1...state.colors).contains(number) {
            action = { fill(number - 1) }
        } else {
            return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    private func label(_ point: GridPoint, _ area: Set<Int>) -> String {
        let index = state.size.index(point)
        return "Linha \(point.row + 1), coluna \(point.column + 1), \(FloodInk.plainName(state.cells[index]))" + (area.contains(index) ? ", na sua área" : "")
    }
}
