import AzulejariaRules
import SuiteUI
import SwiftUI

extension AzulejariaModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Uma fábrica que trabalha sozinha",
                "Monte as máquinas uma vez e elas fazem azulejos sem parar. Não há derrota nem pressa: dá para errar, apagar e tentar de novo de graça.") { FactoryScene() },
            TutorialPage(
                "O barro sai da jazida",
                "Escolha a Olaria e clique em uma jazida, a mancha marcada no chão. Ela tira dali um azulejo com o desenho daquela jazida.") { PotteryScene() },
            TutorialPage(
                "Leve tudo ao depósito",
                "Escolha a Esteira e arraste da olaria até o depósito, no meio da planta. A esteira vira junto com a sua mão e se liga sozinha às pontas.") { BeltScene() },
            TutorialPage(
                "Entregue a encomenda",
                "No alto da tela está a peça pedida e quantas faltam. Cada encomenda entregue libera uma máquina nova ou traz uma peça mais difícil.") { OrderScene() },
            TutorialPage(
                "Corte com a serra",
                "A peça entra por trás e sai em duas metades, uma de cada lado. Leve a metade que ninguém pediu ao depósito também: ele paga por tudo.") { SawScene() },
            TutorialPage(
                "Gire e junte",
                "O torno gira a peça um quarto de volta. A prensa junta duas metades em uma peça inteira. Se não couberem lado a lado, uma vai por cima.") { JoinScene() },
            TutorialPage(
                "Dê cor à peça",
                "No esmalte, a peça entra por trás e o pigmento por um dos lados. No misturador, dois pigmentos viram uma cor nova: azul e amarelo dão verde.") { PaintScene() },
            TutorialPage(
                "Uma máquina parou?",
                "Quase sempre a saída está cheia ou falta uma das peças. A tecla R gira a máquina antes de pôr. O botão direito apaga e Z desfaz.") { StuckScene() },
            TutorialPage(
                "Um bom começo",
                "Pense de trás para a frente: olhe a peça pedida e pergunte qual foi o último passo. E, para ir mais depressa, ponha mais olarias na mesma esteira. Bom trabalho!") { StartScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Uma peça de quatro quartos: nordeste, sudeste, sudoeste e noroeste. Zero é vazio.
private func tile(_ motifs: [Int], glaze: Int = 0) -> Tile {
    Tile(layers: [motifs.map { $0 == 0 ? nil : Tile.Quarter(motif: $0, glaze: glaze) }])
}

/// Uma linha de produção: o piso, as esteiras e as máquinas, com as peças em cima.
private struct Line: View {
    enum Part {
        case belt(CGFloat, CGFloat, facing: Int, sides: [Int] = [2])
        case machine(Machine, CGFloat, CGFloat, facing: Int = 0, deposit: Deposit? = nil)
        case tile(Tile, CGFloat, CGFloat)
        case depot(Tile, CGFloat, CGFloat)
        case ground(CGFloat, CGFloat)
    }

    var cell: CGFloat = 48
    let parts: [Part]

    var body: some View {
        Canvas { [cell, parts] context, size in
            var grid = Path()
            var x: CGFloat = 0
            while x < size.width { grid.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)); x += cell }
            var y: CGFloat = 0
            while y < size.height { grid.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)); y += cell }
            context.fill(grid, with: .color(Palette.grid))
            for part in parts { Self.draw(part, cell, context) }
        }
    }

    /// As posições contam em casas, pelo centro.
    private static func draw(_ part: Part, _ cell: CGFloat, _ context: GraphicsContext) {
        func box(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat = 1) -> CGRect { CGRect(x: (x - side / 2) * cell, y: (y - side / 2) * cell, width: side * cell, height: side * cell) }
        switch part {
        case .belt(let x, let y, let facing, let sides): BeltArt.draw(sides: sides, facing: facing, in: box(x, y), context)
        case .machine(let machine, let x, let y, let facing, let deposit): MachineArt.draw(machine, facing: facing, deposit: deposit, in: box(x, y), context)
        case .tile(let tile, let x, let y): TileArt.draw(tile, in: box(x, y, 0.62), context)
        case .depot(let wanted, let x, let y):
            let frame = box(x, y, 2), shape = Path(roundedRect: frame.insetBy(dx: 2, dy: 2), cornerRadius: cell * 0.35)
            context.fill(shape, with: .color(Palette.depot))
            context.stroke(shape, with: .color(Palette.depotEdge), lineWidth: 4)
            TileArt.draw(wanted, in: box(x, y, 1.1), context)
        case .ground(let x, let y):
            context.fill(Path(roundedRect: box(x, y, 1.9), cornerRadius: cell * 0.4), with: .color(Palette.clay))
            for (dx, dy) in [(-0.45, -0.45), (0.45, -0.45), (-0.45, 0.45), (0.45, 0.45)] as [(CGFloat, CGFloat)] {
                MotifArt.draw(1, in: box(x + dx, y + dy, 0.5), color: Palette.clayMark, context)
            }
        }
    }
}

private struct Worker: View {
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            Circle().fill(Color(light: 0xE2AE82, dark: 0xE2AE82)).frame(width: 50, height: 50)
            Face(mood, size: 34).offset(y: 5)
            RoundedTop(22).fill(Palette.depot).frame(width: 48, height: 20).offset(y: -18)
            Capsule().fill(Palette.depotEdge).frame(width: 36, height: 8).offset(x: 14, y: -9)
        }
        .frame(width: 66, height: 60)
    }
}

private let petal = tile([1, 1, 1, 1])
private let east = tile([1, 1, 0, 0]), west = tile([0, 0, 1, 1])

// MARK: Páginas

private struct FactoryScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(parts: [
                .machine(.pottery, 1, 2.4, deposit: .clay(motif: 1)), .belt(2, 2.4, facing: 0), .belt(3, 2.4, facing: 0), .belt(4, 2.4, facing: 0), .belt(5, 2.4, facing: 0), .belt(6, 2.4, facing: 0),
                .tile(petal, 2.1, 2.4), .tile(petal, 3.2, 2.4), .tile(petal, 4.3, 2.4), .tile(petal, 5.4, 2.4), .depot(petal, 7.5, 2.4),
            ])
            Worker().at(196, 42)
            SceneLabel("Pode descansar!").at(296, 40)
            SceneLabel("olaria").at(48, 160)
            SceneLabel("esteira").at(192, 160)
            SceneLabel("depósito").at(360, 184)
        }
    }
}

private struct PotteryScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(cell: 56, parts: [.ground(1.6, 2), .ground(5, 2), .machine(.pottery, 5, 2, deposit: .clay(motif: 1)), .tile(petal, 7.2, 2)])
            SceneArrow(160, 112, to: 214, 112)
            SceneArrow(318, 112, to: 374, 112)
            ScenePointer().at(292, 124)
            SceneLabel("jazida").at(90, 184)
            SceneLabel("olaria em cima").at(280, 184)
            SceneLabel("azulejo cru").at(404, 154)
        }
    }
}

private struct BeltScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(parts: [
                .machine(.pottery, 1, 1.2, deposit: .clay(motif: 1)), .belt(2, 1.2, facing: 0), .belt(3, 1.2, facing: 0), .belt(4, 1.2, facing: 0), .belt(5, 1.2, facing: 1, sides: [1]),
                .belt(5, 2.2, facing: 1), .belt(5, 3.2, facing: 0, sides: [3]), .belt(6, 3.2, facing: 0), .tile(petal, 2.3, 1.2), .tile(petal, 4, 1.2), .depot(petal, 7.5, 3.2),
            ])
            SceneArrow(70, 30, to: 262, 30, isDashed: true)
            SceneArrow(276, 44, to: 276, 140, isDashed: true)
            ScenePointer().at(302, 166)
            SceneLabel("arraste").at(160, 104)
            Worker().at(82, 170)
        }
    }
}

private struct OrderScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            ScenePanel(300, 74, color: Palette.body).at(168, 58)
            TileView(tile: petal).frame(width: 48, height: 48).at(52, 58)
            Text("Piso da padaria").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.bodyInk).fixedSize().frame(width: 200, alignment: .leading).at(192, 42)
            RoundedRectangle(cornerRadius: 4).fill(Theme.line).frame(width: 160, height: 9).at(172, 70)
            RoundedRectangle(cornerRadius: 4).fill(Theme.done).frame(width: 96, height: 9).at(140, 70)
            Text("12 de 20").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Palette.bodyInk).fixedSize().at(286, 70)
            SceneArrow(168, 102, to: 168, 138)
            SceneLabel("entregou? ganha uma máquina").at(168, 214)
            Canvas { context, _ in
                for (index, machine) in [Machine.saw, .lathe, .press, .glazer].enumerated() {
                    MachineArt.draw(machine, facing: 0, deposit: nil, in: CGRect(x: 54 + CGFloat(index) * 60, y: 146, width: 48, height: 48), context)
                }
            }
            Worker(mood: .surprised).at(404, 112)
            SceneLabel("Oba, uma serra!").at(404, 62)
        }
    }
}

private struct SawScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(cell: 52, parts: [
                .belt(1, 2.2, facing: 0), .belt(2, 2.2, facing: 0), .tile(petal, 1.6, 2.2), .machine(.saw, 3, 2.2), .belt(3, 1.2, facing: 0, sides: [1]), .belt(4, 1.2, facing: 0), .belt(5, 1.2, facing: 0),
                .belt(3, 3.2, facing: 0, sides: [3]), .belt(4, 3.2, facing: 0), .belt(5, 3.2, facing: 0), .tile(west, 4.4, 1.2), .tile(east, 4.4, 3.2),
            ])
            SceneLabel("uma metade").at(366, 62)
            SceneLabel("a outra metade").at(372, 166)
            SceneLabel("inteira").at(78, 72)
        }
    }
}

private struct JoinScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(cell: 52, parts: [
                .tile(east, 0.9, 1), .machine(.lathe, 2.2, 1), .tile(tile([0, 1, 1, 0]), 3.5, 1),
                .tile(west, 0.9, 2.7), .tile(east, 0.9, 3.7), .machine(.press, 2.6, 3.2), .tile(petal, 4.3, 3.2),
            ])
            SceneArrow(68, 52, to: 84, 52)
            SceneArrow(144, 52, to: 162, 52)
            SceneArrow(68, 142, to: 104, 154)
            SceneArrow(68, 192, to: 104, 178)
            SceneArrow(166, 166, to: 200, 166)
            SceneLabel("torno: um quarto de volta").at(326, 52)
            SceneLabel("prensa: vira uma só").at(344, 166)
        }
    }
}

private struct PaintScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(cell: 52, parts: [
                .tile(petal, 0.9, 1.7), .machine(.glazer, 2.4, 1.7), .tile(.pot(1), 2.4, 0.6), .tile(tile([1, 1, 1, 1], glaze: 1), 4, 1.7),
                .tile(.pot(1), 6, 0.7), .tile(.pot(2), 6, 2.9), .machine(.mixer, 6, 1.8), .tile(.pot(3), 7.9, 1.8),
            ])
            SceneArrow(66, 89, to: 92, 89)
            SceneArrow(156, 89, to: 184, 89)
            SceneArrow(125, 48, to: 125, 58)
            SceneArrow(312, 54, to: 312, 64)
            SceneArrow(312, 134, to: 312, 124)
            SceneArrow(344, 94, to: 386, 94)
            SceneLabel("esmalte").at(125, 192)
            SceneLabel("misturador").at(312, 192)
            SceneLabel("verde!", color: Theme.done).at(411, 132)
        }
    }
}

private struct StuckScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(parts: [
                .belt(1, 1.4, facing: 0), .belt(2, 1.4, facing: 0), .tile(west, 1.1, 1.4), .tile(west, 1.9, 1.4), .machine(.press, 3, 1.4, facing: 1),
            ])
            Text("?").font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(Palette.warning).at(196, 68)
            SceneLabel("falta a outra metade").at(118, 118)
            Worker(mood: .sad).at(262, 78)
            ForEach(0..<3, id: \.self) { index in
                let y = 52 + CGFloat(index) * 60
                Text(["R", "Z", "P"][index]).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
                    .frame(width: 34, height: 34).background(Theme.cell, in: .rect(cornerRadius: 8)).overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1.5) }.at(352, y)
                Text(["gira", "desfaz", "pausa"][index]).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().frame(width: 80, alignment: .leading).at(422, y)
            }
            Image(systemName: "trash").font(.system(size: 18)).foregroundStyle(Theme.ink).at(56, 180)
            SceneLabel("botão direito: apaga").at(160, 180)
        }
    }
}

private struct StartScene: View {
    var body: some View {
        TutorialScene(Palette.floor) {
            Line(cell: 46, parts: [
                .machine(.pottery, 1, 3.9, facing: 3, deposit: .clay(motif: 1)), .machine(.pottery, 2, 3.9, facing: 3, deposit: .clay(motif: 1)), .machine(.pottery, 3, 3.9, facing: 3, deposit: .clay(motif: 1)),
                .belt(1, 2.9, facing: 0, sides: [1]), .belt(2, 2.9, facing: 0, sides: [2, 1]), .belt(3, 2.9, facing: 0, sides: [2, 1]), .belt(4, 2.9, facing: 0), .belt(5, 2.9, facing: 0), .belt(6, 2.9, facing: 0),
                .tile(petal, 1.6, 2.9), .tile(petal, 2.5, 2.9), .tile(petal, 3.4, 2.9), .tile(petal, 4.3, 2.9), .tile(petal, 5.2, 2.9), .depot(petal, 7.5, 2.9),
            ])
            TileView(tile: tile([1, 1, 2, 2])).frame(width: 46, height: 46).at(60, 46)
            Text("=").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).at(104, 46)
            TileView(tile: tile([0, 0, 2, 2])).frame(width: 46, height: 46).at(148, 46)
            Text("+").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).at(192, 46)
            TileView(tile: tile([1, 1, 0, 0])).frame(width: 46, height: 46).at(236, 46)
            Worker().at(420, 48)
            SceneLabel("três olarias, uma esteira").at(290, 200)
        }
    }
}
