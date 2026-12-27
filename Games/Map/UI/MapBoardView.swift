import MapRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O mapa e as quatro tintas. A tinta escolhida vive aqui: o clique pinta com ela.
struct MapBoardView: View {
    let state: MapState
    let hint: MapHint?
    let session: GameSession<MapRules>
    let requestHint: () -> Void

    @State private var brush = MapColor.first
    @State private var isNoting = false
    /// Região marcada pelo teclado. O mouse a esconde.
    @State private var cursor: Int?
    @State private var drag: (color: MapColor, location: CGPoint)?
    @State private var outlines = OutlineCache()
    @AppStorage("map.showsShapes") private var showsShapes = false
    @Environment(\.accessibilityDifferentiateWithoutColor) private var needsShapes
    @FocusState private var isFocused: Bool

    /// O contorno só muda com o mapa, e a tela se redesenha a cada jogada.
    private final class OutlineCache {
        private var last: (board: MapBoard, outline: MapOutline)?

        func outline(of board: MapBoard) -> MapOutline {
            if let last, last.board == board { return last.outline }
            let outline = MapOutline(of: board)
            last = (board, outline)
            return outline
        }
    }

    private var hasShapes: Bool { showsShapes || needsShapes }

    var body: some View {
        GeometryReader { proxy in
            let isWide = isWide(proxy.size)
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                map
                if !state.isSolved { controls(isWide: isWide) }
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state.board) {
            cursor = nil
            isFocused = true
        }
    }

    /// As tintas ficam onde o mapa perde menos: ao lado em janelas largas, embaixo nas altas.
    private func isWide(_ available: CGSize) -> Bool {
        let paper = state.board.size
        func unit(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
            min(width / CGFloat(paper.columns), height / CGFloat(paper.rows))
        }
        return unit(available.width - 150, available.height) > unit(available.width, available.height - 108)
    }

    // MARK: Mapa

    private var map: some View {
        GeometryReader { proxy in
            let layout = MapLayout(board: state.board, outline: outlines.outline(of: state.board), fitting: proxy.size)
            let painter = MapPainter(state: state, layout: layout, showsShapes: hasShapes, cursor: cursor, hint: hint)

            Canvas { context, _ in painter.draw(&context) }
                .overlay {
                    if let drag {
                        Circle().fill(drag.color.paint).stroke(Theme.ink, lineWidth: 1.5)
                            .frame(width: 22, height: 22)
                            .position(drag.location)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: layout.size.width, height: layout.size.height)
                .contentShape(.rect)
                .gesture(gesture(layout))
                .accessibilityLabel("Mapa")
                .accessibilityChildren { accessibleRegions(layout) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Clicar pinta com a tinta escolhida. Arrastar de uma região pintada a outra leva a cor junto.
    private func gesture(_ layout: MapLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                isFocused = true
                cursor = nil
                guard hypot(value.translation.width, value.translation.height) > 6,
                      let from = layout.region(at: value.startLocation), let color = state.colors[from]
                else { return }
                drag = (color, value.location)
            }
            .onEnded { value in
                let carried = drag?.color
                drag = nil
                guard let from = layout.region(at: value.startLocation), let to = layout.region(at: value.location) else { return }
                if from == to {
                    paint(to, brush)
                } else if let carried, state.colors[to] != carried {
                    session.play(.paint(region: to, color: carried))
                }
            }
    }

    private func accessibleRegions(_ layout: MapLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(state.colors.indices, id: \.self) { region in
                let frame = layout.path(region).boundingRect
                Rectangle()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityLabel(label(region))
                    .accessibilityAction { paint(region, brush) }
            }
        }
    }

    private func label(_ region: Int) -> String {
        var parts = ["Região \(region + 1)"]
        if let color = state.colors[region] {
            parts.append(color.name)
            if state.board.givens[region] != nil { parts.append("impressa") }
            if state.clashes.contains(region) { parts.append("igual a uma vizinha") }
        } else {
            parts.append("sem cor")
            let notes = state.notes[region].colors
            if !notes.isEmpty { parts.append("anotações \(notes.map(\.name).joined(separator: ", "))") }
        }
        let neighbors = state.board.neighbors[region].map { other in
            "\(other + 1) \(state.colors[other]?.name ?? "sem cor")"
        }
        parts.append("vizinhas: \(neighbors.joined(separator: ", "))")
        if hint?.targets.contains(region) == true { parts.append("indicada pela dica") }
        else if hint?.evidence.contains(region) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }

    // MARK: Tintas

    private func controls(isWide: Bool) -> some View {
        let columns = Array(repeating: GridItem(.fixed(48), spacing: 10), count: isWide ? 2 : 4)
        let actions = isWide ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: isWide ? 16 : 10) {
            LazyVGrid(columns: columns, spacing: 8) { ForEach(MapColor.allCases, id: \.self, content: swatch) }
                .fixedSize()
            actions {
                Toggle(isOn: $isNoting) { Label("Anotar", systemImage: "pencil").frame(maxWidth: isWide ? .infinity : nil) }
                    .toggleStyle(.button)
                    .help("Anotar (N)")
                Button {
                    session.play(.fillNotes)
                    isFocused = true
                } label: {
                    Label("Anotar tudo", systemImage: "square.grid.2x2").frame(maxWidth: isWide ? .infinity : nil)
                }
                .help("Anota em cada região sem cor as que nenhuma vizinha tem")
                Toggle(isOn: Binding(get: { hasShapes }, set: { showsShapes = $0 })) {
                    Label("Formas", systemImage: "triangle").frame(maxWidth: isWide ? .infinity : nil)
                }
                .toggleStyle(.button)
                .disabled(needsShapes)
                .help("Mostra uma forma para cada cor")
            }
            .buttonStyle(.action)
            .frame(width: isWide ? 120 : nil)
        }
        .fixedSize()
        .disabled(!session.acceptsInput)
    }

    private func swatch(_ color: MapColor) -> some View {
        Button {
            brush = color
            isFocused = true
        } label: {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                context.fill(MapColor.first.shape(center: center, radius: 18), with: .color(color.paint))
                context.stroke(MapColor.first.shape(center: center, radius: 18), with: .color(Theme.ink.opacity(0.5)), lineWidth: 1)
                if hasShapes {
                    context.stroke(color.shape(center: center, radius: 7), with: .color(Color(light: 0x2A3037, dark: 0x101216)), lineWidth: 1.6)
                }
                if brush == color {
                    context.stroke(MapColor.first.shape(center: center, radius: 22), with: .color(Theme.selection), lineWidth: 3)
                }
            }
            .frame(width: 48, height: 48)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("\(color.name.capitalized) (\(color.rawValue + 1))")
        .accessibilityLabel(color.name.capitalized)
        .accessibilityAddTraits(brush == color ? .isSelected : [])
    }

    // MARK: Ações

    /// Pintar de novo com a mesma cor limpa a região.
    private func paint(_ region: Int, _ color: MapColor) {
        if isNoting {
            session.play(.toggleNote(region: region, color: color))
        } else {
            session.play(state.colors[region] == color ? .erase(region: region) : .paint(region: region, color: color))
        }
    }

    private func move(_ direction: GridDirection) {
        guard let current = cursor else {
            cursor = 0
            return
        }
        cursor = outlines.outline(of: state.board).region(from: current, direction) ?? current
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .upArrow: move(.up)
        case .downArrow: move(.down)
        case .leftArrow: move(.left)
        case .rightArrow: move(.right)
        case .delete, .deleteForward: if let cursor { session.play(.erase(region: cursor)) }
        default:
            let isFirst = press.phase == .down
            if let digit = Int(press.characters), let color = MapColor(rawValue: digit - 1) {
                guard isFirst else { return .handled }
                brush = color
                // Sem região marcada, o número só escolhe a tinta.
                if let cursor { paint(cursor, color) }
                return .handled
            }
            switch press.characters.lowercased() {
            case " ", "\r": if isFirst, let cursor { paint(cursor, brush) }
            case "n": if isFirst { isNoting.toggle() }
            case "h": if isFirst { requestHint() }
            case "0", "\u{7F}", "\u{8}": if let cursor { session.play(.erase(region: cursor)) }
            default: return .ignored
            }
        }
        return .handled
    }
}
