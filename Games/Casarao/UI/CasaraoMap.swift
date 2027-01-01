import CasaraoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A planta da casa, com as peças. Cômodos são botões; o corredor recebe cliques ladrilho a ladrilho.
struct CasaraoMap: View {
    let state: CasaraoRules.State
    let unit: CGFloat
    /// Para onde dá para ir agora.
    let reach: Set<Place>
    let cursor: GridPoint?
    let go: (Place) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            floor
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tap in
                    let point = GridPoint(Int(tap.location.y / unit), Int(tap.location.x / unit))
                    if House.isHall(point) { go(.hall(point)) }
                })
                .accessibilityHidden(true)
            ForEach(0..<9, id: \.self) { room in
                let frame = rect(House.corners[room])
                RoomTile(room: room, unit: unit, isOpen: reach.contains(.room(room)), hasPassage: state.options.hasPassages) { go(.room(room)) }
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
            doors.allowsHitTesting(false).accessibilityHidden(true)
            ForEach(0..<6, id: \.self) { suspect in
                let center = spot(of: suspect), size = unit * (isCrowded(state.places[suspect]) ? 0.74 : 0.92)
                Pawn(suspect: suspect, size: size, isMine: state.pawns[0] == suspect)
                    .opacity(isPlayed(suspect) ? 1 : 0.62)
                    .offset(x: center.x - size / 2, y: center.y - size / 2)
                    .allowsHitTesting(false)
                    .accessibilityLabel("\(Clue.suspects[suspect].name), \(where: state.places[suspect])")
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: state.places)
        }
        .frame(width: unit * CGFloat(House.size.columns), height: unit * CGFloat(House.size.rows))
    }

    /// Alguém joga com este personagem e continua no caso.
    private func isPlayed(_ suspect: Int) -> Bool { state.pawns.firstIndex(of: suspect).map { !state.isOut[$0] } ?? false }

    private func rect(_ corners: (first: GridPoint, last: GridPoint)) -> CGRect {
        CGRect(x: CGFloat(corners.first.column) * unit, y: CGFloat(corners.first.row) * unit,
               width: CGFloat(corners.last.column - corners.first.column + 1) * unit,
               height: CGFloat(corners.last.row - corners.first.row + 1) * unit)
    }

    /// Com muita gente no cômodo as peças diminuem, para não cobrirem o nome dele.
    private func isCrowded(_ place: Place) -> Bool {
        guard let room = place.room else { return false }
        return state.places.count { $0 == place } > Int((rect(House.corners[room]).width / unit).rounded()) - 1
    }

    /// Onde desenhar a peça: no ladrilho, ou no lugar de cada um no pé do cômodo.
    private func spot(of suspect: Int) -> CGPoint {
        let place = state.places[suspect]
        let together = (0..<6).filter { state.places[$0] == place }, index = together.firstIndex(of: suspect)!
        switch place {
        case .hall(let point):
            let shift = (CGFloat(index) - CGFloat(together.count - 1) / 2) * unit * 0.28
            return CGPoint(x: (CGFloat(point.column) + 0.5) * unit + shift, y: (CGFloat(point.row) + 0.5) * unit)
        case .room(let room):
            let frame = rect(House.corners[room]), isCrowded = isCrowded(place), step = unit * (isCrowded ? 0.76 : 1)
            let columns = min(together.count, Int((frame.width / unit).rounded()) - (isCrowded ? 0 : 1))
            let row = index / columns, column = index % columns
            let inRow = min(columns, together.count - row * columns)
            return CGPoint(x: frame.midX + (CGFloat(column) - CGFloat(inRow - 1) / 2) * step,
                           y: frame.maxY - unit * (isCrowded ? 0.43 : 0.62) - CGFloat(row) * step)
        }
    }

    private var floor: some View {
        let unit = unit, reach = reach, cursor = cursor
        return Canvas { context, _ in
            let tile = context.resolve(.color(CasaraoStyle.hall)), grout = context.resolve(.color(CasaraoStyle.grout))
            let open = context.resolve(.color(Theme.selection.opacity(0.42)))
            context.fill(Path(CGRect(x: 0, y: 0, width: unit * CGFloat(House.size.columns), height: unit * CGFloat(House.size.rows))), with: grout)
            for point in House.size.points where House.isHall(point) {
                let cell = CGRect(x: CGFloat(point.column) * unit, y: CGFloat(point.row) * unit, width: unit, height: unit).insetBy(dx: 0.6, dy: 0.6)
                context.fill(Path(cell), with: tile)
                if reach.contains(.hall(point)) { context.fill(Path(cell), with: open) }
                if cursor == point {
                    context.stroke(Path(roundedRect: cell.insetBy(dx: 1, dy: 1), cornerRadius: 3), with: .color(Theme.selection), lineWidth: 2.5)
                }
            }
            for first in [5, 12] as [CGFloat] {
                let bed = CGRect(x: first * unit, y: 5 * unit, width: 5 * unit, height: 3 * unit)
                context.fill(Path(bed), with: .color(CasaraoStyle.garden))
                for (x, y, r) in [(0.7, 0.7, 0.45), (4.2, 0.8, 0.5), (0.9, 2.3, 0.5), (4.3, 2.3, 0.42)] as [(CGFloat, CGFloat, CGFloat)] {
                    context.fill(Path(ellipseIn: CGRect(x: bed.minX + (x - r) * unit, y: bed.minY + (y - r) * unit, width: 2 * r * unit, height: 2 * r * unit)),
                                 with: .color(CasaraoStyle.bush))
                }
                let pond = CGRect(x: bed.midX - 0.95 * unit, y: bed.midY - 0.8 * unit, width: 1.9 * unit, height: 1.6 * unit)
                context.fill(Path(ellipseIn: pond), with: .color(CasaraoStyle.water))
                context.stroke(Path(ellipseIn: pond), with: .color(CasaraoStyle.paper.opacity(0.7)), lineWidth: 1.5)
            }
        }
    }

    /// As portas ficam por cima das paredes dos cômodos.
    private var doors: some View {
        let unit = unit
        return Canvas { context, _ in
            for door in House.doors {
                let x = (CGFloat(door.inside.column + door.outside.column) / 2 + 0.5) * unit
                let y = (CGFloat(door.inside.row + door.outside.row) / 2 + 0.5) * unit
                let isFlat = door.inside.column == door.outside.column
                let gap = CGRect(x: x - (isFlat ? 0.42 : 0.13) * unit, y: y - (isFlat ? 0.13 : 0.42) * unit,
                                 width: (isFlat ? 0.84 : 0.26) * unit, height: (isFlat ? 0.26 : 0.84) * unit)
                context.fill(Path(gap), with: .color(CasaraoStyle.hall))
                context.stroke(Path(gap), with: .color(CasaraoStyle.wall), lineWidth: 1)
            }
        }
    }
}

extension String.StringInterpolation {
    /// Onde está uma peça, para o VoiceOver.
    mutating func appendInterpolation(where place: Place) {
        appendLiteral(place.room.map { Clue.room($0).phrase } ?? "no corredor")
    }
}

private struct RoomTile: View {
    let room: Int
    let unit: CGFloat
    let isOpen: Bool
    let hasPassage: Bool
    let go: () -> Void

    var body: some View {
        let clue = Clue.room(room), size = max(10, unit * 0.46)
        Button(action: go) {
            ZStack(alignment: .top) {
                Rectangle().fill(CasaraoStyle.floors[room])
                VStack(spacing: 1) {
                    HStack(spacing: 3) {
                        if isOpen { KeyMark("\(room + 1)") } else { Image(systemName: clue.symbol).font(.system(size: size * 0.85)) }
                        Text(clue.name).font(.system(size: size, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.9)
                    }
                    .frame(height: max(15, size * 1.3))
                    if hasPassage, let other = House.passages[room] {
                        Label("Túnel: \(Clue.room(other).name)", systemImage: "arrow.triangle.swap")
                            .labelStyle(.titleOnly)
                            .font(.system(size: max(10, size * 0.72)))
                            .opacity(0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.top, 3)
                .padding(.horizontal, 3)
                Rectangle().strokeBorder(isOpen ? Theme.selection : CasaraoStyle.wall, lineWidth: isOpen ? 3 : 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(clue.name)
        .accessibilityHint(isOpen ? "Dá para ir agora" : "")
        .help(hasPassage && House.passages[room] != nil ? "\(clue.name). Um túnel leva à outra ponta da casa." : clue.name)
    }
}
