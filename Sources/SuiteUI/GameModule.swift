import SuiteCore
import SwiftUI

/// Famílias da biblioteca, na ordem em que aparecem.
public enum GameFamily: String, CaseIterable, Identifiable, Sendable {
    case logic, solitaire, cards, board, action, adventure, words, classics

    public var id: Self { self }

    public var title: String {
        switch self {
        case .logic: "Lógica"
        case .solitaire: "Paciências"
        case .cards: "Cartas"
        case .board: "Tabuleiro"
        case .action: "Ação e estratégia"
        case .adventure: "Aventura"
        case .words: "Palavras"
        case .classics: "Clássicos"
        }
    }

    public var symbol: String {
        switch self {
        case .logic: "square.grid.3x3.topleft.filled"
        case .solitaire: "suit.spade"
        case .cards: "rectangle.portrait.on.rectangle.portrait"
        case .board: "checkerboard.rectangle"
        case .action: "bolt"
        case .adventure: "map"
        case .words: "character.cursor.ibeam"
        case .classics: "sparkles"
        }
    }
}

/// Texto que descreve um jogo na biblioteca e na ajuda. Não cria nada ao abrir o app.
public struct GameInfo: Identifiable, Sendable {
    /// Estável para sempre: é o nome do arquivo salvo. Só minúsculas, números e hífen.
    public let id: String
    public let title: String
    /// Uma frase curta para o cartão da biblioteca.
    public let tagline: String
    public let family: GameFamily
    /// Objetivo e regras, uma ideia por item. Aceita Markdown simples.
    public let rules: [String]
    /// Cliques, arrastos e teclas.
    public let controls: [String]

    public init(
        id: String, title: String, tagline: String, family: GameFamily, rules: [String], controls: [String]
    ) {
        self.id = id
        self.title = title
        self.tagline = tagline
        self.family = family
        self.rules = rules
        self.controls = controls
    }
}

/// O ponto de entrada de um jogo. Cada `Games/<Nome>/UI` declara `public enum <Nome>Module: GameModule`.
@MainActor
public protocol GameModule {
    associatedtype Screen: View
    associatedtype Artwork: View

    static var info: GameInfo { get }
    /// A tela do jogo, normalmente uma `GameScaffold`.
    static func makeScreen(store: SaveStore) -> Screen
    /// Ilustração do cartão na biblioteca. Desenhe em código, sem animação e sem Liquid Glass.
    static func makeArtwork() -> Artwork
    /// Páginas que ensinam o jogo aos poucos, com desenhos. Só para jogos complexos; vazio, não há tutorial.
    static func makeTutorial() -> [TutorialPage]
}

extension GameModule {
    public static func makeTutorial() -> [TutorialPage] { [] }
}

/// Um jogo do catálogo, sem o tipo concreto.
@MainActor
public struct AnyGameModule: Identifiable {
    public nonisolated let id: String
    public let info: GameInfo
    public let makeScreen: (SaveStore) -> AnyView
    public let makeArtwork: () -> AnyView
    public let makeTutorial: () -> [TutorialPage]

    public init<M: GameModule>(_ module: M.Type) {
        id = M.info.id
        info = M.info
        makeScreen = { AnyView(M.makeScreen(store: $0).environment(\.tutorial, M.makeTutorial())) }
        makeArtwork = { AnyView(M.makeArtwork()) }
        makeTutorial = { M.makeTutorial() }
    }
}
