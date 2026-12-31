import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

/// A paisagem, com as casas livres, a jogada em preparo e as bandeirinhas.
struct VeredasBoard: View {
    let state: VeredasRules.State
    let canPlay: Bool
    @Binding var draft: VeredasDraft?
    @Binding var view: VeredasZoom
    let place: (GridPoint) -> Void

    @State private var hover: GridPoint?
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag = CGSize.zero

    var body: some View {
        GeometryReader { proxy in
            let camera = VeredasCamera(
                land: state.land, size: proxy.size, zoom: view.scale * pinch,
                pan: CGSize(width: view.pan.width + drag.width, height: view.pan.height + drag.height))
            let places = canPlay ? state.current.map { state.land.places(for: $0).map(\.point) } ?? [] : []
            ZStack {
                TilesLayer(tiles: state.land.tiles, camera: camera).equatable()
                Canvas { context, _ in draw(context, camera, places) }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                let cell: GridPoint? = if case .active(let location) = phase { camera.point(at: location) } else { nil }
                let next = cell.flatMap { places.contains($0) ? $0 : nil }
                if next != hover { hover = next }
            }
            // Um gesto só para clicar e arrastar: abaixo de alguns pontos, foi um clique.
            .gesture(DragGesture(minimumDistance: 0)
                .updating($drag) { value, drag, _ in drag = Self.isPan(value) ? value.translation : .zero }
                .onEnded { value in
                    guard Self.isPan(value) else { return tap(value.location, camera) }
                    view.pan.width += value.translation.width
                    view.pan.height += value.translation.height
                })
            .simultaneousGesture(MagnifyGesture().updating($pinch) { value, pinch, _ in pinch = value.magnification }
                .onEnded { view.zoom(by: $0.magnification) })
        }
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paisagem com \(quantity(state.land.tiles.count, "peça", "peças"))")
        .accessibilityValue(draft.map { "Peça na linha \($0.point.row), coluna \($0.point.column)" } ?? "")
    }

    private static func isPan(_ drag: DragGesture.Value) -> Bool {
        hypot(drag.translation.width, drag.translation.height) > 5
    }

    private func tap(_ location: CGPoint, _ camera: VeredasCamera) {
        guard canPlay else { return }
        let cell = camera.point(at: location)
        if let draft, draft.point == cell, camera.tile >= 54, let kind = state.current {
            let reach = camera.tile * 0.13
            for claim in draft.claims + [draft.landing].compactMap({ $0 }) {
                let spot = camera.spot(claim, kind: kind, rotation: draft.rotation, at: cell)
                if hypot(spot.x - location.x, spot.y - location.y) < reach {
                    self.draft?.toggle(claim)
                    return
                }
            }
        }
        place(cell)
    }

    // MARK: Desenho

    private func draw(_ context: GraphicsContext, _ camera: VeredasCamera, _ places: [GridPoint]) {
        let side = camera.tile
        for point in places where point != draft?.point {
            let frame = camera.frame(point).insetBy(dx: side * 0.07, dy: side * 0.07)
            let shape = Path(roundedRect: frame, cornerRadius: side * 0.1)
            context.fill(shape, with: .color(Theme.cell.opacity(0.75)))
            context.stroke(shape, with: .color(Theme.selection), style: StrokeStyle(
                lineWidth: max(1, side * 0.025), dash: [side * 0.1, side * 0.07]))
        }
        if let hover, hover != draft?.point, let kind = state.current,
           let ghost = VeredasDraft(at: hover, near: draft?.rotation ?? 0, in: state) {
            var layer = context
            layer.opacity = 0.65
            VeredasStyle.drawTile(layer, kind, rotation: ghost.rotation, in: camera.frame(hover))
        }

        let perches = (0..<state.options.players).map { state.table.perch(of: $0)?.tile }
        for (index, placed) in state.land.tiles.enumerated() {
            for segment in placed.tile.segments.indices {
                guard let owner = state.land.owner(tile: index, segment) else { continue }
                let spot = camera.spot(segment, kind: placed.kind, rotation: placed.rotation, at: placed.point)
                if perches[owner] == index, placed.tile.nook == segment {
                    VeredasStyle.drawBird(context, player: owner, center: spot, height: max(15, side * 0.4))
                    if owner == state.turn, draft?.flight == .returns {
                        context.stroke(VeredasStyle.circle(spot, max(9, side * 0.25)), with: .color(Theme.selection),
                                       style: StrokeStyle(lineWidth: max(2, side * 0.035), dash: [side * 0.08, side * 0.05]))
                    }
                } else {
                    VeredasStyle.drawBanner(context, player: owner, center: spot, height: max(13, side * 0.36))
                }
            }
        }

        if let draft, let kind = state.current {
            let frame = camera.frame(draft.point)
            VeredasStyle.drawTile(context, kind, rotation: draft.rotation, in: frame)
            if side >= 54 {
                let free = Set(draft.claims + [draft.landing].compactMap { $0 }).subtracting([draft.claim].compactMap { $0 })
                for claim in free.sorted() {
                    let spot = camera.spot(claim, kind: kind, rotation: draft.rotation, at: draft.point)
                    let ring = VeredasStyle.circle(spot, side * 0.085)
                    context.fill(ring, with: .color(.white.opacity(0.85)))
                    context.stroke(ring, with: .color(VeredasStyle.banners[state.turn].color), lineWidth: max(1.5, side * 0.025))
                }
            }
            if let claim = draft.claim {
                let spot = camera.spot(claim, kind: kind, rotation: draft.rotation, at: draft.point)
                if draft.flight == .lands {
                    VeredasStyle.drawBird(context, player: state.turn, center: spot, height: max(15, side * 0.4))
                } else {
                    VeredasStyle.drawBanner(context, player: state.turn, center: spot, height: max(13, side * 0.36))
                }
            }
            context.stroke(Path(frame), with: .color(Theme.selection), lineWidth: max(2.5, side * 0.05))
        } else if state.land.tiles.count > 1, let last = state.land.tiles.last {
            // A última peça posta, por quem quer que tenha sido.
            context.stroke(Path(camera.frame(last.point)), with: .color(.white), lineWidth: max(2.5, side * 0.05))
            context.stroke(Path(camera.frame(last.point)), with: .color(Theme.block), lineWidth: max(1, side * 0.018))
        }
        for event in state.table.events where state.current != nil && event.landmark != .meadow {
            for index in state.land.tiles(inRegionOf: event.segment) {
                let frame = camera.frame(state.land.tiles[index].point).insetBy(dx: side * 0.05, dy: side * 0.05)
                context.stroke(Path(roundedRect: frame, cornerRadius: side * 0.08),
                               with: .color(VeredasStyle.ipe), lineWidth: max(1.5, side * 0.035))
            }
        }
    }
}

/// As peças postas. Só é refeita quando entra uma peça ou a câmera se move.
private struct TilesLayer: View, Equatable {
    let tiles: [Landscape.Placed]
    let camera: VeredasCamera

    var body: some View {
        Canvas { context, size in
            let area = CGRect(origin: .zero, size: size)
            for placed in tiles {
                let frame = camera.frame(placed.point)
                guard frame.intersects(area) else { continue }
                VeredasStyle.drawTile(context, placed.kind, rotation: placed.rotation, in: frame, showsTrees: camera.tile > 18)
            }
        }
    }

    nonisolated static func == (a: Self, b: Self) -> Bool { a.camera == b.camera && a.tiles == b.tiles }
}
