import AppKit
import GamaoRules
import SuiteUI
import SwiftUI

/// O que o tabuleiro destaca.
struct GamaoMarks {
    /// Peças que podem andar.
    var movable: Set<GamaoPlace> = []
    var selected: GamaoPlace?
    var targets: Set<GamaoPlace> = []
    var cursor: GamaoPlace?
    /// Onde a última vez deixou peças.
    var last: Set<GamaoPlace> = []
}

struct GamaoPointer {
    enum Phase { case began, moved, ended }
    let phase: Phase
    let location: CGPoint
    let clicks: Int
}

struct GamaoBoardView: View {
    let state: GamaoState
    let tokens: [GamaoPieceTracker.Token]
    let moved: Set<Int>
    let geometry: GamaoGeometry
    let marks: GamaoMarks
    /// Peça sendo arrastada e onde está.
    let lifted: (place: GamaoPlace, location: CGPoint)?
    let onPointer: (GamaoPointer) -> Void
    let onActivate: (GamaoPlace) -> Void

    private var unit: CGFloat { geometry.unit }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in drawBoard(&context) }
                .accessibilityLabel("Tabuleiro de gamão")
                .accessibilityChildren { accessiblePlaces }
            checkers
            Canvas { context, _ in drawMarks(&context) }
                .accessibilityHidden(true)
            cube
            dice
            GamaoPointerCatcher(handler: onPointer)
                .accessibilityHidden(true)
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
    }

    // MARK: Desenho

    private func drawBoard(_ context: inout GraphicsContext) {
        let whole = CGRect(origin: .zero, size: geometry.size)
        context.fill(Path(roundedRect: whole, cornerRadius: unit * 0.35), with: .color(GamaoStyle.frame))
        for area in [geometry.rect(0.2, 0.55, 6, 11.5), geometry.rect(7.2, 0.55, 6, 11.5)] {
            context.fill(Path(area), with: .color(GamaoStyle.surface))
        }
        context.fill(Path(geometry.barRect), with: .color(GamaoStyle.bar))
        for player in GamaoPlayer.allCases {
            context.fill(Path(roundedRect: geometry.trayHalf(player), cornerRadius: unit * 0.12),
                         with: .color(GamaoStyle.surface))
        }
        for point in 1...24 {
            let frame = geometry.pointRect(point)
            let isTop = GamaoGeometry.isTop(point)
            var triangle = Path()
            let base = isTop ? frame.minY : frame.maxY
            triangle.move(to: CGPoint(x: frame.minX + unit * 0.04, y: base))
            triangle.addLine(to: CGPoint(x: frame.midX, y: isTop ? base + unit * 4.7 : base - unit * 4.7))
            triangle.addLine(to: CGPoint(x: frame.maxX - unit * 0.04, y: base))
            triangle.closeSubpath()
            let column = GamaoGeometry.column(of: point)
            context.fill(triangle, with: .color((column + (isTop ? 0 : 1)) % 2 == 0 ? GamaoStyle.pointA : GamaoStyle.pointB))
            let y = isTop ? unit * 0.28 : geometry.size.height - unit * 0.28
            if marks.last.contains(.point(point)) {
                context.fill(Path(roundedRect: CGRect(x: frame.minX + unit * 0.1, y: y - unit * 0.24,
                                                      width: unit * 0.8, height: unit * 0.48),
                                  cornerRadius: unit * 0.2), with: .color(GamaoStyle.marker))
            }
            context.draw(
                Text("\(point)").font(.system(size: max(10, unit * 0.34), weight: .semibold, design: .rounded))
                    .foregroundStyle(marks.last.contains(.point(point)) ? Color.black : GamaoStyle.label),
                at: CGPoint(x: frame.midX, y: y))
        }
    }

    private var checkers: some View {
        ZStack(alignment: .topLeading) {
            ForEach(tokens) { token in
                let isFlat = if case .off = token.place { true } else { false }
                let isLifted = lifted?.place == token.place && token.level == top(token.place) - 1
                GamaoChecker(player: token.player, isFlat: isFlat)
                    .frame(width: isFlat ? unit * 0.84 : geometry.checker, height: isFlat ? unit * 0.28 : geometry.checker)
                    .scaleEffect(isLifted ? 1.15 : 1)
                    .position(isLifted ? lifted!.location : geometry.center(token.place, token.level))
                    .zIndex(isLifted ? 100 : Double(token.level) + (moved.contains(token.id) ? 40 : 0))
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
        .accessibilityHidden(true)
    }

    private func top(_ place: GamaoPlace) -> Int { tokens.count { $0.place == place } }

    /// Números das pilhas altas e destaques, por cima das peças.
    private func drawMarks(_ context: inout GraphicsContext) {
        let counts = Dictionary(grouping: tokens, by: \.place).mapValues { ($0.count, $0[0].player) }
        for (place, (count, player)) in counts {
            let limit: Int? = switch place {
            case .point: 5
            case .bar: 4
            case .off: nil
            }
            guard let limit, count > limit, lifted?.place != place else { continue }
            // Fundo atrás do número, para os anéis não atrapalharem a leitura.
            let badge = CGRect(center: geometry.center(place, limit - 1), side: unit * 0.62)
            context.fill(Path(ellipseIn: badge), with: .color(GamaoStyle.fill(player)))
            context.draw(
                Text("\(count)").font(.system(size: unit * 0.46, weight: .bold, design: .rounded))
                    .foregroundStyle(player == .light ? GamaoStyle.darkPiece : GamaoStyle.lightPiece),
                at: geometry.center(place, limit - 1))
        }
        for place in marks.movable where place != marks.selected {
            guard let count = counts[place]?.0 else { continue }
            ring(&context, at: geometry.center(place, count - 1), color: GamaoStyle.marker, width: unit * 0.07)
        }
        if let selected = marks.selected, let count = counts[selected]?.0, lifted == nil {
            ring(&context, at: geometry.center(selected, count - 1), color: Theme.selection, width: unit * 0.14)
        }
        for place in marks.targets { drawTarget(&context, place, counts[place]) }
        if let cursor = marks.cursor {
            let frame = frame(of: cursor).insetBy(dx: unit * 0.03, dy: unit * 0.03)
            let path = Path(roundedRect: frame, cornerRadius: unit * 0.2)
            context.stroke(path, with: .color(.white), lineWidth: unit * 0.14)
            context.stroke(path, with: .color(Theme.selection), lineWidth: unit * 0.08)
        }
    }

    private func ring(_ context: inout GraphicsContext, at center: CGPoint, color: Color, width: CGFloat) {
        let path = Path(ellipseIn: CGRect(center: center, side: geometry.checker))
        context.stroke(path, with: .color(.black.opacity(0.55)), lineWidth: width + 2)
        context.stroke(path, with: .color(color), lineWidth: width)
    }

    private func drawTarget(_ context: inout GraphicsContext, _ place: GamaoPlace, _ stack: (Int, GamaoPlayer)?) {
        if case .off(let player) = place {
            let path = Path(roundedRect: geometry.trayHalf(player).insetBy(dx: 2, dy: 2), cornerRadius: unit * 0.12)
            context.fill(path, with: .color(GamaoStyle.marker.opacity(0.35)))
            context.stroke(path, with: .color(.black.opacity(0.55)), lineWidth: unit * 0.1 + 2)
            context.stroke(path, with: .color(GamaoStyle.marker), lineWidth: unit * 0.1)
            return
        }
        // Onde a peça vai pousar; numa captura, sobre a peça adversária.
        let isHit = stack.map { $0.0 == 1 && $0.1 != state.turn } ?? false
        let level = isHit ? 0 : stack?.0 ?? 0
        let center = geometry.center(place, level)
        if level > 0 || isHit {
            ring(&context, at: center, color: GamaoStyle.marker, width: unit * 0.12)
        }
        let dot = Path(ellipseIn: CGRect(center: center, side: unit * 0.36))
        context.fill(dot, with: .color(GamaoStyle.marker))
        context.stroke(dot, with: .color(.black.opacity(0.6)), lineWidth: 1.5)
    }

    private func frame(of place: GamaoPlace) -> CGRect {
        switch place {
        case .point(let point): geometry.pointRect(point)
        case .bar(let player):
            geometry.rect(6.2, player == .light ? 7.05 : 1.55, 1, 4)
        case .off(let player): geometry.trayHalf(player)
        }
    }

    // MARK: Dados

    @ViewBuilder private var cube: some View {
        // Numa partida de 1 ponto ninguém pode dobrar.
        if state.scoring.usesCube, state.scoring.target > 1 {
            let offset: CGFloat = switch state.cubeOwner {
            case .light: 0.3
            case .dark: -0.3
            case nil: 0
            }
            Text("\(state.cube)")
                .font(.system(size: unit * 0.44, weight: .bold, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(width: unit * 0.86, height: unit * 0.86)
                .background(GamaoStyle.marker, in: RoundedRectangle(cornerRadius: unit * 0.16))
                .opacity(state.isCrawford ? 0.35 : 1)
                .position(x: geometry.trayRect.midX, y: geometry.middle + offset * unit)
                .accessibilityLabel(cubeLabel)
        }
    }

    private var cubeLabel: String {
        if state.isCrawford { return "Dado de dobrar fora deste jogo, pela regra de Crawford" }
        let owner = state.cubeOwner.map { "com as \($0.name.lowercased())" } ?? "no meio"
        return "Dado de dobrar: \(state.cube), \(owner)"
    }

    @ViewBuilder private var dice: some View {
        if !state.dice.isEmpty {
            let isDouble = state.dice.count == 2 && state.dice[0] == state.dice[1]
            let values = isDouble ? state.dice + state.dice : state.dice
            let center = unit * (state.turn == .light ? 10.2 : 3.2)
            HStack(spacing: unit * 0.22) {
                ForEach(values.indices, id: \.self) { index in
                    GamaoDie(value: values[index], player: state.turn, isUsed: isUsed(index, values, isDouble))
                        .frame(width: unit * 1.1, height: unit * 1.1)
                }
            }
            .position(x: center, y: geometry.middle)
        }
    }

    private func isUsed(_ index: Int, _ values: [Int], _ isDouble: Bool) -> Bool {
        guard state.phase == .moving else { return true }
        return isDouble ? index < values.count - state.remaining.count : !state.remaining.contains(values[index])
    }

    // MARK: VoiceOver

    private var accessiblePlaces: some View {
        let places: [GamaoPlace] = (1...24).map { .point($0) }
            + GamaoPlayer.allCases.flatMap { [.bar($0), .off($0)] }
        return ZStack(alignment: .topLeading) {
            ForEach(places, id: \.self) { place in
                let frame = frame(of: place)
                Rectangle()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityLabel(label(of: place))
                    .accessibilityAction { onActivate(place) }
            }
        }
    }

    private func label(of place: GamaoPlace) -> String {
        var parts: [String] = []
        switch place {
        case .point(let point):
            parts.append("Casa \(point)")
            let owner = GamaoPlayer.allCases.first { state.board.count($0, at: place.own(of: $0)!) > 0 }
            if let owner {
                let count = state.board.count(owner, at: place.own(of: owner)!)
                parts.append("\(count) \(count == 1 ? "peça" : "peças") das \(owner.name.lowercased())")
            } else {
                parts.append("vazia")
            }
        case .bar(let player):
            parts.append("Barra das \(player.name.lowercased()): \(state.board.count(player, at: GamaoStep.bar))")
        case .off(let player):
            parts.append("Retiradas das \(player.name.lowercased()): \(state.board.count(player, at: 0))")
        }
        if marks.selected == place { parts.append("selecionada") }
        if marks.targets.contains(place) { parts.append("destino possível") }
        if marks.movable.contains(place) { parts.append("pode andar") }
        return parts.joined(separator: ", ")
    }
}

extension CGRect {
    fileprivate init(center: CGPoint, side: CGFloat) {
        self.init(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }
}

/// Camada em AppKit, que entrega o arrasto desde o primeiro ponto e conta os cliques.
private struct GamaoPointerCatcher: NSViewRepresentable {
    let handler: (GamaoPointer) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) {
        view.handler = context.environment.isEnabled ? handler : nil
    }

    final class CatcherView: NSView {
        var handler: ((GamaoPointer) -> Void)?

        override var isFlipped: Bool { true }

        private func send(_ phase: GamaoPointer.Phase, _ event: NSEvent) {
            handler?(GamaoPointer(phase: phase, location: convert(event.locationInWindow, from: nil),
                                  clicks: event.clickCount))
        }

        override func mouseDown(with event: NSEvent) { send(.began, event) }
        override func mouseDragged(with event: NSEvent) { send(.moved, event) }
        override func mouseUp(with event: NSEvent) { send(.ended, event) }
    }
}
