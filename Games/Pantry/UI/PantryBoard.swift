import PantryRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O campo: desenho, teclado e mouse.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`, e cada camada só
/// é redesenhada quando o que ela mostra muda.
struct PantryBoard: View {
    let session: RealtimeSession<PantryRules>

    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let unit = max(8, floor(min(proxy.size.width / CGFloat(PantryMaze.size.columns),
                                        proxy.size.height / CGFloat(PantryMaze.size.rows), 52)))
            let size = PantryDrawing(unit: unit).size
            ZStack {
                Live(session) { state, _ in PantryShelves(level: state.level, unit: unit).equatable() }
                Live(session) { state, _ in
                    PantryFood(crumbs: state.crumbs, bells: state.bells,
                               cheese: state.cheese > 0 ? state.maze.start : nil, unit: unit)
                        .equatable()
                }
                Live(session) { state, progress in
                    let ahead = session.isRunning ? progress : 0
                    Canvas { context, _ in
                        MainActor.assumeIsolated {
                            PantryDrawing(unit: unit).drawCreatures(state, progress: ahead, &context)
                        }
                    }
                }
                Live(session) { state, _ in ReadySign(isShown: state.ready > 0 && !session.isPaused).equatable() }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { tap in
                isFocused = true
                if session.isPaused { session.resume() }
                session.send(.go(GridPoint(Int(tap.location.y / unit), Int(tap.location.x / unit))))
            })
            .accessibilityHidden(true)
            .overlay {
                Live(session) { state, _ in
                    FieldLabel(text: "Despensa: \(quantity(state.score, "ponto", "pontos")), \(quantity(state.lives, "vida", "vidas")), "
                        + "\(quantity(state.crumbsLeft, "farelo", "farelos"))")
                        .equatable()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: session.isRunning) {
            if session.isRunning { Task { isFocused = true } }
        }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        guard !session.status.isFinished else { return .ignored }
        if press.key == .space {
            if press.phase == .down { session.isPaused ? session.resume() : session.pause() }
            return .handled
        }
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default:
            switch press.characters.lowercased() {
            case "w": .up
            case "s": .down
            case "a": .left
            case "d": .right
            default: nil
            }
        }
        guard let direction else { return .ignored }
        if press.phase == .down {
            if session.isPaused { session.resume() }
            session.send(.turn(direction))
        }
        return .handled
    }
}

private struct ReadySign: View, Equatable {
    let isShown: Bool

    var body: some View {
        if isShown {
            Text("Prepare-se")
                .font(.title2.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Theme.cell, in: .capsule)
                .allowsHitTesting(false)
        }
    }
}

/// O campo para leitores de tela, refeito só quando o texto muda.
private struct FieldLabel: View, Equatable {
    let text: String

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}
