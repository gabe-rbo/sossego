#!/bin/bash
# Instala o Sossego no Mac, ou troca a versão instalada pela mais nova.
#
#   curl -fsSL https://raw.githubusercontent.com/gabe-rbo/sossego/main/instalar.sh | bash
#
# Variáveis:
#   DESTINO=~/Applications   pasta de instalação; sem ela, /Applications. Vai depois do cano: | DESTINO=... bash
#   ORIGEM=...               de onde baixar Sossego-mac.zip e o .sha256; serve para testar
#
# O que chega pelo curl não recebe a marca de "baixado da internet". Por isso o macOS não faz a verificação da
# primeira abertura, e o aviso de desenvolvedor não identificado não aparece.
set -euo pipefail

falhar() { echo "Erro: $*" >&2; exit 1; }

instalar() {
    local destino="${DESTINO:-/Applications}"
    local origem="${ORIGEM:-https://github.com/gabe-rbo/sossego/releases/latest/download}"
    local app="$destino/Sossego.app"

    [ "$(uname -s)" = Darwin ] || falhar "este instalador é só para Mac."
    # Pelo sysctl, porque um Terminal em Rosetta diz que o processador é Intel.
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || falhar "o Sossego precisa de um Mac com Apple Silicon (M1 ou mais novo)."
    local versao; versao="$(sw_vers -productVersion)"
    [ "${versao%%.*}" -ge 26 ] || falhar "o Sossego precisa do macOS 26 ou mais novo. Este Mac tem o $versao."

    mkdir -p "$destino" 2>/dev/null || true
    [ -w "$destino" ] || falhar "sem permissão para escrever em $destino. Para instalar só para você, use:
  curl -fsSL https://raw.githubusercontent.com/gabe-rbo/sossego/main/instalar.sh | DESTINO=~/Applications bash"

    pasta="$(mktemp -d)"
    trap 'rm -rf "$pasta"' EXIT

    echo "Baixando o Sossego..."
    local arquivo
    for arquivo in Sossego-mac.zip Sossego-mac.zip.sha256; do
        curl -fsSL --retry 3 -o "$pasta/$arquivo" "$origem/$arquivo" && [ -s "$pasta/$arquivo" ] ||
            falhar "não deu para baixar $arquivo de $origem."
    done
    (cd "$pasta" && shasum -a 256 -c Sossego-mac.zip.sha256 >/dev/null 2>&1) || falhar "o arquivo baixado não confere. Tente de novo."

    ditto -x -k "$pasta/Sossego-mac.zip" "$pasta/novo" || falhar "não deu para abrir o arquivo baixado."
    [ -d "$pasta/novo/Sossego.app" ] || falhar "o arquivo baixado não contém o Sossego."
    codesign --verify --deep --strict "$pasta/novo/Sossego.app" 2>/dev/null || falhar "o app baixado está danificado."

    # Só depois de baixar: o app pode ter sido aberto nesse meio tempo.
    if [ -n "$(/usr/sbin/lsof -t "$app/Contents/MacOS/Sossego" 2>/dev/null)" ]; then
        falhar "o Sossego está aberto. Feche-o e tente de novo; as partidas estão salvas."
    fi

    # A versão antiga só sai depois que a nova está inteira na mesma pasta.
    local novo="$destino/.Sossego-novo.$$" antigo="$destino/.Sossego-antigo.$$"
    if ! ditto "$pasta/novo/Sossego.app" "$novo"; then
        rm -rf "$novo"
        falhar "não deu para copiar para $destino."
    fi
    if [ -e "$app" ]; then mv "$app" "$antigo"; fi
    if ! mv "$novo" "$app"; then
        if [ -e "$antigo" ]; then mv "$antigo" "$app"; fi
        rm -rf "$novo"
        falhar "não deu para concluir a troca. A versão anterior continua no lugar."
    fi
    rm -rf "$antigo"

    echo "Pronto: $app"
    echo "Para abrir, procure por Sossego no Spotlight (⌘ espaço)."
}

# Tudo em uma função: se a conexão cair no meio, nada é executado pela metade.
instalar
