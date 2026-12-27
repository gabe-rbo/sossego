import Foundation

/// Quem está na sala.
public struct RoomPerson: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    /// Falso enquanto a conexão caiu e o lugar está guardado.
    public var isConnected = true

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = Self.clean(name)
    }

    /// Nomes vêm de fora: uma linha curta, sem caracteres de controle.
    static func clean(_ name: String) -> String {
        let line = name.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        }
        let text = String(String.UnicodeScalarView(line)).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? "Alguém" : String(text.prefix(18))
    }
}

/// O que todos na sala veem antes e durante a partida.
public struct RoomInfo: Codable, Equatable, Sendable {
    public var game: String
    public var rulesVersion: Int
    /// Lugares a partir do anfitrião, na ordem em que se joga. `nil` é do computador.
    public var seats: [RoomPerson?]
    public var isPlaying: Bool

    public init(game: String, rulesVersion: Int, seats: [RoomPerson?], isPlaying: Bool) {
        self.game = game
        self.rulesVersion = rulesVersion
        self.seats = seats
        self.isPlaying = isPlaying
    }
}

/// A mesa vista de um lugar. O conteúdo é do jogo; aqui passa fechado.
public struct TableUpdate: Codable, Equatable, Sendable {
    public struct Step: Codable, Equatable, Sendable {
        /// Como este lugar viu a jogada, sem nada que ele não possa saber.
        public var move: Data
        public var isMine: Bool
        public var state: Data

        public init(move: Data, isMine: Bool, state: Data) {
            self.move = move
            self.isMine = isMine
            self.state = state
        }
    }

    /// Muda a cada partida. Não é a semente, que entregaria todas as cartas.
    public var match: UInt64
    /// Quantas jogadas já houve depois de `steps`. Uma resposta para outra posição é ignorada.
    public var cursor: Int
    /// Preenchido quando a partida começa ou alguém volta. Aí a primeira de `steps` é a posição inicial, sem jogada.
    public var options: Data?
    public var steps: [Step]
    public var isYourTurn: Bool
    /// Nomes por lugar, a partir de quem recebe. `nil` é do computador.
    public var names: [String?]
    /// De quem se espera uma jogada, ou vazio se é do computador ou acabou.
    public var waitingFor: [String]

    public init(match: UInt64, cursor: Int, options: Data?, steps: [Step], isYourTurn: Bool, names: [String?],
                waitingFor: [String]) {
        self.match = match
        self.cursor = cursor
        self.options = options
        self.steps = steps
        self.isYourTurn = isYourTurn
        self.names = names
        self.waitingFor = waitingFor
    }
}

public enum RoomRefusal: String, Codable, Sendable {
    case full, otherVersion, removed

    public var text: String {
        switch self {
        case .full: "A sala já está cheia."
        case .otherVersion: "Os dois Macs precisam ter a mesma versão do Sossego."
        case .removed: "Quem abriu a sala deu o seu lugar ao computador."
        }
    }
}

enum GuestMessage: Codable, Equatable, Sendable {
    /// `token` é o segredo com que a mesma pessoa retoma o lugar se a conexão cair.
    case hello(version: Int, token: UUID, name: String)
    case move(match: UInt64, cursor: Int, move: Data)
    case leave
    case ping
}

enum HostMessage: Codable, Equatable, Sendable {
    case welcome(person: UUID)
    case refused(RoomRefusal)
    case info(RoomInfo)
    case table(TableUpdate)
    /// Só o anfitrião encerra; quem fica volta para a biblioteca.
    case closed
    case ping
}

enum RoomProtocol {
    /// Aumente quando o formato das mensagens mudar.
    static let version = 1
    static let service = "_sossego._tcp"
    static let hostLimit = 8 << 20
    static let guestLimit = 64 << 10
}
