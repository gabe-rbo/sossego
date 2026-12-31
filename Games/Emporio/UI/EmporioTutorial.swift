import EmporioRules
import SuiteUI
import SwiftUI

extension EmporioModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "A melhor venda da cidade",
                "Você cuida de um secos e molhados. Encha a prateleira com produtos e ganhe fama. Quem chegar primeiro à meta de fama encerra a partida.") { ShopScene() },
            TutorialPage(
                "Uma coisa por vez",
                "Na sua vez, escolha só uma: levar mercadorias, comprar um produto ou fazer uma encomenda. Depois é a vez do próximo.") { ChoiceScene() },
            TutorialPage(
                "Leve mercadorias",
                "Pegue três diferentes. Ou pegue duas iguais, se a pilha tiver quatro ou mais. Clique nas pilhas e confirme em Levar.") { TakeScene() },
            TutorialPage(
                "Leia o produto",
                "Embaixo está o preço, em mercadorias. No alto, à esquerda, o que ele rende. A estrela mostra a fama. Este produto custa quatro de um tipo e um de outro.") { CardScene() },
            TutorialPage(
                "Cada produto dá desconto",
                "Aqui está o segredo do jogo. Um produto de mel na prateleira tira um mel do preço de tudo o que você comprar depois, para sempre.") { DiscountScene() },
            TutorialPage(
                "Guarde com uma encomenda",
                "Gostou de um produto, mas falta mercadoria? Encomende: ele fica guardado para você, e você ganha um vale, que serve no lugar de qualquer mercadoria.") { OrderScene() },
            TutorialPage(
                "Fregueses ilustres",
                "Eles aparecem sozinhos quando a sua prateleira tem os produtos que procuram. Cada um traz três de fama, sem gastar a sua vez.") { GuestScene() },
            TutorialPage(
                "Um bom começo",
                "Compre primeiro os produtos baratos: eles não dão muita fama, mas os descontos deixam os caros quase de graça. Boas vendas!") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

private struct Good: View {
    let kind: Int
    var size: CGFloat = 40
    init(_ kind: Int, _ size: CGFloat = 40) { (self.kind, self.size) = (kind, size) }

    var body: some View {
        Canvas { [kind, size] context, area in
            EmporioArt.good(&context, kind, center: CGPoint(x: area.width / 2, y: area.height / 2), size: size)
        }
        .frame(width: size * 1.3, height: size * 1.3)
    }
}

/// O rótulo de um produto do jogo, no tamanho do tabuleiro.
private struct Label: View {
    let card: EmporioCard
    var isBuyable = false

    var body: some View {
        Canvas { [card, isBuyable] context, _ in EmporioArt.card(&context, card, in: CGRect(x: 2, y: 2, width: 80, height: 80), buyable: isBuyable) }
            .frame(width: 84, height: 84)
    }
}

private struct Seal: View {
    let fame: Int
    var size: CGFloat = 30

    var body: some View {
        Canvas { [fame, size] context, area in
            EmporioArt.fameSeal(&context, fame, center: CGPoint(x: area.width / 2, y: area.height / 2), size: size)
        }
        .frame(width: size * 1.3, height: size * 1.3)
    }
}

private struct Keeper: View {
    var mood = Face.Mood.happy
    var apron = EmporioArt.fills[3]
    var hat: Color?

    var body: some View {
        ZStack {
            RoundedTop(28).fill(apron).frame(width: 74, height: 42).offset(y: 34)
            Circle().fill(Color(light: 0xE8B78A, dark: 0xE8B78A)).frame(width: 54, height: 54)
            Face(mood, size: 38).offset(y: 3)
            if let hat {
                Rectangle().fill(hat).frame(width: 36, height: 22).offset(y: -36)
                Capsule().fill(hat).frame(width: 62, height: 8).offset(y: -24)
            }
        }
        .frame(width: 78, height: 110)
    }
}

/// O balcão de madeira.
private struct Plank: View {
    let width: CGFloat
    var body: some View { RoundedRectangle(cornerRadius: 3).fill(EmporioArt.woodDark).frame(width: width, height: 10) }
}

/// Os produtos usados nos desenhos, tirados do baralho do jogo.
private enum Sample {
    static let honey = EmporioCard.all.first { $0.tier == 0 && $0.good == 2 }!
    static let cocoa = EmporioCard.all.first { $0.tier == 0 && $0.good == 1 }!
    static let coffee = EmporioCard.all.first { $0.tier == 0 && $0.good == 0 }!
    static let famous = EmporioCard.all.first { card in card.tier == 0 && card.fame == 1 && (0..<5).contains { card.cost[$0] == 4 } }!
    static let grand = EmporioCard.all.first { $0.tier == 2 && $0.fame == 5 }!
}

// MARK: Páginas

private struct ShopScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            Canvas { context, _ in
                for index in 0..<12 {
                    let x = CGFloat(index) * 40
                    var stripe = Path(CGRect(x: x, y: 0, width: 40, height: 24))
                    stripe.addEllipse(in: CGRect(x: x, y: 8, width: 40, height: 32))
                    context.fill(stripe, with: .color(index % 2 == 0 ? EmporioArt.fills[1] : EmporioArt.paper))
                }
            }
            Label(card: Sample.coffee).at(196, 108)
            Label(card: Sample.cocoa).at(286, 108)
            Label(card: Sample.honey).at(376, 108)
            Plank(width: 300).at(286, 156)
            Keeper().at(76, 134)
            Good(3, 30).at(196, 186)
            Good(4, 30).at(240, 186)
            Seal(fame: 5).at(376, 188)
            SceneLabel("fama").at(424, 188)
        }
    }
}

private struct ChoiceScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            ForEach(0..<3, id: \.self) { index in
                let x = 88 + CGFloat(index) * 152
                ScenePanel(140, 190, color: EmporioArt.paper).at(x, 115)
                SceneStep(index + 1).at(x, 40)
                Text(["levar", "comprar", "encomendar"][index]).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(EmporioArt.ink).fixedSize().at(x, 184)
            }
            Good(0, 30).at(52, 108)
            Good(1, 30).at(88, 108)
            Good(2, 30).at(124, 108)
            Label(card: Sample.honey, isBuyable: true).at(240, 110)
            Label(card: Sample.cocoa).at(370, 110)
            Good(5, 34).at(434, 110)
        }
    }
}

private struct TakeScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            ScenePanel(200, 150, color: EmporioArt.paper).at(112, 100)
            ScenePanel(200, 150, color: EmporioArt.paper).at(368, 100)
            Good(0, 44).at(50, 92)
            Good(2, 44).at(112, 92)
            Good(3, 44).at(174, 92)
            Text("ou").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(EmporioArt.ink).at(240, 100)
            Good(1, 44).at(336, 92)
            Good(1, 44).at(400, 92)
            SceneLabel("três diferentes").at(112, 152)
            SceneLabel("duas iguais").at(368, 152)
            SceneLabel("você pode guardar até dez").at(240, 204)
        }
    }
}

private struct CardScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            Label(card: Sample.famous).at(240, 115)
            SceneLabel("rende isto").at(96, 60)
            SceneArrow(140, 62, to: 200, 84, bend: 6)
            SceneLabel("fama").at(386, 60)
            SceneArrow(358, 62, to: 284, 84, bend: -6)
            SceneLabel("preço").at(386, 170)
            SceneArrow(356, 168, to: 286, 144, bend: 6)
        }
    }
}

private struct DiscountScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            Label(card: Sample.honey).at(72, 84)
            Plank(width: 108).at(72, 132)
            SceneLabel("na sua prateleira").at(72, 166)
            SceneArrow(130, 84, to: 176, 84)
            ScenePanel(276, 176, color: EmporioArt.paper).at(326, 115)
            Text("preço").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(EmporioArt.ink).fixedSize().at(228, 72)
            ForEach(0..<3, id: \.self) { index in Good(2, 34).opacity(index == 2 ? 0.3 : 1).at(290 + CGFloat(index) * 44, 72) }
            Image(systemName: "xmark").font(.system(size: 26, weight: .heavy)).foregroundStyle(Theme.error).at(378, 72)
            Good(4, 34).at(424, 72)
            Text("você paga").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(EmporioArt.ink).fixedSize().at(236, 150)
            ForEach(0..<2, id: \.self) { index in Good(2, 34).at(310 + CGFloat(index) * 44, 150) }
            Good(4, 34).at(398, 150)
        }
    }
}

private struct OrderScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            Label(card: Sample.grand).at(80, 100)
            SceneArrow(134, 100, to: 178, 100)
            Keeper().at(236, 108)
            SceneLabel("Guarda para mim?").at(236, 34)
            Text("+").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(EmporioArt.ink).at(306, 100)
            Good(5, 60).at(372, 100)
            SceneLabel("um vale").at(372, 158)
            SceneLabel("até três encomendas").at(236, 198)
        }
    }
}

private struct GuestScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            Keeper(apron: EmporioArt.fills[0], hat: EmporioArt.ink).at(90, 122)
            SceneLabel("Que beleza de prateleira!").at(116, 36)
            ForEach(0..<4, id: \.self) { index in Good(1, 34).at(222 + CGFloat(index) * 42, 84) }
            Plank(width: 190).at(286, 110)
            ForEach(0..<3, id: \.self) { index in Good(3, 34).at(222 + CGFloat(index) * 42, 144) }
            Plank(width: 190).at(286, 170)
            SceneArrow(392, 120, to: 416, 120)
            Seal(fame: 3, size: 38).at(446, 120)
            SceneLabel("3 de fama").at(434, 172)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(EmporioArt.shelf) {
            Label(card: Sample.coffee, isBuyable: true).at(66, 106)
            Label(card: Sample.honey, isBuyable: true).at(156, 106)
            SceneLabel("primeiro estes").at(111, 172)
            SceneArrow(210, 106, to: 256, 106)
            Label(card: Sample.grand).at(308, 106)
            SceneLabel("depois este").at(308, 172)
            Keeper().at(420, 116)
        }
    }
}
