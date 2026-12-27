import IsletRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A ilha e, ao lado, as obras na mão.
struct IsletBoard: View {
    let state: IsletState
    let session: GameSession<IsletRules>

    @State private var chosen: Building?
    /// A casa apontada, pelo mouse ou pelo teclado.
    @State private var cursor: GridPoint?
    @FocusState private var isFocused: Bool

    /// A obra escolhida enquanto houver dela; senão, a primeira da mão.
    private var selected: Building? {
        if let chosen, state.count(chosen) > 0 { return chosen }
        return Building.allCases.first { state.count($0) > 0 }
    }

    var body: some View {
        HStack(spacing: 16) {
            field
            sidebar
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
    }

    // MARK: Ilha

    private var field: some View {
        GeometryReader { proxy in
            let unit = max(10, floor(min(proxy.size.width / CGFloat(IsletState.size.columns),
                                         proxy.size.height / CGFloat(IsletState.size.rows), 56)))
            let drawing = IsletDrawing(unit: unit)
            Canvas { context, _ in draw(drawing, &context) }
                .frame(width: drawing.size.width, height: drawing.size.height)
                .contentShape(.rect)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location): cursor = point(location, unit)
                    case .ended: cursor = nil
                    }
                }
                .onTapGesture { location in
                    isFocused = true
                    cursor = point(location, unit)
                    build()
                }
                .accessibilityElement()
                .accessibilityLabel(label)
                .accessibilityAddTraits(.allowsDirectInteraction)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func point(_ location: CGPoint, _ unit: CGFloat) -> GridPoint {
        GridPoint(Int(location.y / unit), Int(location.x / unit))
    }

    private var label: String {
        var text = "Ilha \(state.island), \(state.score) pontos."
        if let cursor, let selected, IsletRules.canBuild(selected, at: cursor, in: state) {
            let value = IsletRules.value(of: selected, at: cursor, in: state).total
            text += " \(selected.name) na linha \(cursor.row + 1), coluna \(cursor.column + 1): \(value)."
        }
        return text
    }

    private func draw(_ drawing: IsletDrawing, _ context: inout GraphicsContext) {
        drawing.drawGround(state.grounds, &context)
        drawing.drawBuildings(state.buildings, &context)
        guard let selected, state.offer.isEmpty, !session.status.isFinished else { return }
        // Onde a obra escolhida cabe.
        var spots = Path()
        for point in IsletState.size.points where IsletRules.canBuild(selected, at: point, in: state) {
            let cell = drawing.rect(point)
            spots.addEllipse(in: cell.insetBy(dx: cell.width * 0.43, dy: cell.height * 0.43))
        }
        context.fill(spots, with: .color(Theme.cell.opacity(0.75)))

        guard let cursor, IsletRules.canBuild(selected, at: cursor, in: state) else { return }
        let value = IsletRules.value(of: selected, at: cursor, in: state)
        let cell = drawing.rect(cursor)
        let reach = CGFloat(IsletRules.reach) * drawing.unit
        context.stroke(Path(roundedRect: cell.insetBy(dx: -reach, dy: -reach), cornerRadius: drawing.unit * 0.3),
                       with: .color(Theme.selection.opacity(0.7)),
                       style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        var ghost = context
        ghost.opacity = 0.8
        drawing.draw(selected, in: cell, &ghost)
        context.stroke(Path(roundedRect: cell, cornerRadius: drawing.unit * 0.2), with: .color(Theme.selection),
                       lineWidth: 2)
        for part in value.parts {
            let other = drawing.rect(part.point)
            drawing.tag(part.points, at: CGPoint(x: other.midX, y: other.maxY - drawing.unit * 0.18), &context)
        }
        drawing.tag(value.total, at: CGPoint(x: cell.midX, y: max(drawing.unit * 0.3, cell.minY)), scale: 1.5,
                    &context)
    }

    // MARK: Lateral

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ilha \(state.island)").font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: Double(min(state.score, state.goal)), total: Double(state.goal))
                Text("Próximo lote: faltam \(max(0, state.goal - state.score))")
                Text(state.canSail ? "Já dá para navegar."
                     : "Próxima ilha: faltam \(state.sailingScore - state.islandScore)")
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)

            if !state.offer.isEmpty {
                Text("Escolha um lote").font(.subheadline.weight(.semibold))
                ForEach(state.offer.indices, id: \.self) { number in
                    Button {
                        session.play(.take(number))
                    } label: {
                        HStack(spacing: 2) {
                            ForEach(Array(state.offer[number].buildings.enumerated()), id: \.offset) {
                                BuildingIcon(building: $0.element)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Lote \(number + 1): "
                        + state.offer[number].buildings.map(\.name).joined(separator: ", "))
                }
            }
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Building.allCases.filter { state.count($0) > 0 }, id: \.self) { building in
                        Button {
                            chosen = building
                            isFocused = true
                        } label: {
                            HStack {
                                BuildingIcon(building: building)
                                Text(building.name)
                                Spacer()
                                Text("\(state.count(building))").monospacedDigit().foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(selected == building ? Theme.selection.opacity(0.22) : Theme.cell,
                                        in: .rect(cornerRadius: 10))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help(building.help)
                        .accessibilityAddTraits(selected == building ? .isSelected : [])
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            if let selected {
                Text(selected.help).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.canSail {
                Button("Navegar para outra ilha", systemImage: "sailboat") { session.play(.sail) }
                    .buttonStyle(.glassProminent)
                    .disabled(!state.offer.isEmpty)
            }
        }
        .frame(width: 190)
    }

    // MARK: Ações

    private func build() {
        guard session.acceptsInput, let cursor, let selected else { return }
        session.play(.build(selected, cursor))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), !session.status.isFinished else {
            return .ignored
        }
        let step: (Int, Int)? = switch press.key {
        case .upArrow: (-1, 0)
        case .downArrow: (1, 0)
        case .leftArrow: (0, -1)
        case .rightArrow: (0, 1)
        default: nil
        }
        if let step {
            let middle = GridPoint(IsletState.size.rows / 2, IsletState.size.columns / 2)
            let next = cursor.map { GridPoint($0.row + step.0, $0.column + step.1) } ?? middle
            if IsletState.size.contains(next) { cursor = next }
            return .handled
        }
        if press.key == .space || press.key == .return {
            build()
            return .handled
        }
        // Os números escolhem entre as obras que estão na mão, na ordem da lista.
        let held = Building.allCases.filter { state.count($0) > 0 }
        guard let number = Int(press.characters), held.indices.contains(number - 1) else { return .ignored }
        chosen = held[number - 1]
        return .handled
    }
}
