import CardCore
import CardUI
import SuiteUI
import SwiftUI

extension BuracoModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Junte cartas em jogos",
                "Baixe na mesa grupos de três ou mais cartas. Quanto maior o jogo, mais ele vale. Ganha quem chegar primeiro aos pontos combinados.") { MeldScene() },
            TutorialPage(
                "Compre, baixe, descarte",
                "Toda vez é igual: compre uma carta do monte, baixe os jogos que quiser e termine jogando uma carta no lixo.") { TurnScene() },
            TutorialPage(
                "Sequência ou trinca",
                "Sequência são cartas seguidas do mesmo naipe. Trinca são cartas do mesmo valor. Algumas variantes não aceitam trincas, ou aceitam só as de ases.") { KindsScene() },
            TutorialPage(
                "O 2 é curinga",
                "Ele entra no lugar da carta que falta, no máximo um por jogo. Na mesa, o contorno roxo mostra quem é o curinga e a etiqueta diz que carta ele substitui.") { WildScene() },
            TutorialPage(
                "Sete cartas são uma canastra",
                "Aumente os seus jogos até chegar a sete. Sem curinga, a canastra é limpa e vale mais. Com curinga, ela é suja.") { CanastraScene() },
            TutorialPage(
                "Leve o lixo",
                "Em vez de comprar, você pode levar o lixo inteiro. No lixo fechado, a carta de cima tem de servir na hora em um jogo seu. Algumas mesas pedem outra carta da sua mão junto com ela.") { PileScene() },
            TutorialPage(
                "Pegue o morto",
                "Acabaram as cartas da sua mão? Você ganha outra mão inteira, o morto, e continua jogando. Pegue logo: quem fica sem ele pode perder pontos.") { MortoScene() },
            TutorialPage(
                "Bata para fechar a rodada",
                "Depois do morto, quem ficar sem cartas de novo bate, mas precisa ter uma canastra na mesa. Quem fica com cartas na mão perde os pontos delas.") { OutScene() },
            TutorialPage(
                "Um bom começo",
                "Prefira sequências e guarde os curingas para completar canastras. O botão Ver jogos mostra a mesa de perto. As regras da sua casa ficam em Novo jogo.") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// Cartas lado a lado, cada uma cobrindo parte da anterior.
private struct Row: View {
    let cards: [Card]
    var width: CGFloat = 46
    var step: CGFloat = 26
    /// O lugar do curinga, com o mesmo contorno roxo da mesa.
    var wild: Int?

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                CardView(card, isFaceUp: true, metrics: CardMetrics(width: width))
                    .overlay { if index == wild { WildRing(radius: CardMetrics(width: width).cornerRadius) } }
                    .offset(x: CGFloat(index) * step)
            }
        }
        .frame(width: width + CGFloat(cards.count - 1) * step, alignment: .leading)
    }
}

private struct Pile: View {
    var width: CGFloat = 54

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                CardView(Card(.ace, .spades), isFaceUp: false, metrics: CardMetrics(width: width)).offset(x: CGFloat(index) * 3, y: CGFloat(index) * -3)
            }
        }
    }
}

private func run(_ suit: Suit, _ ranks: [Rank]) -> [Card] { ranks.map { Card($0, suit) } }

// MARK: Páginas

private struct MeldScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Row(cards: run(.hearts, [.five, .six, .seven]), width: 58, step: 34).at(104, 88)
            Row(cards: run(.spades, [.nine, .ten, .jack, .queen]), width: 58, step: 34).at(330, 88)
            SceneLabel("três cartas: já vale").at(104, 160)
            SceneLabel("quatro: vale mais!", color: Theme.done).at(330, 160)
        }
    }
}

private struct TurnScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Pile().at(70, 92)
            SceneStep(1).at(34, 170)
            SceneLabel("compre").at(84, 170)
            SceneArrow(116, 92, to: 152, 92)
            Row(cards: run(.clubs, [.four, .five, .six]), width: 54, step: 30).at(228, 92)
            SceneStep(2).at(192, 170)
            SceneLabel("baixe").at(238, 170)
            SceneArrow(300, 92, to: 336, 92)
            CardView(Card(.king, .diamonds), isFaceUp: true, metrics: CardMetrics(width: 54)).at(388, 92)
            SceneStep(3).at(344, 170)
            SceneLabel("descarte").at(402, 170)
        }
    }
}

private struct KindsScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Row(cards: run(.diamonds, [.seven, .eight, .nine, .ten]), width: 56, step: 34).at(122, 92)
            SceneLabel("sequência: mesmo naipe").at(122, 164)
            Row(cards: [Card(.ace, .spades), Card(.ace, .hearts), Card(.ace, .clubs)], width: 56, step: 34).at(358, 92)
            SceneLabel("trinca: mesmo valor").at(358, 164)
        }
    }
}

private struct WildScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Row(cards: [Card(.six, .hearts), Card(.seven, .hearts), Card(.two, .spades), Card(.nine, .hearts)], width: 70, step: 54, wild: 2).at(180, 104)
            SceneLabel("faz de conta que é o 8 de copas").at(200, 190)
            SceneLabel("2 = 8♥", isStrong: true).at(388, 74)
            Face(.happy, size: 44, color: Theme.ink).at(388, 122)
        }
    }
}

private struct CanastraScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Row(cards: run(.spades, [.four, .five, .six, .seven, .eight, .nine, .ten]), width: 52, step: 30).at(140, 64)
            Row(cards: [Card(.four, .hearts), Card(.five, .hearts), Card(.two, .clubs), Card(.seven, .hearts), Card(.eight, .hearts), Card(.nine, .hearts), Card(.ten, .hearts)], width: 52, step: 30, wild: 2).at(140, 166)
            SceneLabel("limpa", color: Theme.done, isStrong: true).at(340, 48)
            SceneLabel("vale mais").at(340, 78)
            SceneLabel("suja", isStrong: true).at(340, 150)
            SceneLabel("tem curinga").at(340, 180)
            Face(.happy, size: 40, color: Theme.ink).at(430, 64)
            Face(.sleepy, size: 40, color: Theme.ink).at(430, 166)
        }
    }
}

private struct PileScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            CardView(Card(.four, .clubs), isFaceUp: false, metrics: CardMetrics(width: 64)).rotationEffect(.degrees(-10)).at(84, 98)
            CardView(Card(.king, .clubs), isFaceUp: false, metrics: CardMetrics(width: 64)).rotationEffect(.degrees(8)).at(96, 100)
            CardView(Card(.eight, .diamonds), isFaceUp: true, metrics: CardMetrics(width: 64)).at(90, 98)
            SceneLabel("lixo").at(90, 176)
            SceneArrow(142, 98, to: 194, 98)
            Row(cards: run(.diamonds, [.six, .seven, .eight]), width: 64, step: 40).at(284, 98)
            SceneLabel("o 8 serviu: leve tudo!", color: Theme.done).at(284, 176)
            Face(.happy, size: 44, color: Theme.ink).at(420, 98)
        }
    }
}

private struct MortoScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.ink.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(width: 60, height: 84).at(80, 96)
            SceneLabel("mão vazia").at(80, 170)
            SceneArrow(126, 96, to: 172, 96)
            Pile(width: 60).at(218, 96)
            SceneLabel("o morto").at(220, 170)
            SceneArrow(268, 96, to: 306, 96)
            Row(cards: [Card(.three, .hearts), Card(.two, .diamonds), Card(.jack, .clubs), Card(.nine, .spades)], width: 54, step: 30).at(388, 96)
            SceneLabel("uma mão nova", color: Theme.done).at(388, 170)
        }
    }
}

private struct OutScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            ForEach(0..<3, id: \.self) { index in
                ScenePanel(270, 52).at(156, 50 + CGFloat(index) * 64)
                Text(["pegou o morto", "tem uma canastra", "ficou sem cartas"][index]).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize().frame(width: 190, alignment: .leading).at(174, 50 + CGFloat(index) * 64)
                SceneBadge("checkmark", color: Theme.done, size: 28).at(50, 50 + CGFloat(index) * 64)
            }
            SceneArrow(304, 114, to: 344, 114)
            Face(.happy, size: 70, color: Theme.ink).at(404, 104)
            SceneLabel("Bati!", color: Theme.done, isStrong: true).at(404, 164)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Row(cards: run(.hearts, [.five, .six, .seven, .eight, .nine, .ten]), width: 54, step: 32).at(136, 96)
            SceneLabel("falta uma para a canastra").at(136, 166)
            Text("+").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink).at(270, 96)
            Row(cards: [Card(.two, .spades)], width: 54, wild: 0).at(320, 96)
            SceneLabel("guarde para a hora certa").at(364, 166)
            Face(.happy, size: 44, color: Theme.ink).at(420, 96)
        }
    }
}
