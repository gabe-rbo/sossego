import CardCore
import CardUI
import FairRules
import SuiteUI
import SwiftUI

extension FairModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Uma festa de sete noites",
                "Cada noite tem três rodadas, e cada rodada tem uma meta de pontos. Junte os pontos jogando mãos de pôquer. Passou das sete noites, você venceu.") { NightsScene() },
            TutorialPage(
                "Monte uma mão",
                "Você tem nove cartas. Clique em uma a cinco e aperte Jogar mão. Um par, uma trinca ou uma sequência valem mais do que cartas soltas.") { HandScene() },
            TutorialPage(
                "Pontos vezes multiplicador",
                "O tipo de mão dá pontos e um multiplicador. Cada carta que forma a mão soma o seu valor aos pontos. No fim, um multiplica o outro.") { MathScene() },
            TutorialPage(
                "São três mãos e três descartes",
                "As cartas não ajudam? Escolha as piores e aperte Descartar para comprar outras. Se as três mãos acabarem antes da meta, a festa termina.") { DiscardScene() },
            TutorialPage(
                "Aqui a fila manda",
                "As cartas contam na ordem em que você clica, da esquerda para a direita. Muitos prêmios olham para a primeira, para a última ou para a vizinha.") { QueueScene() },
            TutorialPage(
                "Gaste na barraca",
                "Depois de cada rodada você ganha dinheiro. Na barraca há prendas, que ajudam em toda mão, e receitas, que deixam um tipo de mão mais forte.") { StallScene() },
            TutorialPage(
                "Arrume as prendas",
                "Elas também contam da esquerda para a direita. Deixe as que somam primeiro e as que multiplicam por último: a mesma mão rende muito mais.") { OrderScene() },
            TutorialPage(
                "Toda noite acaba em leilão",
                "A terceira rodada traz uma regra que atrapalha, como contar só as três primeiras cartas. Ela aparece desde o começo da noite: prepare-se antes.") { AuctionScene() },
            TutorialPage(
                "Um bom começo",
                "Escolha um tipo de mão para ser o seu, como o par ou a cor, e compre o que combina com ele. Não gaste tudo cedo demais. Boa festa!") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

/// O varal de bandeirinhas no alto do quadro.
private struct Flags: View {
    var body: some View {
        Canvas { context, size in
            var string = Path()
            string.move(to: CGPoint(x: 0, y: 8))
            string.addQuadCurve(to: CGPoint(x: size.width, y: 8), control: CGPoint(x: size.width / 2, y: 40))
            context.stroke(string, with: .color(Theme.ink.opacity(0.4)), lineWidth: 1)
            let colors = [Theme.error, Theme.glow, Theme.selection, Theme.done]
            for number in 0..<13 {
                let t = (CGFloat(number) + 0.5) / 13, x = size.width * t, y = 8 + 64 * t * (1 - t)
                var flag = Path()
                flag.addLines([CGPoint(x: x - 11, y: y), CGPoint(x: x + 11, y: y), CGPoint(x: x + 11, y: y + 24), CGPoint(x: x, y: y + 16), CGPoint(x: x - 11, y: y + 24)])
                flag.closeSubpath()
                context.fill(flag, with: .color(colors[number % 4]))
            }
        }
        .frame(width: 480, height: 56)
    }
}

private struct Playing: View {
    let rank: Rank
    let suit: Suit
    var width: CGFloat = 52
    init(_ rank: Rank, _ suit: Suit, _ width: CGFloat = 52) { (self.rank, self.suit, self.width) = (rank, suit, width) }

    var body: some View { FairCardView(card: FairCard(Card(rank, suit)), width: width) }
}

/// Quem está na festa, de chapéu de palha.
private struct Reveler: View {
    var mood = Face.Mood.happy

    var body: some View {
        ZStack {
            Circle().fill(Color(light: 0xE8B78A, dark: 0xE8B78A)).frame(width: 52, height: 52)
            Face(mood, size: 36).offset(y: 5)
            Capsule().fill(Color(light: 0xD9A441, dark: 0xD9A441)).frame(width: 74, height: 11).offset(y: -15)
            RoundedTop(12).fill(Color(light: 0xE7BC63, dark: 0xE7BC63)).frame(width: 38, height: 19).offset(y: -28)
            Rectangle().fill(Color(light: 0xB8322F, dark: 0xB8322F)).frame(width: 38, height: 5).offset(y: -22)
        }
        .frame(width: 78, height: 84)
    }
}

private struct Number: View {
    let text: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        Text(text).font(.system(size: size, weight: .heavy, design: .rounded)).foregroundStyle(color).fixedSize()
            .padding(.horizontal, 10).frame(minHeight: size * 1.6).background(Theme.cell, in: .rect(cornerRadius: 10, style: .continuous))
    }
}

private struct Ticket: View {
    let symbol: String
    let title: String
    let note: String
    var color = Theme.selection

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(color).frame(height: 28)
            Text(title).font(.system(size: 12.5, weight: .bold)).foregroundStyle(Theme.ink).fixedSize()
            Text(note).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.quietInk).fixedSize()
        }
        .frame(width: 104, height: 92)
        .background(Theme.cell, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.6), lineWidth: 1.5) }
    }
}

// MARK: Páginas

private struct NightsScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Flags().at(240, 28)
            ForEach(0..<7, id: \.self) { index in
                ZStack {
                    Circle().fill(index == 6 ? Theme.glow : Theme.cell)
                    Image(systemName: index == 6 ? "trophy.fill" : "moon.stars.fill").font(.system(size: 19)).foregroundStyle(Theme.ink)
                }
                .frame(width: 44, height: 44).at(54 + CGFloat(index) * 62, 100)
            }
            ForEach(0..<6, id: \.self) { index in Capsule().fill(Theme.ink.opacity(0.35)).frame(width: 12, height: 4).at(85 + CGFloat(index) * 62, 100) }
            Reveler().at(70, 176)
            SceneLabel("Pipoca").at(196, 176)
            SceneLabel("Quentão").at(290, 176)
            SceneLabel("Leilão").at(384, 176)
            SceneArrow(228, 176, to: 248, 176)
            SceneArrow(326, 176, to: 348, 176)
        }
    }
}

private struct HandScene: View {
    private let cards: [(Rank, Suit)] = [(.king, .hearts), (.king, .clubs), (.queen, .diamonds), (.ten, .spades), (.nine, .hearts), (.seven, .clubs), (.five, .diamonds), (.four, .spades), (.two, .hearts)]

    var body: some View {
        TutorialScene(Theme.felt) {
            ForEach(0..<9, id: \.self) { index in
                Playing(cards[index].0, cards[index].1, 47).at(36 + CGFloat(index) * 51, index < 2 ? 78 : 102)
            }
            ScenePointer().at(100, 100)
            SceneLabel("um par de reis!", color: Theme.done, isStrong: true).at(70, 22)
            Text("Jogar mão").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.cell).fixedSize()
                .padding(.horizontal, 16).frame(height: 32).background(Theme.selection, in: .rect(cornerRadius: 16)).at(240, 186)
        }
    }
}

private struct MathScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Playing(.king, .hearts, 62).at(56, 82)
            Playing(.king, .clubs, 62).at(128, 82)
            SceneLabel("um par: 12 pontos, mult. 2").at(114, 160)
            SceneLabel("cada rei: mais 13").at(114, 190)
            SceneArrow(174, 82, to: 212, 82)
            Number(text: "12 + 13 + 13", color: Theme.selection, size: 20).at(300, 50)
            Text("×").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink).at(392, 50)
            Number(text: "2", color: Theme.error).at(430, 50)
            Text("=").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink).at(320, 104)
            Number(text: "76", color: Theme.done, size: 34).at(378, 116)
            SceneLabel("pontos").at(378, 166)
        }
    }
}

private struct DiscardScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            ForEach(0..<2, id: \.self) { row in
                ScenePanel(200, 92).at(116, 62 + CGFloat(row) * 106)
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: row == 0 ? "hand.raised.fill" : "trash").font(.system(size: 25)).foregroundStyle(row == 0 ? Theme.selection : Theme.quietInk)
                        .at(66 + CGFloat(index) * 50, 48 + CGFloat(row) * 106)
                }
                Text(row == 0 ? "3 mãos por rodada" : "3 descartes").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink).fixedSize().at(116, 84 + CGFloat(row) * 106)
            }
            Playing(.two, .hearts).at(262, 92)
            Playing(.four, .spades).at(300, 104)
            SceneArrow(334, 98, to: 372, 98, bend: 8)
            Playing(.king, .diamonds).at(402, 92)
            Playing(.queen, .hearts).at(440, 104)
            SceneLabel("troque as fracas").at(350, 178)
        }
    }
}

private struct QueueScene: View {
    private let cards: [(Rank, Suit)] = [(.five, .hearts), (.seven, .hearts), (.eight, .hearts), (.jack, .hearts), (.ace, .hearts)]

    var body: some View {
        TutorialScene(Theme.felt) {
            ForEach(0..<5, id: \.self) { index in
                Playing(cards[index].0, cards[index].1, 58).at(82 + CGFloat(index) * 79, 100)
                SceneStep(index + 1).at(82 + CGFloat(index) * 79, 36)
            }
            SceneArrow(66, 160, to: 416, 160)
            SceneLabel("a primeira").at(82, 194)
            SceneLabel("a vizinha").at(240, 194)
            SceneLabel("a última").at(398, 194)
        }
    }
}

private struct StallScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Canvas { context, _ in
                for index in 0..<10 {
                    let x = 116 + CGFloat(index) * 34
                    var stripe = Path(CGRect(x: x, y: 14, width: 34, height: 26))
                    stripe.addEllipse(in: CGRect(x: x, y: 26, width: 34, height: 26))
                    context.fill(stripe, with: .color(index % 2 == 0 ? Theme.error : Theme.cell))
                }
                context.fill(Path(CGRect(x: 112, y: 168, width: 348, height: 14)), with: .color(Color(light: 0x8A5A35, dark: 0x8A5A35)))
            }
            Ticket(symbol: "gift.fill", title: "Prenda", note: "em toda mão").at(174, 114)
            Ticket(symbol: "book.fill", title: "Receita", note: "sobe uma mão", color: Theme.done).at(286, 114)
            Ticket(symbol: "sparkles", title: "Enfeite", note: "para uma carta", color: Theme.error).at(398, 114)
            Reveler().at(56, 128)
            Number(text: "R$ 6", color: Theme.done, size: 17).at(56, 194)
            SceneLabel("até seis prendas ao mesmo tempo").at(286, 202)
        }
    }
}

private struct OrderScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            ForEach(0..<2, id: \.self) { row in
                let y = 62 + CGFloat(row) * 106
                ScenePanel(456, 96).at(240, y)
                Text("mult. 2").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink).fixedSize().at(60, y)
                SceneArrow(96, y, to: 124, y)
                Number(text: row == 0 ? "+4" : "×3", color: row == 0 ? Theme.selection : Theme.error).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 1.5) }.at(162, y)
                SceneArrow(198, y, to: 226, y)
                Number(text: row == 0 ? "×3" : "+4", color: row == 0 ? Theme.error : Theme.selection).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 1.5) }.at(264, y)
                SceneArrow(300, y, to: 328, y)
                Text(row == 0 ? "18" : "10").font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(row == 0 ? Theme.done : Theme.quietInk).at(366, y)
                Face(row == 0 ? .happy : .sad, size: 36, color: Theme.ink).at(430, y)
            }
        }
    }
}

private struct AuctionScene: View {
    private let cards: [(Rank, Suit)] = [(.nine, .spades), (.nine, .hearts), (.nine, .clubs), (.king, .hearts), (.king, .clubs)]

    var body: some View {
        TutorialScene(Theme.felt) {
            ForEach(0..<5, id: \.self) { index in
                FairCardView(card: FairCard(Card(cards[index].0, cards[index].1)), width: 52, isDimmed: index > 2).at(48 + CGFloat(index) * 58, 100)
            }
            SceneLabel("só estas contam", color: Theme.done).at(106, 162)
            SceneLabel("estas não").at(252, 162)
            Reveler(mood: .angry).at(404, 100)
            Image(systemName: "megaphone.fill").font(.system(size: 28)).foregroundStyle(Theme.ink).at(346, 116)
            SceneLabel("Balcão curto!", isStrong: true).at(404, 34)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(Theme.felt) {
            Flags().at(240, 28)
            Playing(.queen, .hearts, 60).at(58, 128)
            Playing(.queen, .spades, 60).at(126, 128)
            Text("+").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink).at(178, 128)
            Ticket(symbol: "book.fill", title: "Receita", note: "sobe o par", color: Theme.done).at(248, 128)
            Reveler().at(386, 140)
            SceneLabel("O par é comigo!").at(386, 80)
        }
    }
}
