import SuiteCore
import SwiftUI
import VeredasRules

/// De casas para pontos na tela. Sem zoom, tudo o que se pode usar cabe na área.
struct VeredasCamera: Equatable {
    let tile: CGFloat
    /// Canto de cima à esquerda da casa (0, 0).
    let origin: CGPoint

    init(land: Landscape, size: CGSize, zoom: CGFloat, pan: CGSize) {
        var (top, bottom, left, right) = (0, 0, 0, 0)
        for placed in land.tiles {
            top = min(top, placed.point.row)
            bottom = max(bottom, placed.point.row)
            left = min(left, placed.point.column)
            right = max(right, placed.point.column)
        }
        // Uma casa de folga em volta, para as jogadas novas.
        let rows = CGFloat(bottom - top + 3), columns = CGFloat(right - left + 3)
        let fitted = min(size.width / columns, size.height / rows, 150)
        tile = max(8, fitted * zoom)
        origin = CGPoint(
            x: size.width / 2 + pan.width - (CGFloat(left - 1) + columns / 2) * tile,
            y: size.height / 2 + pan.height - (CGFloat(top - 1) + rows / 2) * tile)
    }

    func frame(_ point: GridPoint) -> CGRect {
        CGRect(x: origin.x + CGFloat(point.column) * tile, y: origin.y + CGFloat(point.row) * tile, width: tile, height: tile)
    }

    func point(at location: CGPoint) -> GridPoint {
        GridPoint(Int(((location.y - origin.y) / tile).rounded(.down)), Int(((location.x - origin.x) / tile).rounded(.down)))
    }

    func spot(_ segment: Int, kind: Int, rotation: Int, at point: GridPoint) -> CGPoint {
        let frame = frame(point), spot = TileArt.all[kind].spot(segment, rotation: rotation)
        return CGPoint(x: frame.minX + spot.x * tile, y: frame.minY + spot.y * tile)
    }
}

/// Aproximação e deslocamento escolhidos pelo jogador.
struct VeredasZoom: Equatable {
    private(set) var scale: CGFloat = 1
    var pan = CGSize.zero

    /// O que está no meio da área continua no meio.
    mutating func zoom(by factor: CGFloat) {
        let next = min(4, max(0.6, scale * factor))
        pan = CGSize(width: pan.width * next / scale, height: pan.height * next / scale)
        scale = next
    }
}
