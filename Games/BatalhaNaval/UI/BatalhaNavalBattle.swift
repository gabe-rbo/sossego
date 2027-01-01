import BatalhaNavalRules
import SuiteCore
import SuiteUI
import SwiftUI

extension BatalhaNavalState {
    /// O único caminho da tela até os navios do adversário: antes do fim, só os que já foram avisados como afundados.
    var visibleEnemyShips: [Ship] {
        if winner != nil { return seas[1].ships }
        return options.announcesSunk ? seas[1].ships.filter(seas[1].isSunk) : []
    }
}

/// O mar adversário, onde se atira, e ao lado o seu mar e as duas frotas.
struct BatalhaNavalBattle: View {
    let state: BatalhaNavalState
    let session: GameSession<BatalhaNavalRules>
    let marksWake: Bool

    /// Marcas pessoais de "água aqui". Valem só para a tela.
    @State private var notes: Set<GridPoint> = []

    var body: some View {
        GeometryReader { proxy in
            let margin = BatalhaNavalSeaFrame<EmptyView>.margin
            let right = max(160, min(420, proxy.size.width * 0.3)).rounded()
            let gap: CGFloat = proxy.size.width > 700 ? 28 : 14
            let big = max(1, min(GridMetrics.largestCell, (proxy.size.width - right - gap - margin) / 10,
                                 (proxy.size.height - margin - 72) / 10).rounded(.down))
            let small = max(1, min(40, (right - margin) / 10, big * 0.7).rounded(.down))
            let marks = state.marks(on: 1)
            HStack(alignment: .top, spacing: gap) {
                VStack(spacing: 6) {
                    header(RoomNames.opponent.map { "Mar de \($0)" } ?? "Mar do adversário", detail: shotsDetail)
                    BatalhaNavalSeaFrame(cell: big) { enemySea(marks, cell: big) }
                    report(side: 1)
                }
                .frame(width: margin + big * 10)
                VStack(spacing: 6) {
                    header("Seu mar")
                    BatalhaNavalSeaFrame(cell: small) { ownSea(small) }
                    report(side: 0)
                    HStack(alignment: .top, spacing: 8) {
                        BatalhaNavalFleetList(title: "Sua frota", lengths: state.options.fleet.lengths,
                                              afloat: state.seas[0].ships.filter { !state.seas[0].isSunk($0) }.map(\.length))
                        if state.options.announcesSunk {
                            BatalhaNavalFleetList(title: RoomNames.opponent.map { "Frota de \($0)" } ?? "Frota dele", lengths: state.options.fleet.lengths,
                                                  afloat: state.knownAfloat(on: 1))
                        } else {
                            Text("Os afundados não são avisados.")
                                .font(.caption).foregroundStyle(Theme.quietInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.top, 6)
                }
                .frame(width: max(right, margin + small * 10))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var shotsDetail: String? {
        guard state.winner == nil, state.turn == BatalhaNavalRules.person, state.options.shots != .one,
              state.shotsLeft > 1 else { return nil }
        return "\(state.shotsLeft) tiros nesta vez"
    }

    private func header(_ title: String, detail: String? = nil) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer(minLength: 4)
            if let detail { Text(detail).font(.callout).foregroundStyle(Theme.quietInk) }
        }
        .lineLimit(1)
        .frame(height: 18)
        .padding(.leading, BatalhaNavalSeaFrame<EmptyView>.margin)
    }

    // MARK: Avisos

    /// O que o último tiro neste mar deu.
    private func report(side: Int) -> some View {
        let shot = state.seas[side].shots.last
        var word = side == 1 ? "Atire em uma casa" : "\(RoomNames.opponent ?? "Ele") ainda não atirou"
        var detail = " "
        var isHit = false
        if let shot {
            detail = (side == 1 ? "Seu tiro em " : "\(RoomNames.opponent ?? "Computador") em ") + BatalhaNavalStyle.name(shot)
            let ships = side == 1 ? state.visibleEnemyShips : state.seas[0].ships
            isHit = state.marks(on: side)[BatalhaNavalRules.size.index(shot)] != .miss
            if let ship = ships.first(where: { $0.points.contains(shot) && state.seas[side].isSunk($0) }) {
                word = "Afundou o \(ship.name.lowercased())"
            } else {
                word = isHit ? "Acertou" : "Água"
            }
        }
        return VStack(spacing: 0) {
            Text(word)
                .font(shot == nil ? .callout : .headline)
                .foregroundStyle(isHit ? AnyShapeStyle(Theme.error) : AnyShapeStyle(.primary))
            Text(detail).font(.caption).foregroundStyle(Theme.quietInk)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .padding(.leading, BatalhaNavalSeaFrame<EmptyView>.margin)
        .accessibilityElement(children: .combine)
    }

    // MARK: Mar adversário

    /// Casas que só podem ser água, por estarem em volta de um afundado.
    private func wake(_ marks: [SeaMark]) -> Set<GridPoint> {
        guard marksWake, state.options.announcesSunk, !state.options.allowsTouching else { return [] }
        var wake: Set<GridPoint> = []
        for point in BatalhaNavalRules.size.points where marks[BatalhaNavalRules.size.index(point)] == .sunk {
            for row in -1...1 {
                for column in -1...1 {
                    let near = GridPoint(point.row + row, point.column + column)
                    if BatalhaNavalRules.size.contains(near), marks[BatalhaNavalRules.size.index(near)] == .unknown {
                        wake.insert(near)
                    }
                }
            }
        }
        return wake
    }

    private func enemySea(_ marks: [SeaMark], cell: CGFloat) -> some View {
        let wake = wake(marks)
        let ships = state.visibleEnemyShips
        // Sem aviso de afundamento, as marcas nunca dizem "afundado": no fim, quem diz são os navios revelados.
        let sunk = Set(ships.filter(state.seas[1].isSunk).flatMap(\.points))
        let last = state.seas[1].shots.last
        return GridBoard(
            size: BatalhaNavalRules.size,
            maximumCell: cell,
            label: { point in
                var parts = [BatalhaNavalStyle.name(point)]
                switch marks[BatalhaNavalRules.size.index(point)] {
                case .unknown:
                    parts.append(wake.contains(point) ? "água certa" : "sem tiro")
                    if notes.contains(point) { parts.append("marcada como água") }
                    if state.winner != nil, let ship = ships.first(where: { $0.points.contains(point) }) {
                        parts.append("aqui estava o \(ship.name.lowercased())")
                    }
                case .miss: parts.append("água")
                case .hit: parts.append(sunk.contains(point) ? "navio afundado" : "acerto")
                case .sunk: parts.append("navio afundado")
                }
                if point == last { parts.append("último tiro") }
                return parts.joined(separator: ", ")
            },
            onPointer: { event in
                guard event.phase == .began, let point = event.cell else { return }
                if event.button == .primary { fire(point) } else { toggleNote(point, marks) }
            },
            onKey: { point, press in
                guard press.key == .space else { return false }
                if press.phase == .down { fire(point) }
                return true
            },
            draw: { context, metrics in
                drawEnemy(&context, metrics.cell, marks: marks, ships: ships, sunk: sunk, wake: wake)
            },
            overlay: { metrics in
                BatalhaNavalShotLayer(shots: state.seas[1].shots,
                                      isHit: last.map { marks[BatalhaNavalRules.size.index($0)] != .miss } ?? false,
                                      cell: metrics.cell)
            })
    }

    private func drawEnemy(
        _ context: inout GraphicsContext, _ cell: CGFloat, marks: [SeaMark], ships: [Ship], sunk: Set<GridPoint>,
        wake: Set<GridPoint>
    ) {
        BatalhaNavalStyle.drawWater(&context, cell)
        for ship in ships {
            if state.seas[1].isSunk(ship) {
                BatalhaNavalStyle.drawShip(&context, ship, cell, sunk: true)
            } else {
                BatalhaNavalStyle.drawSurvivor(&context, ship, cell)
            }
        }
        for point in BatalhaNavalRules.size.points {
            switch marks[BatalhaNavalRules.size.index(point)] {
            case .unknown:
                if notes.contains(point) {
                    BatalhaNavalStyle.drawNote(&context, point, cell)
                } else if wake.contains(point) {
                    BatalhaNavalStyle.drawWake(&context, point, cell)
                }
            case .miss: BatalhaNavalStyle.drawMiss(&context, point, cell)
            case .hit: BatalhaNavalStyle.drawHit(&context, point, cell, sunk: sunk.contains(point))
            case .sunk: BatalhaNavalStyle.drawHit(&context, point, cell, sunk: true)
            }
        }
        if let last = state.seas[1].shots.last { BatalhaNavalStyle.drawLastShot(&context, last, cell) }
    }

    private func fire(_ point: GridPoint) {
        guard state.turn == BatalhaNavalRules.person else { return }
        if session.play(.fire(point)) { notes.remove(point) }
    }

    private func toggleNote(_ point: GridPoint, _ marks: [SeaMark]) {
        guard state.winner == nil, marks[BatalhaNavalRules.size.index(point)] == .unknown else { return }
        if notes.remove(point) == nil { notes.insert(point) }
    }

    // MARK: Seu mar

    private func ownSea(_ cell: CGFloat) -> some View {
        let sea = state.seas[0]
        let shots = Set(sea.shots)
        return Canvas { context, _ in
            BatalhaNavalStyle.drawWater(&context, cell)
            for ship in sea.ships { BatalhaNavalStyle.drawShip(&context, ship, cell, sunk: sea.isSunk(ship)) }
            for shot in sea.shots {
                if let ship = sea.ship(at: shot) {
                    BatalhaNavalStyle.drawHit(&context, shot, cell, sunk: sea.isSunk(ship))
                } else {
                    BatalhaNavalStyle.drawMiss(&context, shot, cell)
                }
            }
            if let last = sea.shots.last { BatalhaNavalStyle.drawLastShot(&context, last, cell) }
        }
        .accessibilityLabel("Seu mar")
        .accessibilityChildren {
            ZStack(alignment: .topLeading) {
                ForEach(BatalhaNavalRules.size.points, id: \.self) { point in
                    let box = BatalhaNavalStyle.rect(point, cell)
                    let ship = sea.ship(at: point)
                    let content = ship.map {
                        $0.name.lowercased() + (sea.isSunk($0) ? " afundado" : shots.contains(point) ? " atingido" : "")
                    } ?? (shots.contains(point) ? "tiro na água" : "água")
                    Rectangle()
                        .frame(width: cell, height: cell)
                        .offset(x: box.minX, y: box.minY)
                        .accessibilityLabel("\(BatalhaNavalStyle.name(point)), \(content)")
                }
            }
        }
        .overlay {
            BatalhaNavalShotLayer(shots: sea.shots, isHit: sea.shots.last.map { sea.ship(at: $0) != nil } ?? false,
                                  cell: cell)
        }
    }
}
