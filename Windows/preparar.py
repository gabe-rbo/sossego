#!/usr/bin/env python3
"""Monta em uma pasta à parte o pacote da versão para Windows.

    python3 Windows/preparar.py PASTA [Jogo ...]     com "todos", todos os jogos;
                                                      com "parte:2/4", o segundo de quatro grupos

O SwiftPM não aceita fontes de fora do pacote, e a versão do Mac não pode mudar por causa desta. Por isso as fontes
são copiadas, e só na cópia os `import` da Apple viram os equivalentes do PortUI.
"""
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PORT = ROOT / "Windows"

IMPORTS = {
    "SwiftUI": "PortUI",
    "AppKit": "PortUI",
    "Darwin": "Foundation",
    "CoreGraphics": "Foundation",
}

# O que o Foundation do Windows não tem.
CALLS = {
    "URL.applicationSupportDirectory":
        "FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]",
}


# No Windows, um módulo que vem com o Swift traz outro `String.init` e o compilador fica em dúvida entre os dois.
LETTERS = re.compile(r'(String\(.*\? )("[^"]")( : "[^"]" \}\))')


def convert(text: str) -> str:
    def swap(match: re.Match) -> str:
        return match[1] + IMPORTS.get(match[2], match[2])
    for old, new in CALLS.items():
        text = text.replace(old, new)
    text = LETTERS.sub(r"\1\2 as Character\3", text)
    return re.sub(r"(?m)^(\s*(?:@\w+ )*(?:public )?import )(\w+)\s*$", swap, text)


def copy(source: Path, target: Path, converting: bool = True) -> None:
    for file in source.rglob("*"):
        if not file.is_file() or file.name.startswith("."):
            continue
        destination = target / file.relative_to(source)
        data = file.read_bytes()
        if converting and file.suffix == ".swift":
            data = convert(data.decode("utf-8")).encode("utf-8")
        # Sem mudança, o arquivo fica como está, para a compilação seguinte ser curta.
        if destination.exists() and destination.read_bytes() == data:
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
    for file in list(target.rglob("*")):
        if file.is_file() and not (source / file.relative_to(target)).exists():
            file.unlink()


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    stage = Path(sys.argv[1]).resolve()
    if stage == ROOT or ROOT.is_relative_to(stage):
        sys.exit("A pasta de montagem não pode ser a do repositório.")
    wanted = sys.argv[2:]
    everything = sorted(p.name for p in (ROOT / "Games").iterdir() if (p / "Rules").is_dir())
    if wanted == ["todos"]:
        wanted = everything
    elif len(wanted) == 1 and wanted[0].startswith("parte:"):
        part, count = map(int, wanted[0].removeprefix("parte:").split("/"))
        wanted = everything[part - 1::count]
    stage.mkdir(parents=True, exist_ok=True)
    copy(PORT / "Sources", stage / "Sources", converting=False)
    copy(PORT / "Tests", stage / "Tests", converting=False)
    for name in ("SuiteCore", "CardCore", "SuiteTestSupport"):
        copy(ROOT / "Sources" / name, stage / "Shared" / name)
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
        # Toca som com recursos da Apple; as regras não dependem dele.
        names = [kit for kit in names if kit != "ChimeKit"]
        kits.update(names)
        (stage / "Games" / name / "Kits.txt").write_text("\n".join(names), encoding="utf-8")
    for name in sorted(kits):
        copy(ROOT / "Kits" / name / "Sources", stage / "Kits" / name / "Sources")
    for folder, keep in (("Games", set(wanted)), ("Kits", kits)):
        if (stage / folder).is_dir():
            for old in (stage / folder).iterdir():
                if old.name not in keep:
                    shutil.rmtree(old)
    shutil.copyfile(PORT / "Package.swift.txt", stage / "Package.swift")
    if (PORT / "Package.resolved").exists() and not (stage / "Package.resolved").exists():
        shutil.copyfile(PORT / "Package.resolved", stage / "Package.resolved")


main()
