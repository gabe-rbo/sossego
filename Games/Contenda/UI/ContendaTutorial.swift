import ContendaRules
import SuiteUI
import SwiftUI

extension ContendaModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Cumpra o seu objetivo",
                "Todos disputam o mesmo mapa, mas cada um tem um objetivo secreto. O seu fica embaixo do mapa, com quanto falta. Quem cumprir o seu primeiro vence.") { GoalScene() },
            TutorialPage(
                "Cada vez tem três partes",
                "Primeiro ponha tropas novas, depois ataque quantas vezes quiser e, no fim, desloque tropas entre terras suas. Então passe a vez.") { PartsScene() },
            TutorialPage(
                "Ponha tropas",
                "Você ganha uma tropa a cada duas terras suas, e nunca menos de três. Clique em uma terra sua para pôr. As divisas com os outros são bons lugares.") { ReinforceScene() },
            TutorialPage(
                "Ataque um vizinho",
                "Clique em uma terra sua e depois na vizinha que quer tomar. Você precisa de duas tropas ou mais, porque uma sempre fica. A placa mostra a sua chance.") { AttackScene() },
            TutorialPage(
                "Os dados decidem",
                "Cada lado lança até três dados. O maior enfrenta o maior, o segundo enfrenta o segundo. Quem tira menos perde uma tropa, e o empate é de quem defende.") { BattleScene() },
            TutorialPage(
                "Conquistou? Ocupe!",
                "Quando a última tropa de lá cai, a terra é sua. Escolha quantas tropas levar. Se quiser continuar o ataque dali, leve mais de uma.") { OccupyScene() },
            TutorialPage(
                "Feche uma região",
                "Quem tem todas as terras de uma região ganha tropas a mais em toda vez. As menores são mais fáceis de fechar e de defender.") { RegionScene() },
            TutorialPage(
                "Junte cartas",
                "Conquistou alguma terra na sua vez? Você ganha uma carta. Três figuras iguais, ou três diferentes, viram tropas, e cada troca da mesa vale mais que a anterior.") { CardsScene() },
            TutorialPage(
                "Um bom começo",
                "Junte as tropas em um lugar só em vez de espalhar, e ataque com folga. Uma conquista por vez já garante a carta. Boa sorte!") { StartScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Um país inventado de cinco terras, em um quadro de 200 por 160: `owners` e `troops` seguem a ordem dos pontos.
private struct Country: View {
    let owners: [Int8]
    let troops: [Int]
    var marked: Int?
    var hidesTroops = false

    static let spots = [CGPoint(x: 46, y: 46), CGPoint(x: 128, y: 36), CGPoint(x: 38, y: 116), CGPoint(x: 104, y: 98), CGPoint(x: 164, y: 112)]
    private static let shapes: [[(CGFloat, CGFloat)]] = [
        [(12, 30), (40, 8), (84, 12), (90, 48), (72, 72), (14, 78)],
        [(84, 12), (132, 4), (180, 22), (186, 66), (132, 70), (90, 48)],
        [(14, 78), (72, 72), (66, 112), (74, 146), (30, 152), (6, 120)],
        [(72, 72), (90, 48), (132, 70), (138, 142), (74, 146), (66, 112)],
        [(132, 70), (186, 66), (196, 118), (172, 150), (138, 142)],
    ]

    private static func path(_ index: Int) -> Path {
        var path = Path()
        path.addLines(shapes[index].map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    var body: some View {
        Canvas { [owners, troops, marked, hidesTroops] context, _ in
            for index in owners.indices { context.stroke(Self.path(index), with: .color(ContendaStyle.shore), style: StrokeStyle(lineWidth: 12, lineJoin: .round)) }
            for index in owners.indices {
                context.fill(Self.path(index), with: .color(ContendaStyle.land(owners[index])))
                context.stroke(Self.path(index), with: .color(ContendaStyle.border.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
            if let marked { context.stroke(Self.path(marked), with: .color(Theme.selection), style: StrokeStyle(lineWidth: 4, lineJoin: .round)) }
            guard !hidesTroops else { return }
            for index in owners.indices { ContendaStyle.drawToken(context, owner: Int(owners[index]), troops: troops[index], center: Self.spots[index], radius: 15) }
        }
        .frame(width: 200, height: 160)
    }
}

private struct Token: View {
    let owner: Int
    let troops: Int
    var radius: CGFloat = 18

    var body: some View {
        Canvas { [owner, troops, radius] context, size in
            ContendaStyle.drawToken(context, owner: owner, troops: troops, center: CGPoint(x: size.width / 2, y: size.height / 2), radius: radius)
        }
        .frame(width: radius * 2.8, height: radius * 2.8)
    }
}

/// Quem joga: a carinha sob um chapéu da cor das tropas.
private struct Captain: View {
    let owner: Int
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            Circle().fill(Color(light: 0xE8B78A, dark: 0xE8B78A)).frame(width: 50, height: 50)
            Face(mood, size: 34).offset(y: 6)
            RoundedTop(22).fill(ContendaStyle.piece(owner)).frame(width: 52, height: 22).offset(y: -18)
            Capsule().fill(ContendaStyle.piece(owner)).overlay { Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 1.2) }.frame(width: 62, height: 10).offset(y: -8)
            Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.white).offset(y: -20)
        }
        .frame(width: 66, height: 66)
    }
}

private struct FigureCard: View {
    let figure: Figure

    var body: some View {
        Image(systemName: figure.symbol).font(.system(size: 21, weight: .semibold)).foregroundStyle(ContendaStyle.ink)
            .frame(width: 42, height: 56).background(ContendaStyle.panel, in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(ContendaStyle.ink.opacity(0.5), lineWidth: 1.2) }
    }
}

// MARK: Páginas

private struct GoalScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.sea) {
            Country(owners: [0, 1, 0, 2, 1], troops: [3, 2, 1, 4, 2]).at(118, 112)
            Captain(owner: 0).at(290, 62)
            Captain(owner: 1, mood: .angry).at(362, 62)
            Captain(owner: 2, mood: .surprised).at(434, 62)
            HStack(spacing: 8) {
                Image(systemName: "scope").font(.system(size: 18, weight: .semibold)).foregroundStyle(ContendaStyle.ink)
                Text("Ter 23 terras").font(.system(size: 14, weight: .semibold)).foregroundStyle(ContendaStyle.ink).fixedSize()
            }
            .padding(.horizontal, 12).frame(height: 36).background(ContendaStyle.panel, in: .rect(cornerRadius: 9)).at(362, 144)
            SceneLabel("só você vê o seu").at(362, 184)
        }
    }
}

private struct PartsScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.backdrop) {
            ForEach(0..<3, id: \.self) { index in
                ScenePanel(136, 170, color: ContendaStyle.panel).at(82 + CGFloat(index) * 158, 120)
                SceneStep(index + 1).at(82 + CGFloat(index) * 158, 34)
            }
            Token(owner: 0, troops: 3, radius: 24).at(82, 118)
            SceneBadge("plus", color: Theme.done, size: 22).at(114, 86)
            SceneDie(6, size: 38, color: ContendaStyle.piece(0), pips: .white).at(218, 98)
            SceneDie(2, size: 38, color: ContendaStyle.piece(1), pips: .white).at(262, 124)
            Token(owner: 0, troops: 5).at(362, 112)
            SceneArrow(384, 112, to: 412, 112)
            Token(owner: 0, troops: 1).at(434, 112)
            SceneLabel("pôr tropas").at(82, 180)
            SceneLabel("atacar").at(240, 180)
            SceneLabel("deslocar").at(398, 180)
        }
    }
}

private struct ReinforceScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.sea) {
            Country(owners: [0, 0, 0, 0, 1], troops: [1, 5, 1, 1, 3], marked: 1).at(124, 114)
            ScenePointer().at(170, 76)
            ForEach(0..<6, id: \.self) { index in
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ContendaStyle.land(0)).overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(ContendaStyle.border.opacity(0.6), lineWidth: 1.2) }
                    .frame(width: 30, height: 24).at(292 + CGFloat(index) * 32, 62)
            }
            SceneLabel("6 terras").at(372, 94)
            SceneArrow(372, 108, to: 372, 132)
            ForEach(0..<3, id: \.self) { index in Token(owner: 0, troops: 1, radius: 16).at(332 + CGFloat(index) * 40, 156) }
            SceneLabel("3 tropas").at(372, 192)
        }
    }
}

private struct AttackScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.sea) {
            Country(owners: [0, 1, 0, 0, 1], troops: [1, 2, 1, 6, 1], marked: 3).at(150, 114)
            SceneArrow(162, 114, to: 173, 88, color: Theme.selection)
            ScenePointer().at(188, 78)
            Text("chance: 89%").font(.system(size: 13, weight: .bold)).foregroundStyle(ContendaStyle.ink).fixedSize()
                .padding(.horizontal, 9).frame(height: 26).background(ContendaStyle.panel, in: .rect(cornerRadius: 7)).at(300, 48)
            Captain(owner: 0, mood: .angry).at(330, 128)
            Captain(owner: 1, mood: .surprised).at(420, 128)
            SceneLabel("você").at(330, 180)
            SceneLabel("a defesa").at(420, 180)
        }
    }
}

private struct BattleScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.backdrop) {
            Captain(owner: 0).at(52, 66)
            Captain(owner: 1, mood: .sad).at(52, 168)
            ForEach(0..<3, id: \.self) { index in
                let x = 142 + CGFloat(index) * 74
                SceneDie([6, 4, 3][index], size: 46, color: ContendaStyle.piece(0), pips: .white).at(x, 66)
                SceneDie([5, 4, 1][index], size: 46, color: ContendaStyle.piece(1), pips: .white).at(x, 168)
                SceneArrow(x, index == 1 ? 138 : 96, to: x, index == 1 ? 96 : 138, color: ContendaStyle.piece(index == 1 ? 1 : 0))
            }
            SceneLabel("6 vence 5").at(404, 66)
            SceneLabel("empate: da defesa").at(404, 117)
            SceneLabel("3 vence 1").at(404, 168)
        }
    }
}

private struct OccupyScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.sea) {
            Country(owners: [0, 1, 0, 0, 1], troops: [1, 1, 1, 5, 1]).at(112, 114)
            SceneArrow(222, 112, to: 258, 112)
            Country(owners: [0, 0, 0, 0, 1], troops: [1, 3, 1, 2, 1], marked: 1).at(368, 114)
            SceneLabel("leve até três", color: Theme.done).at(392, 24)
        }
    }
}

private struct RegionScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.sea) {
            Country(owners: [0, 0, 0, 0, 0], troops: [1, 3, 1, 1, 2]).at(130, 114)
            Image(systemName: "checkmark.seal.fill").font(.system(size: 30)).foregroundStyle(Theme.done).at(226, 42)
            Captain(owner: 0).at(370, 58)
            SceneLabel("região inteira", isStrong: true).at(370, 112)
            ForEach(0..<2, id: \.self) { index in Token(owner: 0, troops: 1, radius: 16).at(350 + CGFloat(index) * 40, 148) }
            SceneLabel("+2 tropas em toda vez", color: Theme.done).at(370, 188)
        }
    }
}

private struct CardsScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.backdrop) {
            ScenePanel(212, 100, color: Theme.cell).at(122, 62)
            ScenePanel(212, 100, color: Theme.cell).at(122, 170)
            ForEach(0..<3, id: \.self) { index in FigureCard(figure: .sun).at(70 + CGFloat(index) * 52, 50) }
            ForEach(Array([Figure.sun, .moon, .star].enumerated()), id: \.offset) { index, figure in FigureCard(figure: figure).at(70 + CGFloat(index) * 52, 158) }
            Text("três iguais").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(122, 96)
            Text("três diferentes").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(122, 204)
            SceneArrow(236, 62, to: 280, 96, bend: 6)
            SceneArrow(236, 170, to: 280, 134, bend: -6)
            ForEach(Array([4, 6, 8, 10].enumerated()), id: \.offset) { index, value in Token(owner: 0, troops: value, radius: 15 + CGFloat(index) * 2).at(302 + CGFloat(index) * 46, 114) }
            SceneLabel("cada troca vale mais").at(372, 164)
        }
    }
}

private struct StartScene: View {
    var body: some View {
        TutorialScene(ContendaStyle.sea) {
            Country(owners: [0, 1, 0, 0, 1], troops: [1, 2, 1, 8, 1], marked: 3).at(126, 114)
            SceneArrow(138, 114, to: 149, 88)
            Captain(owner: 0).at(360, 84)
            SceneLabel("Todas juntas aqui!").at(360, 36)
            FigureCard(figure: .star).at(332, 162)
            SceneLabel("+1 carta").at(404, 162)
        }
    }
}
