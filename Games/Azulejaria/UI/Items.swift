import AzulejariaRules
import PlanKit
import SuiteUI
import SwiftUI

/// As peças nas esteiras, com o movimento suavizado entre duas batidas.
struct ItemsDrawing {
    let state: AzulejariaState
    let camera: Camera
    /// Fração do próximo passo da simulação.
    let ahead: Double
    let sprites: TileSprites
    let scale: CGFloat

    /// Lado de uma peça, como fração da casa. Cabem duas por casa.
    static let size: CGFloat = 0.44

    @MainActor
    func draw(in context: GraphicsContext, size: CGSize) {
        let side = camera.cell * Self.size, fraction = state.beatFraction(ahead: ahead)
        // De longe basta um ponto da cor principal.
        let isTiny = side < 7, full = side * (1 + 2 * TileSprites.margin)
        var resolved: [Tile: GraphicsContext.ResolvedImage] = [:]
        var dots: [Int: Path] = [:]
        let columns = camera.columns(size)
        for row in camera.rows(size) {
            for column in columns {
                let cell = row * Plan.width + column, machine = state.machines[cell]
                guard machine.isConveyor || machine == .splitter else { continue }
                for slot in 0..<2 {
                    let tile = state.item(cell, slot)
                    guard !tile.isNone, let place = position(cell, slot, machine, fraction) else { continue }
                    let point = CGPoint(x: (place.x - camera.x) * camera.cell, y: (place.y - camera.y) * camera.cell)
                    if isTiny {
                        let glaze = tile.isPot ? tile.potGlaze : tile.quarter(0)?.glaze ?? tile.quarter(1)?.glaze ?? tile.quarter(2)?.glaze ?? 0
                        dots[glaze, default: Path()].addRect(CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
                        continue
                    }
                    if resolved[tile] == nil { resolved[tile] = sprites.image(tile, side: full, scale: scale).map { context.resolve($0) } }
                    if let image = resolved[tile] {
                        context.draw(image, in: CGRect(x: point.x - full / 2, y: point.y - full / 2, width: full, height: full))
                    }
                }
            }
        }
        for (glaze, path) in dots {
            context.stroke(path, with: .color(.black.opacity(0.5)), lineWidth: 0.8)
            context.fill(path, with: .color(Palette.glaze(glaze)))
        }
    }

    /// Onde a peça está, em casas. `nil` quando está embaixo da terra.
    private func position(_ cell: Int, _ slot: Int, _ machine: Machine, _ fraction: Double) -> CGPoint? {
        let (column, row) = Plan.position(cell), facing = Int(state.facings[cell]), entry = state.entry(cell, slot)
        // Ao longo da casa, da entrada (0) à saída (1). As peças param em 1/4 e 3/4.
        var along = slot == 0 ? 0.25 : 0.75
        if state.didMove(cell, slot) { along -= 0.5 * (1 - fraction) }
        if machine == .tunnelIn, along > 0.62 { return nil }
        if machine == .tunnelOut, along < 0.38 { return nil }
        let middle = CGPoint(x: Double(column) + 0.5, y: Double(row) + 0.5)
        let ways = [(1.0, 0.0), (0.0, 1.0), (-1.0, 0.0), (0.0, -1.0)], into = ways[entry], out = ways[facing]
        // Fora da curva, segue reto; dentro, vai da beirada de entrada à de saída.
        if along < 0 || (entry + 2) & 3 == facing {
            let gone = 0.5 - along
            return CGPoint(x: middle.x + into.0 * gone, y: middle.y + into.1 * gone)
        }
        let a = (1 - along) * (1 - along) * 0.5, b = along * along * 0.5
        return CGPoint(x: middle.x + into.0 * a + out.0 * b, y: middle.y + into.1 * a + out.1 * b)
    }
}

/// Avisos sobre as máquinas paradas. Só muda quando uma para ou volta.
struct TroubleView: View, Equatable {
    struct Sign: Equatable {
        let cell: Int
        let trouble: AzulejariaState.Trouble
    }

    let signs: [Sign]
    let camera: Camera

    init(_ state: AzulejariaState, camera: Camera, size: CGSize) {
        self.camera = camera
        guard camera.cell >= 14 else {
            signs = []
            return
        }
        let columns = camera.columns(size)
        signs = camera.rows(size).flatMap { row in
            columns.compactMap { column in
                let cell = row * Plan.width + column
                guard let trouble = state.trouble(cell), trouble == .doesNotFit || trouble == .wrongItem else { return nil }
                return Sign(cell: cell, trouble: trouble)
            }
        }
    }

    var body: some View {
        Canvas { context, _ in
            for sign in signs {
                let rect = camera.rect(sign.cell), side = rect.width * 0.5
                let badge = CGRect(x: rect.maxX - side * 0.8, y: rect.minY - side * 0.2, width: side, height: side)
                context.fill(Path(ellipseIn: badge), with: .color(Palette.warning))
                context.stroke(Path(ellipseIn: badge), with: .color(.white), lineWidth: 1)
                context.draw(Text("!").font(.system(size: side * 0.75, weight: .heavy)).foregroundStyle(.white), at: CGPoint(x: badge.midX, y: badge.midY))
            }
        }
    }
}
