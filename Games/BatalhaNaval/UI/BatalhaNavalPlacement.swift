import AppKit
import BatalhaNavalRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Antes da batalha: a pessoa arruma a frota. Tem o próprio tabuleiro porque a sombra do navio precisa acompanhar o
/// cursor do teclado.
struct BatalhaNavalPlacement: View {
    let state: BatalhaNavalState
    let session: GameSession<BatalhaNavalRules>

    /// Um navio na mão, arrastado pelo mouse ou pego pelo teclado.
    private struct Held {
        var index: Int
        /// Quantas casas depois da proa ele foi pego.
        var offset: Int
        /// Onde ficaria se fosse solto agora.
        var ship: Ship
        var fits: Bool
        var isDrag: Bool
        var start: GridPoint
        var hasMoved = false
    }

    @State private var held: Held?
    @State private var cursor = GridPoint(0, 0)
    @State private var showsCursor = false
    @State private var warning: String?
    @State private var shakes: CGFloat = 0
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A largura das frases e dos botões ao lado do mar.
    private static let side: CGFloat = 200

    private var ships: [Ship] { state.seas[0].ships }

    var body: some View {
        GeometryReader { proxy in
            let margin = BatalhaNavalSeaFrame<EmptyView>.margin
            // As frases e os botões ficam onde o mar perde menos: ao lado em janelas largas, embaixo nas altas.
            let isWide = proxy.size.width - Self.side - 24 > proxy.size.height - 104
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 10))
            let buttons = isWide ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            let cell = max(1, min(GridMetrics.largestCell, (proxy.size.width - margin - (isWide ? Self.side + 24 : 0)) / 10,
                                  (proxy.size.height - margin - (isWide ? 0 : 104)) / 10)
                .rounded(.down))
            layout {
                BatalhaNavalSeaFrame(cell: cell) { board(cell) }
                    .modifier(Shake(animatableData: shakes))
                VStack(spacing: isWide ? 20 : 10) {
                    VStack(spacing: isWide ? 10 : 2) {
                        Text(state.options.allowsTouching
                            ? "Os navios podem se encostar, mas não se cruzar."
                            : "Os navios não podem se encostar, nem na diagonal.")
                        Text(warning ?? (held?.isDrag == false
                            ? "Setas levam o navio, Espaço solta, R gira, Esc desiste."
                            : "Arraste para mover e clique para girar."))
                            .foregroundStyle(warning == nil ? AnyShapeStyle(Theme.quietInk) : AnyShapeStyle(Theme.error))
                            .fontWeight(warning == nil ? .regular : .semibold)
                    }
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .lineLimit(isWide ? 4 : 1)
                    .minimumScaleFactor(0.85)
                    buttons {
                        Button("Sortear", systemImage: "shuffle") { session.play(.shuffle) }
                            .buttonStyle(.action)
                        Button("Começar a batalha", systemImage: "flag.fill") { session.play(.start) }
                            .buttonStyle(.mainAction)
                    }
                    // Em uma sala, quem já está pronto espera o outro.
                    .disabled(!session.acceptsInput)
                    .controlSize(.large)
                }
                .frame(width: isWide ? Self.side : nil)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: ships) {
            held = nil
            warning = nil
        }
    }

    private func board(_ cell: CGFloat) -> some View {
        Canvas { context, _ in draw(&context, cell) }
            .accessibilityLabel("Seu mar")
            .accessibilityChildren { accessibleCells(cell) }
            .overlay {
                BatalhaNavalPointer { phase, location in
                    let point = GridPoint(Int((location.y / cell).rounded(.down)), Int((location.x / cell).rounded(.down)))
                    pointer(phase, BatalhaNavalRules.size.contains(point) ? point : nil)
                }
            }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(phases: [.down, .repeat], action: key)
            .onAppear { isFocused = true }
    }

    // MARK: Desenho

    private func draw(_ context: inout GraphicsContext, _ cell: CGFloat) {
        BatalhaNavalStyle.drawWater(&context, cell)
        for (index, ship) in ships.enumerated() {
            var layer = context
            if held?.index == index { layer.opacity = 0.35 }
            BatalhaNavalStyle.drawShip(&layer, ship, cell)
        }
        if let held, !held.isDrag || held.hasMoved {
            // Cabe: azul e contorno cheio. Não cabe: vermelho, tracejado e riscado.
            let color = held.fits ? Theme.selection : Theme.error
            let path = BatalhaNavalStyle.hullPath(
                BatalhaNavalStyle.rect(held.ship, cell), horizontal: held.ship.isHorizontal)
            context.fill(path, with: .color(color.opacity(0.55)))
            context.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: max(2, cell * 0.09), dash: held.fits ? [] : [cell * 0.18]))
            if !held.fits {
                var cross = Path()
                for point in held.ship.points {
                    let box = BatalhaNavalStyle.rect(point, cell).insetBy(dx: cell * 0.3, dy: cell * 0.3)
                    cross.move(to: CGPoint(x: box.minX, y: box.minY))
                    cross.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                    cross.move(to: CGPoint(x: box.maxX, y: box.minY))
                    cross.addLine(to: CGPoint(x: box.minX, y: box.maxY))
                }
                context.stroke(cross, with: .color(.white), lineWidth: max(1.5, cell * 0.08))
            }
        }
        if showsCursor, isFocused {
            context.stroke(
                Path(roundedRect: BatalhaNavalStyle.rect(cursor, cell).insetBy(dx: 1.5, dy: 1.5),
                     cornerRadius: cell * 0.16),
                with: .color(Theme.selection), lineWidth: 3)
        }
    }

    // MARK: Gestos

    private func pointer(_ phase: BatalhaNavalPointer.Phase, _ point: GridPoint?) {
        switch phase {
        case .began:
            isFocused = true
            showsCursor = false
            warning = nil
            guard let point else { return }
            cursor = point
            // Com um navio pego pelo teclado, o clique o solta ali.
            if held?.isDrag == false {
                move(to: point)
                drop()
            } else {
                held = grab(at: point, isDrag: true)
            }
        case .moved:
            guard held?.isDrag == true else { return }
            guard let point else { return }
            if point != held?.start { held?.hasMoved = true }
            move(to: point)
        case .ended:
            guard let current = held, current.isDrag else { return }
            if !current.hasMoved {
                held = nil
                rotate(current.index, offset: current.offset)
            } else if let point {
                move(to: point)
                drop()
            } else {
                held = nil
            }
        }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
        if let direction {
            warning = nil
            // O primeiro toque só mostra onde o cursor está.
            if showsCursor, BatalhaNavalRules.size.contains(cursor.moved(direction)) {
                cursor = cursor.moved(direction)
                if held?.isDrag == false { move(to: cursor) }
            }
            showsCursor = true
            return .handled
        }
        let isRotate = press.characters.lowercased() == "r" && press.modifiers.isDisjoint(with: [.command, .control, .option])
        guard press.key == .space || press.key == .return || press.key == .escape || isRotate else { return .ignored }
        if press.key == .escape, held == nil { return .ignored }
        // Segurar a tecla não repete a ação.
        guard press.phase == .down else { return .handled }
        warning = nil
        if press.key == .escape {
            held = nil
        } else if press.key == .return {
            if held == nil { session.play(.start) } else { drop() }
        } else if isRotate {
            if let current = held {
                rotateHeld(current)
            } else if let grabbed = grab(at: cursor, isDrag: false) {
                showsCursor = true
                rotate(grabbed.index, offset: grabbed.offset)
            }
        } else {
            showsCursor = true
            if held == nil { held = grab(at: cursor, isDrag: false) } else { drop() }
        }
        return .handled
    }

    // MARK: Navios

    private func grab(at point: GridPoint, isDrag: Bool) -> Held? {
        guard session.acceptsInput, let index = ships.firstIndex(where: { $0.points.contains(point) }) else { return nil }
        let ship = ships[index]
        return Held(index: index, offset: ship.points.firstIndex(of: point)!, ship: ship, fits: true,
                    isDrag: isDrag, start: point)
    }

    /// O navio com a casa `offset` em `point`, empurrado para dentro do mar se preciso.
    private func ship(length: Int, horizontal: Bool, offset: Int, at point: GridPoint) -> Ship {
        let row = horizontal ? point.row : point.row - offset
        let column = horizontal ? point.column - offset : point.column
        let bow = GridPoint(max(0, min(row, horizontal ? 9 : 10 - length)),
                            max(0, min(column, horizontal ? 10 - length : 9)))
        return Ship(bow: bow, length: length, isHorizontal: horizontal)
    }

    private func move(to point: GridPoint) {
        guard var current = held else { return }
        let next = ship(length: current.ship.length, horizontal: current.ship.isHorizontal,
                        offset: current.offset, at: point)
        guard next != current.ship else { return }
        current.ship = next
        current.fits = state.canPlace(current.index, next)
        held = current
    }

    private func drop() {
        guard let current = held else { return }
        held = nil
        if !current.fits {
            refuse("Não cabe ali.")
        } else if current.ship != ships[current.index] {
            session.play(.place(current.index, current.ship))
        }
    }

    /// Gira o navio que o teclado carrega, sem soltar.
    private func rotateHeld(_ current: Held) {
        guard current.ship.length > 1 else { return }
        var next = current
        next.ship = ship(length: current.ship.length, horizontal: !current.ship.isHorizontal,
                         offset: current.offset, at: cursor)
        next.fits = state.canPlace(next.index, next.ship)
        held = next
    }

    /// Gira em torno da casa escolhida ou da proa; se não couber, usa o lugar mais próximo.
    private func rotate(_ index: Int, offset: Int) {
        let old = ships[index]
        // Um bote é igual nas duas direções.
        guard old.length > 1 else { return }
        let horizontal = !old.isHorizontal
        let ideal = ship(length: old.length, horizontal: horizontal, offset: offset, at: old.points[offset])
        func distance(_ point: GridPoint) -> Int { abs(point.row - ideal.bow.row) + abs(point.column - ideal.bow.column) }
        let near = BatalhaNavalRules.size.points.filter { distance($0) <= 2 }
            .sorted { (distance($0), $0) < (distance($1), $1) }
            .map { Ship(bow: $0, length: old.length, isHorizontal: horizontal) }
        let candidates = [ideal, Ship(bow: old.bow, length: old.length, isHorizontal: horizontal)] + near
        if let fit = candidates.first(where: { state.canPlace(index, $0) }) {
            session.play(.place(index, fit))
        } else {
            refuse("Sem espaço para girar aqui.")
        }
    }

    private func refuse(_ text: String) {
        warning = text
        AccessibilityNotification.Announcement(text).post()
        if !reduceMotion { withAnimation(.linear(duration: 0.3)) { shakes += 1 } }
    }

    private func accessibleCells(_ cell: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(BatalhaNavalRules.size.points, id: \.self) { point in
                let box = BatalhaNavalStyle.rect(point, cell)
                Rectangle()
                    .frame(width: cell, height: cell)
                    .offset(x: box.minX, y: box.minY)
                    .accessibilityLabel(label(point))
                    .accessibilityAction {
                        cursor = point
                        if held == nil {
                            held = grab(at: point, isDrag: false)
                        } else {
                            move(to: point)
                            drop()
                        }
                    }
                    .accessibilityAction(named: "Girar") {
                        if let grabbed = grab(at: point, isDrag: false) { rotate(grabbed.index, offset: grabbed.offset) }
                    }
            }
        }
    }

    private func label(_ point: GridPoint) -> String {
        let name = BatalhaNavalStyle.name(point)
        guard let index = ships.firstIndex(where: { $0.points.contains(point) }) else { return "\(name), água" }
        return "\(name), \(ships[index].name.lowercased())" + (held?.index == index ? ", na mão" : "")
    }

    private struct Shake: GeometryEffect {
        var animatableData: CGFloat

        func effectValue(size: CGSize) -> ProjectionTransform {
            ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * .pi * 6), y: 0))
        }
    }
}

/// Apertar, arrastar e soltar, em coordenadas do tabuleiro.
private struct BatalhaNavalPointer: NSViewRepresentable {
    enum Phase { case began, moved, ended }
    let handler: (Phase, CGPoint) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) {
        view.handler = context.environment.isEnabled ? handler : nil
    }

    final class CatcherView: NSView {
        var handler: ((Phase, CGPoint) -> Void)?
        override var isFlipped: Bool { true }
        private func send(_ phase: Phase, _ event: NSEvent) { handler?(phase, convert(event.locationInWindow, from: nil)) }
        override func mouseDown(with event: NSEvent) { send(.began, event) }
        override func mouseDragged(with event: NSEvent) { send(.moved, event) }
        override func mouseUp(with event: NSEvent) { send(.ended, event) }
    }
}
