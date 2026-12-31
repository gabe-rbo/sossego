#!/usr/bin/env python3
"""Monta em uma pasta à parte o pacote da versão para Windows.

    python3 Windows/preparar.py PASTA [Jogo ...]     com "todos", todos os jogos;
                                                      com "parte:2/4", o segundo de quatro grupos;
                                                      com "salas", nenhum jogo e os testes das salas

O SwiftPM não aceita fontes de fora do pacote, e a versão do Mac não pode mudar por causa desta. Por isso as fontes
são copiadas, e só na cópia os `import` da Apple viram os equivalentes do PortUI.
"""
import os
import plistlib
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PORT = ROOT / "Windows"
GENERATED = "Catalog.swift"

IMPORTS = {
    "SwiftUI": "PortUI",
    "AppKit": "PortUI",
    "Darwin": "Foundation",
}
# No Mac, onde a montagem só serve para conferir, o Foundation não traz tudo o que há no CoreGraphics.
if sys.platform != "darwin":
    IMPORTS["CoreGraphics"] = "Foundation"

# O que o Foundation do Windows não tem, e um nome que o AppKitBackend também usa.
CALLS = {
    "NSViewRepresentable": "PortViewRepresentable",
    "-> CGPath": "-> Path",
    ".onChange(of:": ".whenChanged(of:",
    "URL.applicationSupportDirectory":
        "FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]",
    # Aqui dois dedos no touchpad chegam como a roda do mouse, que não faz jogadas.
    "Arraste o tabuleiro com o mouse, ou deslize **dois dedos** no trackpad.": "Arraste o tabuleiro com o mouse.",
}

# Os textos falam do Mac. "Computador" sozinho confundiria com o adversário, por isso "este PC".
WORDS = {r"\bMacs\b": "computadores", r"\b([Oo]utro|seu|do|ao) Mac\b": r"\1 computador", r"\bMac\b": "PC"}

# Aqui um construtor de views embrulha até o vazio, e o tipo deixa de ser `EmptyView`.
NOTHING = re.compile(r"\{ (?:_ in )?EmptyView\(\) \}\)")

# No Windows, um módulo que vem com o Swift traz outro `String.init` e o compilador fica em dúvida entre os dois.
LETTERS = re.compile(r'(String\(.*\? )("[^"]")( : "[^"]" \}\))')


# O SwiftCrossUI não tem máscaras. As dos jogos são retângulos: um lugar ou uma largura.
MASKS = {
    r"\.mask\(alignment: \.topLeading\) \{\s*(?://[^\n]*\n\s*)?Rectangle\(\)\.placed\(in: (.+)\)\s*\}": r".clipped(to: \1)",
    r"\.mask\(alignment: \.leading\) \{ Rectangle\(\)\.frame\(width: (.+)\) \}": r".clipped(toWidth: \1)",
}


# A `Theme` é a mesma do Mac, para as cores nunca se separarem; só muda como se faz uma cor de dois valores.
TWO_COLORS = """extension Color {
    public init(light: UInt32, dark: UInt32) {
        func color(_ hex: UInt32) -> Color {
            Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        self = .adaptive(light: color(light), dark: color(dark))
    }
}
"""


STYLE = re.compile(
    r"(?m)^private struct (\w+): ButtonStyle \{\n    func makeBody\(configuration: Configuration\) -> some View "
    r"\{ configuration\.label\.opacity\(configuration\.isPressed \? [\d.]+ : 1\) \}\n\}\n")


def theme(text: str) -> str:
    text, count = re.subn(r"(?ms)^extension Color \{\n.*?^\}\n", TWO_COLORS, text.replace("import AppKit\n", ""), count=1)
    if count != 1 or "NSColor" in text:
        raise SystemExit("Theme.swift mudou de forma: veja a função `theme` em Windows/preparar.py.")
    return text


RUN = """    public private(set) var run: RealtimeRun<R>? {
        didSet {
"""
RUN_APART = """    /// Avisa cada `Live` de que a partida andou.
    @ObservationIgnored let frames = FrameSignal()
    @ObservationIgnored public private(set) var run: RealtimeRun<R>? {
        didSet {
            frames.count &+= 1
"""


def realtime_session(text: str) -> str:
    """O SwiftCrossUI refaz também todas as telas de fora de quem lê um dado observado. A partida muda a cada quadro, então
    ela avisa por outro caminho, que só refaz o `Live` que a lê."""
    if RUN not in text:
        raise SystemExit("RealtimeSession.swift mudou de forma: veja `realtime_session` em Windows/preparar.py.")
    return text.replace(RUN, RUN_APART)


def convert(text: str) -> str:
    # O git do Windows baixa os arquivos com outra quebra de linha.
    text = text.replace("\r\n", "\n")
    if "public enum Theme {" in text:
        text = theme(text)
    if "public final class RealtimeSession<" in text:
        text = realtime_session(text)
    # Alguns jogos têm o próprio `Live`; aqui ele precisa ser o da suíte, pelo mesmo motivo.
    text = text.replace(
        "if let run = session.run { content(run.state, run.progress) }", "SuiteUI.Live(session, content: content)")
    def swap(match: re.Match) -> str:
        return match[1] + IMPORTS.get(match[2], match[2])
    for old, new in CALLS.items():
        text = text.replace(old, new)
    text = NOTHING.sub("nothing)", text)
    # Aqui o @AppStorage só guarda o que é Codable; no SwiftUI basta ter um texto por trás.
    text = re.sub(r"(\benum \w+: String(?:, CaseIterable)?) \{", r"\1, Codable {", text)
    # Dentro de uma view, `Content` é o conteúdo dela, e não o do modificador.
    text = text.replace("func body(content: Content)", "func body(content: ModifierContent)")
    # Um estilo de botão próprio do jogo, que só escurece o desenho durante o clique: é o `drawn` da suíte.
    text = STYLE.sub(r"@MainActor private func \1() -> DrawnButton { .drawn }\n", text)
    # O contorno de uma forma se calcula fora da thread principal, também quando ela guarda os pontos em uma constante.
    text = re.sub(r"(?m)^((?:private |fileprivate )?)(struct \w+: (?:Insettable)?Shape\b)", r"\1nonisolated \2", text)
    for old, new in MASKS.items():
        text = re.sub(old, new, text)
    for old, new in WORDS.items():
        text = re.sub(old, new, text)
    text = LETTERS.sub(r"\1\2 as Character\3", text)
    return re.sub(r"(?m)^(\s*(?:@\w+ )*(?:public )?import )(\w+)\s*$", swap, text)


def copy(source: Path, target: Path, converting: bool = True, ours: Path | None = None) -> None:
    """Copia uma pasta. Um arquivo de mesmo nome em `ours` entra no lugar do original."""
    files = {f.relative_to(source): f for f in source.rglob("*") if f.is_file() and not f.name.startswith(".")}
    own = {f.relative_to(ours): f for f in ours.rglob("*.swift")} if ours and ours.is_dir() else {}
    files.update(own)
    for name, file in files.items():
        destination = target / name
        data = file.read_bytes()
        if converting and name not in own and file.suffix == ".swift":
            data = convert(data.decode("utf-8")).encode("utf-8")
        # Sem mudança, o arquivo fica como está, para a compilação seguinte ser curta.
        if destination.exists() and destination.read_bytes() == data:
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
    for file in list(target.rglob("*")):
        if file.is_file() and file.relative_to(target) not in files and file.name != GENERATED:
            file.unlink()


def write(path: Path, text: str) -> None:
    if not path.exists() or path.read_text(encoding="utf-8") != text:
        path.write_text(text, encoding="utf-8", newline="\n")


def version() -> str:
    """A versão pedida na montagem ou, sem pedido, a do Mac. O programa a compara com as publicadas."""
    text = os.environ.get("VERSAO")
    if not text:
        text = plistlib.loads((ROOT / "Resources" / "Info.plist").read_bytes())["CFBundleShortVersionString"]
    if not re.fullmatch(r"\d+\.\d+(\.\d+)?", text):
        sys.exit(f"Versão inválida: {text}")
    return text


def catalog(games: list[str]) -> str:
    imports = "".join(f"import {name}UI\n" for name in games)
    modules = "".join(f"    AnyGameModule({name}Module.self),\n" for name in games)
    return f"// Escrito por preparar.py.\n{imports}import SuiteUI\n\n@MainActor let catalog: [AnyGameModule] = [\n{modules}]\nlet appVersion = \"{version()}\"\n"


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    stage = Path(sys.argv[1]).resolve()
    if stage == ROOT or ROOT.is_relative_to(stage):
        sys.exit("A pasta de montagem não pode ser a do repositório.")
    copy(PORT / "Tests", stage / "Tests", converting=False)
    wanted = sys.argv[2:]
    everything = sorted(p.name for p in (ROOT / "Games").iterdir() if (p / "Rules").is_dir())
    if wanted == ["todos"]:
        wanted = everything
    elif wanted == ["salas"]:
        wanted = []
        copy(ROOT / "Tests" / "RoomCoreTests", stage / "Tests" / "RoomCoreTests")
        if sys.platform == "darwin":
            copy(ROOT / "Sources" / "RoomCore", stage / "AppleRoomCore", converting=False)
    elif len(wanted) == 1 and wanted[0].startswith("parte:"):
        part, count = map(int, wanted[0].removeprefix("parte:").split("/"))
        wanted = everything[part - 1::count]
    stage.mkdir(parents=True, exist_ok=True)
    copy(PORT / "Sources", stage / "Sources", converting=False)
    for name in ("SuiteCore", "CardCore", "SuiteTestSupport", "RoomCore", "SuiteUI", "CardUI"):
        copy(ROOT / "Sources" / name, stage / "Shared" / name, ours=PORT / "Shared" / name)
    kits: set[str] = set()
    for name in wanted:
        game = ROOT / "Games" / name
        if not (game / "Rules").is_dir():
            sys.exit(f"Games/{name} não existe.")
        for part in ("Rules", "UI", "Tests"):
            if (game / part).is_dir():
                copy(game / part, stage / "Games" / name / part)
        listed = game / "Kits.txt"
        names = listed.read_text(encoding="utf-8").split() if listed.exists() else []
        kits.update(names)
        if any("import CardUI" in f.read_text(encoding="utf-8") for f in (game / "UI").rglob("*.swift")):
            names = names + ["CardUI"]
        write(stage / "Games" / name / "Modules.txt", "\n".join(names))
    for name in sorted(kits):
        copy(ROOT / "Kits" / name / "Sources", stage / "Kits" / name / "Sources", ours=PORT / "Kits" / name)
    for folder, keep in (("Games", set(wanted)), ("Kits", kits)):
        if (stage / folder).is_dir():
            for old in (stage / folder).iterdir():
                if old.name not in keep:
                    shutil.rmtree(old)
    write(stage / "Sources" / "Sossego" / GENERATED, catalog(wanted))
    # O Swift guarda a leitura do manifesto; com a lista de jogos nele, uma lista nova pede outra leitura.
    manifest = (PORT / "Package.swift.txt").read_text(encoding="utf-8")
    write(stage / "Package.swift", manifest + "\n// Jogos: " + " ".join(wanted) + "\n")
    if (PORT / "Package.resolved").exists() and not (stage / "Package.resolved").exists():
        shutil.copyfile(PORT / "Package.resolved", stage / "Package.resolved")


main()
