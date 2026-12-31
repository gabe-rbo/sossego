"""Busca as dependências de uma pasta montada pelo preparar.py e conserta nelas o que o SwiftCrossUI erra.

Uso: python remendar.py <pasta> [opções do swift build]

O remendo está em swift-cross-ui.patch: divide por igual o espaço de uma pilha entre partes igualmente flexíveis, como faz
o SwiftUI, arredonda para cima a medida dos textos, deixa um texto encolher até caber, guarda as medidas já feitas,
faz uma moldura com máximo ocupar o espaço oferecido e junta as atualizações de uma mesma mudança, de fora para dentro.
Também escurece a barra de título da janela quando o Windows está no modo escuro, e uma folha pedida antes de a janela
ficar pronta espera por ela, em vez de fechar o programa. As linhas de um texto obedecem a `multilineTextAlignment`.
Pode ser repetido à vontade: cada vez parte dos arquivos originais.

Com a variável SOSSEGO_SONDA, o programa escreve quanto cada atualização demorou. Só para desenvolver.
"""
import os
import stat
import subprocess
import sys
from pathlib import Path

stage = Path(sys.argv[1]).resolve()
patch = Path(__file__).resolve().parent / "swift-cross-ui.patch"
subprocess.run(["swift", "package", *sys.argv[2:], "resolve"], cwd=stage, check=True)
library = stage / ".build/checkouts/swift-cross-ui"
# O git do Windows pode ter baixado o remendo com outra quebra de linha.
text = patch.read_bytes().replace(b"\r\n", b"\n")
PROBE = """        let probeStart = ProcessInfo.processInfo.systemUptime
        defer {
            let (from, to) = (Int(probeStart * 1000), Int(ProcessInfo.processInfo.systemUptime * 1000))
            FileHandle.standardError.write(Data("sonda: \\(from) +\\(to - from) \\(String(describing: NodeView.self).prefix(120))\\n".utf8))
        }
"""
changed = [line[6:] for line in text.decode().splitlines() if line.startswith("+++ b/")]
for name in changed:
    file = library / name
    os.chmod(file, file.stat().st_mode | stat.S_IWRITE)
    original = subprocess.run(["git", "show", f"HEAD:{name}"], cwd=library, check=True, capture_output=True).stdout
    before, times = file.read_bytes(), file.stat()
    file.write_bytes(original.replace(b"\r\n", b"\n"))
    result = subprocess.run(["git", "apply", f"--include={name}", "-"], cwd=library, input=text)
    if result.returncode:
        raise SystemExit(f"O remendo não serviu em {name}: a versão do SwiftCrossUI mudou?")
    if name.endswith("/ViewGraphNode.swift") and os.environ.get("SOSSEGO_SONDA"):
        code, start = file.read_text(encoding="utf-8"), "    private func bottomUpUpdate() {\n"
        assert code.count(start) == 1
        file.write_text(code.replace(start, start + PROBE), encoding="utf-8", newline="\n")
    after = file.read_bytes()
    # Sem mudança, o arquivo volta a ter a data de antes, para a compilação seguinte ser curta.
    if after == before:
        os.utime(file, ns=(times.st_atime_ns, times.st_mtime_ns))
print("SwiftCrossUI remendado:", ", ".join(changed))
