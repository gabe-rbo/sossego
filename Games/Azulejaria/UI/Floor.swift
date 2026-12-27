import AzulejariaRules
import PlanKit
import SuiteUI
import SwiftUI

/// O que a planta tem de parado. Só muda quando o jogador constrói, então vai em views `Equatable`.
struct Layout: Equatable {
    let revision: Int
    let ground: [UInt8]
    private(set) var machines: [Machine]
    private(set) var facings: [UInt8]

    init(_ state: AzulejariaState) {
        (revision, ground, machines, facings) = (state.revision, state.ground, state.machines, state.facings)
    }

    /// Como a planta ficaria com esta obra.
    func applying(_ placements: [Placement]) -> Layout {
        var copy = self
        for placement in placements { (copy.machines[placement.cell], copy.facings[placement.cell]) = (placement.machine, UInt8(placement.facing)) }
        return copy
    }

    /// As listas só mudam junto com a revisão, dentro de uma partida; o chão separa uma partida da outra.
    static func == (a: Layout, b: Layout) -> Bool { a.revision == b.revision && a.ground == b.ground }
}

/// Piso, jazidas e transportes: o que fica por baixo das peças.
struct FloorView: View, Equatable {
    let layout: Layout
    let camera: Camera

    var body: some View { Canvas { context, size in draw(in: context, size: size) } }

    func draw(in context: GraphicsContext, size: CGSize) {
        let columns = camera.columns(size), rows = camera.rows(size), side = camera.cell
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.outside))
        guard !columns.isEmpty, !rows.isEmpty else { return }
        let corner = camera.rect(0).origin
        let field = CGRect(x: corner.x, y: corner.y, width: side * CGFloat(Plan.width), height: side * CGFloat(Plan.height))
        context.fill(Path(field), with: .color(Palette.floor))

        for row in rows {
            for column in columns { drawDeposit(row * Plan.width + column, context) }
        }
        if side >= 16 {
            var lines = Path()
            for column in columns.lowerBound...columns.upperBound {
                let x = field.minX + CGFloat(column) * side
                lines.move(to: CGPoint(x: x, y: max(0, field.minY)))
                lines.addLine(to: CGPoint(x: x, y: min(size.height, field.maxY)))
            }
            for row in rows.lowerBound...rows.upperBound {
                let y = field.minY + CGFloat(row) * side
                lines.move(to: CGPoint(x: max(0, field.minX), y: y))
                lines.addLine(to: CGPoint(x: min(size.width, field.maxX), y: y))
            }
            context.stroke(lines, with: .color(Palette.grid), lineWidth: 1)
        }
        for row in rows {
            for column in columns {
                let cell = row * Plan.width + column
                switch layout.machines[cell] {
                case .belt: BeltArt.draw(sides: BeltArt.sources(cell, layout), facing: Int(layout.facings[cell]), in: camera.rect(cell), context)
                case .tunnelIn, .tunnelOut, .splitter:
                    BeltArt.draw(sides: [2], facing: Int(layout.facings[cell]), in: camera.rect(cell), context)
                default: break
                }
            }
        }
    }

    private func drawDeposit(_ cell: Int, _ context: GraphicsContext) {
        guard let deposit = Deposit(code: layout.ground[cell]) else { return }
        let rect = camera.rect(cell), code = layout.ground[cell]
        let color = switch deposit {
        case .clay: Palette.clay
        case .pigment(let glaze): Palette.glaze(glaze).opacity(0.55)
        }
        // Arredonda só os cantos que dão para fora da jazida.
        func same(_ side: Int) -> Bool { Plan.neighbor(cell, side).map { layout.ground[$0] == code } ?? false }
        let radius = rect.width * 0.4
        func round(_ a: Int, _ b: Int) -> CGFloat { same(a) || same(b) ? 0 : radius }
        let radii = RectangleCornerRadii(topLeading: round(2, 3), bottomLeading: round(1, 2), bottomTrailing: round(0, 1), topTrailing: round(3, 0))
        context.fill(Path(roundedRect: rect.insetBy(dx: -0.25, dy: -0.25), cornerRadii: radii), with: .color(color))
        guard layout.machines[cell] == .empty, rect.width >= 12 else { return }
        // A figura diz o que há ali sem depender da cor.
        switch deposit {
        case .clay(let motif): MotifArt.draw(motif, in: rect.insetBy(dx: rect.width * 0.27, dy: rect.width * 0.27), color: Palette.clayMark, context)
        case .pigment(let glaze): MotifArt.drops(glaze, in: rect.insetBy(dx: rect.width * 0.24, dy: rect.width * 0.24), context)
        }
    }
}

enum MotifArt {
    /// O relevo sozinho, em uma cor.
    static func draw(_ motif: Int, in rect: CGRect, color: Color, _ context: GraphicsContext) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        switch motif {
        case 1:
            path.move(to: at(0, 0))
            path.addQuadCurve(to: at(1, 1), control: at(1, 0))
            path.addQuadCurve(to: at(0, 0), control: at(0, 1))
        case 2:
            for radius in [0.45, 0.95] as [CGFloat] {
                var arc = Path()
                arc.addArc(center: at(0, 0), radius: radius * rect.width, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
                context.stroke(arc, with: .color(color), lineWidth: rect.width * 0.2)
            }
            return
        case 3:
            path.addLines([at(1, 0), at(1, 1), at(0, 1)])
        default:
            path.addLines((0..<8).map { step in
                let angle = CGFloat(step) * .pi / 4, reach: CGFloat = step % 2 == 0 ? 0.56 : 0.2
                return at(0.5 + cos(angle) * reach, 0.5 + sin(angle) * reach)
            })
        }
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    /// Uma gota para o azul, duas para o amarelo, três para o vermelho.
    static func drops(_ glaze: Int, in rect: CGRect, _ context: GraphicsContext) {
        let count = glaze == 1 ? 1 : glaze == 2 ? 2 : 3
        let width = rect.width * 0.34, height = rect.height * 0.62
        for index in 0..<count {
            let x = rect.midX + (CGFloat(index) - CGFloat(count - 1) / 2) * width * 1.08
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: rect.midY - height / 2))
            drop.addQuadCurve(to: CGPoint(x: x + width / 2, y: rect.midY + height * 0.22), control: CGPoint(x: x + width * 0.42, y: rect.midY - height * 0.1))
            drop.addArc(center: CGPoint(x: x, y: rect.midY + height * 0.22), radius: width / 2, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            drop.addQuadCurve(to: CGPoint(x: x, y: rect.midY - height / 2), control: CGPoint(x: x - width * 0.42, y: rect.midY - height * 0.1))
            context.fill(drop, with: .color(Palette.glaze(glaze)))
            context.stroke(drop, with: .color(.black.opacity(0.45)), lineWidth: max(0.5, rect.width * 0.05))
        }
    }
}

enum BeltArt {
    /// Largura da esteira, como fração da casa.
    static let width: CGFloat = 0.74

    /// Por onde uma esteira recebe, relativo à frente. Sem ninguém atrás, só o que chega pelos lados conta.
    static func sources(_ cell: Int, _ layout: Layout) -> [Int] {
        let facing = Int(layout.facings[cell])
        let found = [2, 1, 3].filter { relative in
            let side = (facing + relative) & 3
            guard let other = Plan.neighbor(cell, side) else { return false }
            return layout.machines[other].outlets.contains((side + 2 - Int(layout.facings[other])) & 3)
        }
        return found.isEmpty ? [2] : found
    }

    static func draw(sides: [Int], facing: Int, in rect: CGRect, _ context: GraphicsContext) {
        var context = context
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: .degrees(Double(facing) * 90))
        let half = rect.width / 2, band = rect.width * width
        var line = Path()
        for side in sides {
            switch side {
            case 2:
                line.move(to: CGPoint(x: -half, y: 0))
                line.addLine(to: CGPoint(x: half, y: 0))
            default:
                let y = side == 1 ? half : -half
                line.move(to: CGPoint(x: 0, y: y))
                line.addQuadCurve(to: CGPoint(x: half, y: 0), control: .zero)
            }
        }
        context.stroke(line, with: .color(Palette.beltEdge), style: .init(lineWidth: band, lineCap: .butt))
        context.stroke(line, with: .color(Palette.belt), style: .init(lineWidth: band * 0.86, lineCap: .butt))
        // Uma divisa mostra o sentido.
        let reach = rect.width * 0.13
        var mark = Path()
        for x in rect.width < 20 ? [0] : [-0.02, 0.34] as [CGFloat] {
            if x < 0.1, !sides.contains(2) { continue }
            mark.move(to: CGPoint(x: x * rect.width - reach / 2, y: -reach))
            mark.addLine(to: CGPoint(x: x * rect.width + reach / 2, y: 0))
            mark.addLine(to: CGPoint(x: x * rect.width - reach / 2, y: reach))
        }
        context.stroke(mark, with: .color(Palette.beltMark), style: .init(lineWidth: max(1, rect.width * 0.06), lineCap: .round, lineJoin: .round))
    }
}

/// Máquinas, bocas de túnel e o depósito: o que cobre as peças.
struct MachinesView: View, Equatable {
    let layout: Layout
    let camera: Camera
    /// A peça pedida, no meio do depósito.
    let wanted: Tile

    var body: some View { Canvas { context, size in draw(in: context, size: size) } }

    func draw(in context: GraphicsContext, size: CGSize) {
        let columns = camera.columns(size)
        for row in camera.rows(size) {
            for column in columns {
                let cell = row * Plan.width + column, machine = layout.machines[cell]
                guard machine != .empty, machine != .belt, machine != .depot else { continue }
                MachineArt.draw(machine, facing: Int(layout.facings[cell]), deposit: Deposit(code: layout.ground[cell]), in: camera.rect(cell), context)
            }
        }
        let first = camera.rect(Plan.cell(Plan.depotX.lowerBound, Plan.depotY.lowerBound)!), side = camera.cell * CGFloat(Plan.depotX.count)
        let depot = CGRect(origin: first.origin, size: CGSize(width: side, height: side))
        guard depot.intersects(CGRect(origin: .zero, size: size)) else { return }
        let box = Path(roundedRect: depot.insetBy(dx: camera.cell * 0.04, dy: camera.cell * 0.04), cornerRadius: camera.cell * 0.35)
        context.fill(box, with: .color(Palette.depot))
        context.stroke(box, with: .color(Palette.depotEdge), lineWidth: max(1, camera.cell * 0.12))
        TileArt.draw(wanted, in: depot.insetBy(dx: side * 0.24, dy: side * 0.24), context)
    }
}

enum MachineArt {
    private static func symbol(_ machine: Machine) -> String? {
        switch machine {
        case .pottery: "hammer.fill"
        case .saw: "scissors"
        case .lathe: "arrow.clockwise"
        case .press: "square.stack.3d.down.right.fill"
        case .glazer: "paintbrush.fill"
        case .mixer: "drop.halffull"
        case .splitter: "arrow.triangle.branch"
        case .rubble: "trash.fill"
        case .tunnelIn, .tunnelOut: "arrow.down.right"
        default: nil
        }
    }

    /// O símbolo da barra de ferramentas.
    static func icon(_ machine: Machine) -> String { machine == .belt ? "arrow.right" : machine == .tunnelIn ? "arrow.down.right.and.arrow.up.left" : symbol(machine) ?? "square" }

    static func tint(_ machine: Machine) -> Color {
        switch machine {
        case .pottery: Palette.hex(0xC07A4C)
        case .saw: Palette.hex(0x5C8FB5)
        case .lathe: Palette.hex(0x5E9E8C)
        case .press: Palette.hex(0x8C72B0)
        case .glazer: Palette.hex(0xC9577A)
        case .mixer: Palette.hex(0xC99A2E)
        case .splitter: Palette.hex(0x7D8A4E)
        default: Palette.hex(0x7F858C)
        }
    }

    static func draw(_ machine: Machine, facing: Int, deposit: Deposit?, in rect: CGRect, _ context: GraphicsContext) {
        let side = rect.width
        var turned = context
        turned.translateBy(x: rect.midX, y: rect.midY)
        turned.rotate(by: .degrees(Double(facing) * 90))
        if machine == .tunnelIn || machine == .tunnelOut { return drawTunnel(isEntrance: machine == .tunnelIn, side: side, turned) }

        let body = Path(roundedRect: rect.insetBy(dx: side * 0.07, dy: side * 0.07), cornerRadius: side * 0.2)
        context.fill(body, with: .color(Palette.body))
        context.fill(body, with: .color(tint(machine).opacity(0.38)))
        context.stroke(body, with: .color(tint(machine)), lineWidth: max(1, side * 0.07))
        // Setas cheias saem; encaixes redondos recebem.
        if side >= 14 {
            if machine != .rubble {
                for inlet in machine.inlets {
                    var edge = turned
                    edge.rotate(by: .degrees(Double(inlet) * 90))
                    // O pigmento entra por um encaixe em gota, menor que o da peça.
                    let radius = side * (machine == .glazer && inlet != 2 || machine == .mixer ? 0.07 : 0.1)
                    edge.fill(Path(ellipseIn: CGRect(x: side * 0.4 - radius, y: -radius, width: radius * 2, height: radius * 2)), with: .color(Palette.bodyInk))
                }
            }
            for outlet in machine.outlets {
                var edge = turned
                edge.rotate(by: .degrees(Double(outlet) * 90))
                var arrow = Path()
                arrow.addLines([CGPoint(x: side * 0.33, y: -side * 0.17), CGPoint(x: side * 0.5, y: 0), CGPoint(x: side * 0.33, y: side * 0.17)])
                arrow.closeSubpath()
                edge.stroke(arrow, with: .color(Palette.body), style: .init(lineWidth: max(1, side * 0.09), lineJoin: .round))
                edge.fill(arrow, with: .color(Palette.bodyInk))
            }
        }
        guard side >= 12, let name = symbol(machine) else { return }
        var icon = context.resolve(Image(systemName: name))
        icon.shading = .color(Palette.bodyInk)
        // Na olaria aparece o que ela tira do chão.
        let room = machine == .pottery ? rect.insetBy(dx: side * 0.3, dy: side * 0.3) : rect.insetBy(dx: side * 0.28, dy: side * 0.28)
        if machine == .pottery, let deposit {
            switch deposit {
            case .clay(let motif): MotifArt.draw(motif, in: room, color: Palette.bodyInk, context)
            case .pigment(let glaze): MotifArt.drops(glaze, in: rect.insetBy(dx: side * 0.24, dy: side * 0.24), context)
            }
            return
        }
        let natural = icon.size, fit = min(room.width / natural.width, room.height / natural.height)
        let shown = CGSize(width: natural.width * fit, height: natural.height * fit)
        context.draw(icon, in: CGRect(x: rect.midX - shown.width / 2, y: rect.midY - shown.height / 2, width: shown.width, height: shown.height))
    }

    /// Um telhado sobre a metade em que a esteira some.
    private static func drawTunnel(isEntrance: Bool, side: CGFloat, _ context: GraphicsContext) {
        let x = isEntrance ? 0 : -side * 0.46
        let roof = Path(roundedRect: CGRect(x: x, y: -side * 0.46, width: side * 0.46, height: side * 0.92), cornerRadius: side * 0.1)
        context.fill(roof, with: .color(Palette.body))
        context.fill(roof, with: .color(tint(.tunnelIn).opacity(0.5)))
        context.stroke(roof, with: .color(tint(.tunnelIn)), lineWidth: max(1, side * 0.06))
        // A boca escura e a seta para dentro ou para fora.
        let mouth = CGRect(x: isEntrance ? 0 : -side * 0.07, y: -side * 0.32, width: side * 0.07, height: side * 0.64)
        context.fill(Path(mouth), with: .color(.black.opacity(0.7)))
        var arrow = Path()
        let tip = x + side * 0.33
        arrow.addLines([CGPoint(x: tip - side * 0.14, y: -side * 0.14), CGPoint(x: tip, y: 0), CGPoint(x: tip - side * 0.14, y: side * 0.14)])
        context.stroke(arrow, with: .color(Palette.bodyInk), style: .init(lineWidth: max(1, side * 0.07), lineCap: .round, lineJoin: .round))
    }
}
