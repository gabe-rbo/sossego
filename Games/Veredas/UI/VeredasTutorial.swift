import SuiteUI
import SwiftUI
import VeredasRules

extension VeredasModule {
    public static func makeTutorial() -> [TutorialPage] {
        [
            TutorialPage(
                "Uma paisagem de todos",
                "Vocês montam o mesmo mapa, uma peça por vez, com trilhas, matas e campos. Cada um marca lugares com bandeirinhas. No fim, vence quem tiver mais pontos.") { VeredasArtwork().frame(width: 480, height: 230).modifier(Framed()) },
            TutorialPage(
                "Encaixe a peça sorteada",
                "Na sua vez sai uma peça. Clique em uma casa marcada para encaixar, e clique de novo para girar. Só aparecem os lugares em que ela cabe.") { PlaceScene() },
            TutorialPage(
                "As bordas precisam combinar",
                "É como um quebra-cabeça: trilha encosta em trilha, mata em mata, campo em campo. Se a partida tiver rio, rio em rio.") { MatchScene() },
            TutorialPage(
                "Marque com uma bandeirinha",
                "Depois de encaixar, você pode pôr uma bandeirinha em um lugar daquela peça. Só não vale se a região inteira já tem uma de alguém.") { ClaimScene() },
            TutorialPage(
                "Feche uma trilha",
                "Quando a trilha tem as duas pontas fechadas, ela vale 1 ponto por peça. A bandeirinha volta para você e pode ser usada de novo.") { TrailScene() },
            TutorialPage(
                "Feche uma mata",
                "Mata sem nenhum buraco vale 2 pontos por peça, e mais 2 por ipê amarelo. Se duas pessoas estão nela, ganha quem tem mais bandeirinhas.") { ForestScene() },
            TutorialPage(
                "Cerque um mirante",
                "Ele vale 1 ponto por peça em volta, mais a dele. Com as oito vizinhas no lugar, são 9 pontos, e a bandeirinha volta.") { LookoutScene() },
            TutorialPage(
                "O campo só conta no fim",
                "Cada mata fechada que encosta no seu campo vale 3 pontos no fim da partida. Mas a bandeirinha do campo não volta: não ponha muitas.") { MeadowScene() },
            TutorialPage(
                "O beija-flor",
                "Se estiver ligado em Novo jogo, cada um tem o seu. Ele pousa em mirante ou jardim. Em uma jogada sem bandeirinha, você pode chamá-lo de volta e marcar na hora.") { BirdScene() },
            TutorialPage(
                "Um bom começo",
                "Guarde sempre uma ou duas bandeirinhas e feche regiões pequenas para tê-las de volta. Para aprender com calma, escolha a variante Leve em Novo jogo.") { BeginScene() },
        ]
    }
}

// MARK: Peças dos desenhos

private struct Framed: ViewModifier {
    func body(content: Content) -> some View { TutorialScene(VeredasStyle.backdrop) { content.at(240, 115) } }
}

/// Uma peça do jogo, com uma bandeirinha ou um beija-flor em um dos trechos.
private struct Placed: Sendable {
    var column: Int, row: Int, kind: Int
    var rotation = 0
    var banner: (player: Int, segment: Int)?
    var bird: Int?

    init(_ column: Int, _ row: Int, _ kind: Int, _ rotation: Int = 0, banner: (player: Int, segment: Int)? = nil, bird: Int? = nil) {
        (self.column, self.row, self.kind, self.rotation, self.banner, self.bird) = (column, row, kind, rotation, banner, bird)
    }
}

private struct Land: View {
    let columns: Int, rows: Int
    let side: CGFloat
    let tiles: [Placed]
    var mark: CGFloat = 0.36
    /// Afasta o que está no mirante, para a torre aparecer.
    var shift: CGFloat = 0

    var body: some View {
        Canvas { [side, tiles, mark, shift] context, _ in
            for tile in tiles {
                let frame = CGRect(x: 2 + CGFloat(tile.column) * side, y: 2 + CGFloat(tile.row) * side, width: side, height: side)
                VeredasStyle.drawTile(context, tile.kind, rotation: tile.rotation, in: frame)
            }
            for tile in tiles {
                func place(_ segment: Int) -> CGPoint {
                    let spot = TileArt.all[tile.kind].spot(segment, rotation: tile.rotation)
                    let away = segment == Tile.all[tile.kind].nook ? shift : 0
                    return CGPoint(x: 2 + (CGFloat(tile.column) + spot.x + away) * side, y: 2 + (CGFloat(tile.row) + spot.y + away) * side)
                }
                if let banner = tile.banner { VeredasStyle.drawBanner(context, player: banner.player, center: place(banner.segment), height: side * mark) }
                if let bird = tile.bird, let nook = Tile.all[tile.kind].nook { VeredasStyle.drawBird(context, player: bird, center: place(nook), height: side * mark) }
            }
        }
        .frame(width: CGFloat(columns) * side + 4, height: CGFloat(rows) * side + 4)
    }
}

private struct Banner: View {
    let player: Int
    var size: CGFloat = 44
    var body: some View { BannerIcon(player: player).frame(width: size, height: size) }
}

private struct Target: View {
    let side: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.selection, style: StrokeStyle(lineWidth: 2.5, dash: [6, 4])).frame(width: side, height: side)
    }
}

// MARK: Páginas

private struct PlaceScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 1, rows: 1, side: 96, tiles: [Placed(0, 0, 18)]).at(76, 100)
            Target(side: 92).at(174, 100)
            ScenePointer().at(180, 106)
            SceneLabel("casa marcada").at(174, 174)
            ForEach(0..<2, id: \.self) { index in
                Land(columns: 1, rows: 1, side: 84, tiles: [Placed(0, 0, 11, index)]).at(292 + CGFloat(index) * 130, 100)
            }
            SceneArrow(342, 100, to: 372, 100, bend: 6)
            SceneLabel("clique de novo: gira").at(357, 174)
        }
    }
}

private struct MatchScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 2, rows: 1, side: 96, tiles: [Placed(0, 0, 11), Placed(1, 0, 5)]).at(124, 92)
            SceneBadge("checkmark", color: Theme.done, size: 28).at(66, 176)
            SceneLabel("trilha com trilha", color: Theme.done).at(148, 176)
            Land(columns: 2, rows: 1, side: 96, tiles: [Placed(0, 0, 11), Placed(1, 0, 10, 3)]).at(356, 92)
            SceneBadge("xmark", color: Theme.error, size: 28).at(300, 176)
            SceneLabel("trilha com mata", color: Theme.error).at(382, 176)
        }
    }
}

private struct ClaimScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 1, rows: 1, side: 180, tiles: [Placed(0, 0, 18, banner: (0, 1))], mark: 0.24).at(150, 115)
            SceneLabel("na mata?").at(300, 48)
            SceneLabel("na trilha!", color: Theme.done, isStrong: true).at(300, 98)
            SceneLabel("no campo?").at(300, 148)
            Banner(player: 0, size: 60).at(410, 92)
            SceneLabel("uma por jogada").at(400, 194)
        }
    }
}

private struct TrailScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 3, rows: 1, side: 98, tiles: [Placed(0, 0, 9, 3), Placed(1, 0, 4, 1, banner: (0, 0)), Placed(2, 0, 9, 1)]).at(172, 98)
            SceneLabel("fechada nos dois lados").at(172, 176)
            SceneArrow(332, 98, to: 366, 98)
            SceneLabel("3 pontos", color: Theme.done, isStrong: true).at(418, 74)
            Banner(player: 0).at(418, 118)
            SceneLabel("volta").at(418, 160)
        }
    }
}

private struct ForestScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 2, rows: 2, side: 100, tiles: [Placed(0, 0, 16, 1), Placed(1, 0, 16, 2, banner: (1, 0)), Placed(0, 1, 17), Placed(1, 1, 16, 3)]).at(132, 115)
            SceneLabel("4 peças: 8").at(332, 62)
            SceneLabel("1 ipê: mais 2").at(332, 96)
            SceneLabel("10 pontos", color: Theme.done, isStrong: true).at(332, 140)
            Banner(player: 1, size: 54).at(426, 100)
        }
    }
}

private struct LookoutScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 3, rows: 3, side: 68, tiles: [
                Placed(0, 0, 5, 3), Placed(1, 0, 4, 1), Placed(2, 0, 5), Placed(0, 1, 4), Placed(1, 1, 0, banner: (0, 0)), Placed(2, 1, 4),
                Placed(0, 2, 5, 2), Placed(1, 2, 4, 1), Placed(2, 2, 5, 1),
            ], mark: 0.4, shift: 0.26).at(140, 115)
            SceneLabel("8 em volta, mais a dele").at(362, 86)
            SceneLabel("9 pontos", color: Theme.done, isStrong: true).at(362, 128)
        }
    }
}

private struct MeadowScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 2, rows: 2, side: 100, tiles: [Placed(0, 0, 10, 2), Placed(1, 0, 10, 2), Placed(0, 1, 10, banner: (0, 1)), Placed(1, 1, 10)]).at(132, 115)
            SceneLabel("duas matas encostam no campo").at(356, 76)
            SceneLabel("6 pontos no fim", color: Theme.done, isStrong: true).at(356, 116)
            SceneLabel("esta fica até o fim").at(356, 156)
        }
    }
}

private struct BirdScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 1, rows: 1, side: 116, tiles: [Placed(0, 0, 0, bird: 0)], mark: 0.36, shift: 0.26).at(86, 94)
            SceneLabel("mirante").at(86, 176)
            Land(columns: 1, rows: 1, side: 116, tiles: [Placed(0, 0, 34)]).at(222, 94)
            SceneLabel("jardim: só ele pousa").at(222, 176)
            BirdIcon(player: 0).frame(width: 72, height: 72).at(388, 90)
            SceneLabel("Já posso voltar?").at(388, 150)
        }
    }
}

private struct BeginScene: View {
    var body: some View {
        TutorialScene(VeredasStyle.backdrop) {
            Land(columns: 2, rows: 1, side: 104, tiles: [Placed(0, 0, 10, 1), Placed(1, 0, 10, 3, banner: (0, 0))], mark: 0.3).at(126, 98)
            SceneLabel("mata pequena, 4 pontos").at(126, 180)
            SceneArrow(246, 98, to: 286, 98)
            ForEach(0..<3, id: \.self) { index in Banner(player: 0, size: 48).at(324 + CGFloat(index) * 48, 98) }
            SceneLabel("sempre com algumas na mão").at(368, 180)
        }
    }
}
