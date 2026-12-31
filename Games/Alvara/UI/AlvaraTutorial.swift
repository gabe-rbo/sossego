import AlvaraRules
import SuiteUI
import SwiftUI

extension AlvaraModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Você é a prefeitura",
                "Faça de um povoado uma metrópole. Você traça as ruas, marca os lotes e paga os serviços. Quem constrói as casas são os moradores.") { CityScene() },
            TutorialPage(
                "Comece por uma rua",
                "Escolha Rua na barra, aperte e arraste no terreno. O preço aparece antes de soltar. Os lotes precisam ficar a até duas casas de uma rua.") { StreetScene() },
            TutorialPage(
                "Marque três tipos de lote",
                "Moradia traz gente. Comércio e Oficinas dão trabalho a ela. Um puxa o outro: as setas na barra de cima dizem qual está faltando.") { ZonesScene() },
            TutorialPage(
                "Luz e água andam pela rua",
                "Ponha uma usina e uma caixa-d'água encostadas na rua. Daí em diante, luz e água chegam sozinhas a todos os lotes ligados a ela.") { SupplyScene() },
            TutorialPage(
                "Deixe a fumaça longe",
                "Usina e oficinas sujam o ar, e ninguém quer morar ali. Separe as casas delas. Praças, árvores e água em volta valorizam o terreno.") { SmokeScene() },
            TutorialPage(
                "As casas crescem",
                "Com escola por perto, a casa vira sobrado. Com posto de saúde, vira prédio. Terreno valorizado também conta, e prédio paga mais imposto.") { GrowScene() },
            TutorialPage(
                "Cuide do dinheiro",
                "O imposto entra todo mês e a manutenção sai. Não gaste tudo de uma vez: três meses seguidos no vermelho trazem uma intervenção do Estado.") { MoneyScene() },
            TutorialPage(
                "Por que ele não cresce?",
                "Com a mão, pare o ponteiro sobre um lote e a barra diz o que falta. A tecla M mostra os mapas de luz, água, valor, fumaça e trânsito.") { AskScene() },
            TutorialPage(
                "Um bom começo",
                "Uma rua, moradia de um lado, oficinas lá no fim, a usina junto delas e a caixa-d'água no meio. Depois espere os moradores. Dá para construir com o jogo pausado.") { StartScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um pedaço da cidade em quadrados: cada casa é uma obra com o seu nível.
private struct Street: View {
    struct Lot {
        let column: Int, row: Int
        let block: Block
        var level = 0
    }

    /// Onde fica o canto da casa 0, 0, e o lado de cada casa.
    var origin = CGPoint.zero
    var cell: CGFloat = 44
    /// As linhas em que passa uma rua, e as colunas de onde até onde.
    var roads: [(row: Int, from: Int, to: Int)] = []
    var lots: [Lot] = []

    var body: some View {
        Canvas { [origin, cell, roads, lots] context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.grass))
            var grid = Path()
            var x = origin.x.truncatingRemainder(dividingBy: cell)
            while x < size.width { grid.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)); x += cell }
            var y = origin.y.truncatingRemainder(dividingBy: cell)
            while y < size.height { grid.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)); y += cell }
            context.fill(grid, with: .color(Palette.grid))
            for road in roads {
                let bed = CGRect(x: origin.x + CGFloat(road.from) * cell, y: origin.y + CGFloat(road.row) * cell, width: CGFloat(road.to - road.from) * cell, height: cell)
                context.fill(Path(bed.insetBy(dx: 0, dy: cell * 0.12)), with: .color(Palette.sidewalk))
                context.fill(Path(bed.insetBy(dx: 0, dy: cell * 0.19)), with: .color(Palette.road))
                var dashes = Path()
                for step in 0..<((road.to - road.from) * 2) {
                    let start = bed.minX + (CGFloat(step) + 0.3) * cell / 2
                    dashes.move(to: CGPoint(x: start, y: bed.midY))
                    dashes.addLine(to: CGPoint(x: start + cell * 0.2, y: bed.midY))
                }
                context.stroke(dashes, with: .color(Palette.roadMark), lineWidth: 2)
            }
            for lot in lots {
                BuildingArt.draw(lot.block, level: lot.level, variant: lot.column + lot.row,
                                 in: CGRect(x: origin.x + CGFloat(lot.column) * cell, y: origin.y + CGFloat(lot.row) * cell, width: cell, height: cell), context)
            }
        }
    }
}

/// Uma obra sozinha.
private struct Work: View {
    let block: Block
    var level = 0
    var size: CGFloat = 56

    var body: some View {
        Canvas { [block, level] context, size in BuildingArt.draw(block, level: level, variant: 0, in: CGRect(origin: .zero, size: size), context) }
            .frame(width: size, height: size)
    }
}

private struct Citizen: View {
    var mood = Face.Mood.happy
    var size: CGFloat = 42
    var tone = 0

    var body: some View {
        ZStack {
            Circle().fill([Color(light: 0xF1C9A5, dark: 0xF1C9A5), Color(light: 0xC78F64, dark: 0xC78F64), Color(light: 0xE2AE82, dark: 0xE2AE82)][tone])
            Face(mood, size: size * 0.7)
        }
        .frame(width: size, height: size)
    }
}

private struct ToolLook: View {
    let block: Block

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: BuildingArt.icon(block)).font(.system(size: 14)).foregroundStyle(Theme.ink)
            Text(Words.short(block)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize()
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(Theme.cell, in: .rect(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.selection, lineWidth: 1.5) }
    }
}

private struct Smoke: View {
    var body: some View {
        Canvas { context, size in
            for (x, y, r) in [(0.3, 0.75, 0.18), (0.5, 0.5, 0.22), (0.68, 0.24, 0.17)] as [(CGFloat, CGFloat, CGFloat)] {
                context.fill(Path(ellipseIn: CGRect(x: (x - r) * size.width, y: (y - r) * size.height, width: 2 * r * size.width, height: 2 * r * size.height)), with: .color(Palette.zincDark.opacity(0.6)))
            }
        }
        .frame(width: 44, height: 44)
    }
}

// MARK: Páginas

private struct CityScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Street(origin: CGPoint(x: 8, y: 5), cell: 44, roads: [(2, 0, 11)], lots: [
                .init(column: 0, row: 1, block: .homes, level: 1), .init(column: 1, row: 1, block: .homes, level: 2), .init(column: 2, row: 1, block: .park),
                .init(column: 3, row: 1, block: .homes, level: 3), .init(column: 4, row: 1, block: .homes, level: 3), .init(column: 5, row: 1, block: .shops, level: 3),
                .init(column: 0, row: 3, block: .homes, level: 1), .init(column: 1, row: 3, block: .homes, level: 1), .init(column: 2, row: 3, block: .school),
                .init(column: 3, row: 3, block: .homes, level: 2), .init(column: 4, row: 3, block: .shops, level: 2), .init(column: 5, row: 3, block: .homes, level: 3),
            ])
            Citizen(size: 50, tone: 2).at(400, 64)
            SceneLabel("Prefeito, cadê a rua?").at(388, 22)
            Citizen(tone: 0).at(346, 176)
            Citizen(tone: 1).at(396, 182)
            Citizen(tone: 2).at(444, 176)
        }
    }
}

private struct StreetScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Street(origin: CGPoint(x: 20, y: 5), cell: 44, roads: [(2, 1, 8)])
            ToolLook(block: .street).at(70, 30)
            SceneArrow(84, 82, to: 362, 82, isDashed: true)
            ScenePointer().at(376, 118)
            SceneLabel("arraste").at(220, 58)
            SceneLabel("R$ 140").at(424, 94)
            SceneLabel("lotes cabem aqui, dos dois lados").at(218, 162)
        }
    }
}

private struct ZonesScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            ForEach(0..<3, id: \.self) { index in
                let block = [Block.homes, .shops, .works][index], x = 82 + CGFloat(index) * 158
                ScenePanel(142, 166).at(x, 94)
                Work(block: block, size: 48).at(x - 32, 56)
                SceneArrow(x - 6, 56, to: x + 8, 56)
                Work(block: block, level: 1, size: 48).at(x + 34, 56)
                ToolLook(block: block).at(x, 108)
                Text(["mora gente", "vende e emprega", "muito emprego"][index]).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).fixedSize().at(x, 146)
            }
            SceneArrow(190, 200, to: 290, 200)
            SceneArrow(290, 212, to: 190, 212)
            SceneLabel("gente").at(152, 206)
            SceneLabel("trabalho").at(334, 206)
        }
    }
}

private struct SupplyScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Street(origin: CGPoint(x: 20, y: 5), cell: 44, roads: [(2, 0, 10)], lots: [
                .init(column: 0, row: 3, block: .coal), .init(column: 2, row: 1, block: .tower),
                .init(column: 5, row: 1, block: .homes, level: 1), .init(column: 6, row: 1, block: .homes, level: 1), .init(column: 7, row: 1, block: .homes, level: 2),
                .init(column: 5, row: 3, block: .homes, level: 1), .init(column: 6, row: 3, block: .homes, level: 2), .init(column: 7, row: 3, block: .shops, level: 1),
            ])
            SceneArrow(66, 108, to: 420, 108, color: Palette.ochre, isDashed: true)
            SceneArrow(134, 122, to: 420, 122, color: Theme.selection, isDashed: true)
            SceneLabel("usina: luz").at(56, 206)
            SceneLabel("caixa-d'água").at(130, 30)
            Citizen(tone: 1).at(420, 62)
        }
    }
}

private struct SmokeScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Street(origin: CGPoint(x: 20, y: 16), cell: 44, roads: [(2, 0, 10)], lots: [
                .init(column: 0, row: 1, block: .homes, level: 2), .init(column: 1, row: 1, block: .park), .init(column: 2, row: 1, block: .homes, level: 2),
                .init(column: 0, row: 3, block: .homes, level: 1), .init(column: 1, row: 3, block: .homes, level: 2),
                .init(column: 7, row: 1, block: .works, level: 2), .init(column: 8, row: 1, block: .works, level: 1), .init(column: 8, row: 3, block: .coal),
            ])
            Smoke().at(362, 38)
            Smoke().at(408, 38)
            Smoke().at(424, 140)
            Citizen(tone: 0).at(172, 180)
            Citizen(mood: .sad, tone: 1).at(334, 180)
            SceneArrow(160, 82, to: 314, 82, color: Theme.quietInk, isDashed: true)
            SceneArrow(314, 82, to: 160, 82, color: Theme.quietInk, isDashed: true)
            SceneLabel("bem longe").at(236, 60)
        }
    }
}

private struct GrowScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Work(block: .homes, level: 1, size: 78).at(72, 84)
            Work(block: .homes, level: 2, size: 78).at(240, 84)
            Work(block: .homes, level: 3, size: 78).at(408, 84)
            SceneArrow(118, 84, to: 192, 84)
            SceneArrow(286, 84, to: 360, 84)
            Work(block: .school, size: 44).at(156, 48)
            Work(block: .clinic, size: 44).at(324, 48)
            SceneLabel("casa").at(72, 142)
            SceneLabel("sobrado").at(240, 142)
            SceneLabel("prédio").at(408, 142)
            SceneLabel("escola").at(156, 112)
            SceneLabel("posto").at(324, 112)
            Citizen(size: 34, tone: 0).at(72, 186)
            ForEach(0..<2, id: \.self) { index in Citizen(size: 34, tone: index).at(222 + CGFloat(index) * 36, 186) }
            ForEach(0..<4, id: \.self) { index in Citizen(size: 30, tone: index % 3).at(361 + CGFloat(index) * 31.5, 186) }
        }
    }
}

private struct MoneyScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            ScenePanel(190, 92).at(120, 62)
            ScenePanel(190, 92).at(120, 168)
            ForEach(0..<2, id: \.self) { index in Work(block: .homes, level: index + 1, size: 42).at(54 + CGFloat(index) * 46, 48) }
            SceneArrow(130, 48, to: 194, 48, color: Theme.done)
            Text("imposto entra").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(120, 90)
            Work(block: .school, size: 42).at(54, 154)
            Work(block: .coal, size: 42).at(100, 154)
            SceneArrow(194, 154, to: 130, 154, color: Palette.warning)
            Text("manutenção sai").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(120, 196)
            Canvas { context, _ in
                for index in 0..<4 {
                    let coin = CGRect(x: 262, y: 108 - CGFloat(index) * 13, width: 64, height: 24)
                    context.fill(Path(ellipseIn: coin.offsetBy(dx: 0, dy: 6)), with: .color(Palette.clayDark))
                    context.fill(Path(ellipseIn: coin), with: .color(Palette.ochre))
                    context.stroke(Path(ellipseIn: coin), with: .color(Palette.clayDark), lineWidth: 1.5)
                }
            }
            SceneLabel("guarde uma folga", color: Theme.done).at(294, 164)
            Citizen(size: 60, tone: 2).at(406, 96)
            SceneLabel("Tudo em dia!").at(406, 42)
        }
    }
}

private struct AskScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Street(origin: CGPoint(x: 20, y: 5), cell: 44, roads: [(2, 0, 5)], lots: [
                .init(column: 1, row: 1, block: .homes, level: 1), .init(column: 2, row: 1, block: .homes), .init(column: 3, row: 1, block: .homes, level: 1),
            ])
            ScenePointer().at(132, 74)
            HStack(spacing: 6) {
                Image(systemName: "drop.fill").font(.system(size: 13)).foregroundStyle(Theme.selection)
                Text("Falta água").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize()
            }
            .padding(.horizontal, 11).frame(height: 30).background(Theme.cell, in: .rect(cornerRadius: 9)).at(130, 24)
            ForEach(0..<5, id: \.self) { index in
                let y = 38 + CGFloat(index) * 39
                Image(systemName: ["bolt.fill", "drop.fill", "star.fill", "smoke.fill", "car.fill"][index]).font(.system(size: 16)).foregroundStyle(Theme.ink)
                    .frame(width: 34, height: 32).background(Theme.cell, in: .rect(cornerRadius: 8)).at(330, y)
                Text(["luz", "água", "valor", "fumaça", "trânsito"][index]).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize()
                    .frame(width: 80, alignment: .leading).at(396, y)
            }
            SceneLabel("tecla M: os mapas").at(130, 190)
        }
    }
}

private struct StartScene: View {
    var body: some View {
        TutorialScene(Palette.grass) {
            Street(origin: CGPoint(x: 20, y: 5), cell: 44, roads: [(2, 0, 10)], lots: [
                .init(column: 0, row: 1, block: .homes, level: 1), .init(column: 1, row: 1, block: .homes, level: 1), .init(column: 2, row: 1, block: .homes),
                .init(column: 0, row: 3, block: .homes, level: 1), .init(column: 1, row: 3, block: .homes), .init(column: 2, row: 3, block: .homes),
                .init(column: 4, row: 1, block: .tower), .init(column: 4, row: 3, block: .shops, level: 1),
                .init(column: 8, row: 1, block: .works, level: 1), .init(column: 8, row: 3, block: .coal), .init(column: 9, row: 1, block: .works),
            ])
            SceneLabel("casas").at(86, 30)
            SceneLabel("água").at(218, 30)
            SceneLabel("oficinas").at(416, 30)
            SceneLabel("usina").at(394, 200)
            Citizen(tone: 2).at(310, 176)
        }
    }
}
