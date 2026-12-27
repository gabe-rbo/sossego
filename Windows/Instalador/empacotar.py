"""Junta em uma pasta tudo o que o Sossego precisa para abrir em um Windows sem nada instalado.

Uso: python empacotar.py PASTA_DO_BUILD PASTA_DAS_BIBLIOTECAS DESTINO

Segue as DLLs que o programa pede, uma a uma. As do próprio Windows ficam de fora; se faltar qualquer outra, para.
"""

import ctypes
import glob
import os
import shutil
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SYSTEM = Path(os.environ["SystemRoot"]) / "System32"
# Estão no System32 desta máquina porque alguém as instalou; um Windows novo não as tem.
NOT_FROM_WINDOWS = ("vcruntime", "msvcp", "concrt", "vccorlib", "vcomp")


def imports(path: Path) -> list[str]:
    """As DLLs que um executável pede, lidas do próprio arquivo, inclusive as de carga adiada."""
    data = path.read_bytes()
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    sections, header_size = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
    directories = pe + 24 + 112  # PE32+, o formato de 64 bits
    table = [struct.unpack_from("<IIII", data, pe + 24 + header_size + 40 * i + 8) for i in range(sections)]

    def offset(address: int) -> int:
        for size, start, raw_size, raw in table:
            if start <= address < start + max(size, raw_size):
                return raw + address - start
        raise ValueError(f"{path}: endereço {address:x} fora do arquivo")

    names = []
    for index, step, name_at in ((1, 20, 12), (13, 32, 4)):
        address = struct.unpack_from("<I", data, directories + 8 * index)[0]
        if not address:
            continue
        entry = offset(address)
        while name := struct.unpack_from("<I", data, entry + name_at)[0]:
            start = offset(name)
            names.append(data[start:data.index(b"\0", start)].decode("ascii"))
            entry += step
    return names


def hide_console(path: Path) -> None:
    """Marca o programa como de janela; sem isso, um terminal abre junto."""
    data = bytearray(path.read_bytes())
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    struct.pack_into("<H", data, pe + 24 + 68, 2)
    path.write_bytes(data)


def set_icon(path: Path, icon: Path) -> None:
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.BeginUpdateResourceW.restype = ctypes.c_void_p
    kernel.UpdateResourceW.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ushort, ctypes.c_char_p, ctypes.c_uint]
    kernel.EndUpdateResourceW.argtypes = [ctypes.c_void_p, ctypes.c_int]
    data = icon.read_bytes()
    count = struct.unpack_from("<H", data, 4)[0]
    group = data[:6]
    handle = kernel.BeginUpdateResourceW(str(path), False)
    ok = bool(handle)
    for i in range(count):
        entry = data[6 + 16 * i:22 + 16 * i]
        size, start = struct.unpack_from("<II", entry, 8)
        group += entry[:12] + struct.pack("<H", i + 1)
        ok = ok and kernel.UpdateResourceW(handle, 3, i + 1, 0, data[start:start + size], size)  # RT_ICON
    ok = ok and kernel.UpdateResourceW(handle, 14, 1, 0, group, len(group))  # RT_GROUP_ICON
    if not (ok and kernel.EndUpdateResourceW(handle, False)):
        sys.exit(f"Não deu para pôr o ícone: erro {ctypes.get_last_error()}")


def runtime_folders() -> list[Path]:
    """Onde estão as DLLs do Swift e as do Visual C++."""
    folders = [Path(p) for p in os.environ["PATH"].split(";") if (Path(p) / "swiftCore.dll").exists()]
    vswhere = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
    studio = subprocess.run(
        [vswhere, "-latest", "-products", "*", "-property", "installationPath"], capture_output=True, text=True, check=True
    ).stdout.strip()
    # O último em ordem é o mais novo.
    return folders + [Path(p) for p in sorted(glob.glob(f"{studio}/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT"), reverse=True)]


def write_licenses(libraries: Path, target: Path) -> None:
    """Os avisos que as licenças pedem que acompanhem o programa."""
    text = [
        "O Sossego usa as bibliotecas abaixo. Os textos são os originais de cada uma.\n\n"
        "Também acompanham o programa as bibliotecas do Swift (https://swift.org, licença Apache 2.0 com exceção para "
        "programas compilados), as do Visual C++ e o Windows App SDK, da Microsoft, nos termos de redistribuição dela.\n",
        "Sossego\n\n" + (HERE.parent.parent / "LICENSE").read_text(encoding="utf-8"),
    ]
    for library in sorted(libraries.iterdir(), key=lambda p: p.name.lower()):
        for pattern in ("LICENSE*", "NOTICE*"):
            for file in sorted(library.glob(pattern)):
                text.append(f"{library.name}\n\n" + file.read_text(encoding="utf-8", errors="replace"))
    target.write_text(("\n" + "=" * 78 + "\n\n").join(text), encoding="utf-8-sig")


def main() -> None:
    build, libraries, target = map(Path, sys.argv[1:4])
    if target.exists():
        shutil.rmtree(target)
    target.mkdir(parents=True)
    folders = [build] + runtime_folders()

    program = target / "Sossego.exe"
    shutil.copyfile(build / "Sossego.exe", program)
    pending, seen = [program], {"sossego.exe"}
    # Esta o programa abre por conta própria, sem declarar.
    for extra in build.glob("Microsoft.WindowsAppRuntime.Bootstrap.dll"):
        shutil.copyfile(extra, target / extra.name)
        seen.add(extra.name.lower())
        pending.append(target / extra.name)
    while pending:
        for name in imports(pending.pop()):
            low = name.lower()
            if low in seen or low.startswith(("api-ms-", "ext-ms-")):
                continue
            seen.add(low)
            source = next((f / name for f in folders if (f / name).exists()), None)
            if source:
                shutil.copyfile(source, target / name)
                pending.append(target / name)
            elif not (SYSTEM / name).exists() or low.startswith(NOT_FROM_WINDOWS):
                sys.exit(f"Falta {name}")
    # Recursos dos pacotes e o índice de recursos do WinUI, quando existem.
    for item in [*build.glob("*.resources"), *build.glob("*.bundle"), *build.glob("*.pri")]:
        copy = shutil.copytree if item.is_dir() else shutil.copyfile
        copy(item, target / item.name)

    # A janela usa o ícone deste arquivo; o de dentro do programa serve aos atalhos.
    shutil.copyfile(HERE / "Sossego.ico", target / "Sossego.ico")
    write_licenses(libraries, target / "LICENCAS.txt")
    set_icon(program, HERE / "Sossego.ico")
    hide_console(program)
    for item in sorted(target.iterdir()):
        size = sum(f.stat().st_size for f in item.rglob("*")) if item.is_dir() else item.stat().st_size
        print(f"{size / 1e6:8.1f} MB  {item.name}")


if __name__ == "__main__":
    main()
