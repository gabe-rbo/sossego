import Foundation

/// O número de uma versão do app, como "0.2.0" ou "v0.2". O que falta no fim vale zero.
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    private let parts: [Int]

    public init?(_ text: String) {
        let digits = text.hasPrefix("v") ? text.dropFirst() : Substring(text)
        let pieces = digits.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = pieces.compactMap { piece in piece.allSatisfy { ("0"..."9").contains($0) } ? Int(piece) : nil }
        guard (1...3).contains(pieces.count), numbers.count == pieces.count else { return nil }
        parts = numbers + Array(repeating: 0, count: 3 - numbers.count)
    }

    public static func < (a: Self, b: Self) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
    public var description: String { parts.map(String.init).joined(separator: ".") }
}

/// Um trecho das novidades de uma versão, pronto para a tela.
public enum NewsLine: Hashable, Sendable {
    case heading(String), bullet(String), paragraph(String)

    /// As novidades nas notas de uma versão: só a parte "O que mudou", porque o resto ensina a instalar. Sem essa parte,
    /// vale tudo. O negrito continua marcado com `**`.
    public static func read(_ notes: String) -> [NewsLine] {
        var lines = notes.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if let start = lines.firstIndex(where: { $0.hasPrefix("## O que mudou") }) {
            lines = Array(lines[(start + 1)...].prefix { !$0.hasPrefix("## ") && !$0.hasPrefix("# ") })
        }
        var result: [NewsLine] = []
        /// A linha seguinte continua o trecho anterior.
        var isOpen = false
        var isCode = false
        for line in lines {
            var text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("```") {
                isCode.toggle()
                isOpen = false
                continue
            }
            if isCode { continue }
            if text.hasPrefix(">") { text = text.dropFirst().trimmingCharacters(in: .whitespaces) }
            if text.isEmpty {
                isOpen = false
            } else if text.hasPrefix("#") {
                result.append(.heading(plain(text.drop { $0 == "#" })))
                isOpen = false
            } else if text.hasPrefix("- ") || text.hasPrefix("* ") {
                result.append(.bullet(plain(text.dropFirst(2))))
                isOpen = true
            } else if isOpen, let last = result.popLast() {
                switch last {
                case .bullet(let start): result.append(.bullet(start + " " + plain(text)))
                case .paragraph(let start), .heading(let start): result.append(.paragraph(start + " " + plain(text)))
                }
            } else {
                result.append(.paragraph(plain(text)))
                isOpen = true
            }
        }
        return result
    }

    /// Um endereço vira só o texto dele, e as marcas de código somem.
    private static func plain(_ text: some StringProtocol) -> String {
        String(text).trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "`", with: "")
    }
}

/// Uma versão mais nova que a deste app, com o arquivo que serve neste computador.
public struct AppUpdate: Equatable, Sendable {
    /// O que mudou em uma versão. Quem pulou versões vê as novidades de todas.
    public struct News: Equatable, Sendable {
        public let version: AppVersion
        public let lines: [NewsLine]
    }

    public let version: AppVersion
    /// Da mais nova para a mais antiga.
    public let news: [News]
    public let file: URL
    public let size: Int
    /// A soma do arquivo, em hexadecimal, como o GitHub a calculou.
    public let sha256: String

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let size: Int
            let digest: String?
            let browser_download_url: String
        }
        let tag_name: String
        let body: String?
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
    }

    /// Lê a lista de versões do GitHub. `nil` se não há nada mais novo.
    /// - Parameters:
    ///   - asset: nome do arquivo que serve neste computador. Uma versão sem ele não conta.
    ///   - source: de onde os arquivos podem vir; um endereço de outro lugar é recusado.
    public static func find(in list: Data, newerThan current: AppVersion, asset: String, source: String) throws -> AppUpdate? {
        let found = try JSONDecoder().decode([Release].self, from: list).compactMap { release -> (AppVersion, Release, Release.Asset, String)? in
            guard !release.draft, !release.prerelease, let version = AppVersion(release.tag_name), version > current,
                  let asset = release.assets.first(where: { $0.name == asset }), asset.browser_download_url.hasPrefix(source),
                  let digest = asset.digest?.lowercased(), digest.hasPrefix("sha256:"), digest.count == 71
            else { return nil }
            return (version, release, asset, String(digest.dropFirst(7)))
        }.sorted { $0.0 > $1.0 }
        guard let (version, _, asset, sum) = found.first, let file = URL(string: asset.browser_download_url) else { return nil }
        return AppUpdate(
            version: version, news: found.map { News(version: $0.0, lines: NewsLine.read($0.1.body ?? "")) },
            file: file, size: asset.size, sha256: sum)
    }
}

/// Quando procurar versões novas e quando avisar, guardado entre uma abertura e outra do app.
public struct UpdateMemory: @unchecked Sendable {
    // `UserDefaults` pode ser usado de qualquer thread.
    private let defaults: UserDefaults
    private static let off = "AtualizacaoSemAviso", checked = "AtualizacaoProcuradaEm"
    private static let skipped = "AtualizacaoPulada", postponed = "AtualizacaoAdiada", until = "AtualizacaoAdiadaAte"

    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// O app procura sozinho. Já vem ligado.
    public var isAutomatic: Bool {
        get { !defaults.bool(forKey: Self.off) }
        nonmutating set { defaults.set(!newValue, forKey: Self.off) }
    }

    /// Uma vez por dia. Um relógio que voltou no tempo não impede de procurar.
    public func isDue(at now: Date) -> Bool {
        guard isAutomatic else { return false }
        let passed = now.timeIntervalSince1970 - defaults.double(forKey: Self.checked)
        return passed < 0 || passed >= 20 * 3600
    }

    /// Não precisa procurar de novo hoje. Uma busca que falhou, ou um aviso que ninguém respondeu, não conta.
    public func markChecked(at now: Date) { defaults.set(now.timeIntervalSince1970, forKey: Self.checked) }

    public func skip(_ version: AppVersion) { defaults.set(version.description, forKey: Self.skipped) }

    /// Três dias sem falar desta versão. Uma ainda mais nova avisa antes disso.
    public func postpone(_ version: AppVersion, at now: Date) {
        defaults.set(version.description, forKey: Self.postponed)
        defaults.set(now.timeIntervalSince1970 + 3 * 86400, forKey: Self.until)
    }

    /// Se o aviso desta versão pode aparecer sem ninguém pedir.
    public func mayAnnounce(_ version: AppVersion, at now: Date) -> Bool {
        if let skipped = defaults.string(forKey: Self.skipped).flatMap(AppVersion.init), version <= skipped { return false }
        guard defaults.string(forKey: Self.postponed).flatMap(AppVersion.init) == version else { return true }
        let left = defaults.double(forKey: Self.until) - now.timeIntervalSince1970
        return left <= 0 || left > 3 * 86400
    }
}
