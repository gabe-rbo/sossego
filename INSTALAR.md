# Instalar o Sossego

Depois de instalado, o app avisa quando há versão nova e se atualiza, se você quiser: veja
[Atualizações](docs/COMO-USAR.md#atualizações). As primeiras cópias, baixadas até 31 de dezembro de 2026, podem não ter esse
aviso: se não houver **Buscar atualizações** no app, instale de novo uma vez, por cima.

## No Mac

Precisa de um Mac com **Apple Silicon** (M1 ou mais novo) e **macOS 26** ou mais novo. O download tem cerca de 16 MB, e o app ocupa 61 MB.

O app não tem a verificação da Apple, chamada notarização, porque ela exige uma conta paga de desenvolvedor. Por isso o
macOS avisa na primeira vez que você abre. Escolha um dos dois jeitos.

### Jeito 1: uma linha no Terminal

Abra o **Terminal** (procure por ele no Spotlight, ⌘ espaço), cole esta linha e aperte Return:

```bash
curl -fsSL https://raw.githubusercontent.com/gabe-rbo/sossego/main/instalar.sh | bash
```

O [instalador](instalar.sh) confere se o Mac serve e se o arquivo chegou inteiro, e põe o app na pasta Aplicativos. As
partidas ficam se você rodar a mesma linha de novo.

Se a sua conta não for de administrador, instale só para você:

```bash
curl -fsSL https://raw.githubusercontent.com/gabe-rbo/sossego/main/instalar.sh | DESTINO=~/Applications bash
```

**Bom saber:** o que chega por esse caminho não passa pela verificação que o macOS faz na primeira abertura, e por isso
nenhum aviso aparece. Você está confiando neste repositório. Se preferir que o macOS pergunte, use o jeito 2.

### Jeito 2: pelo navegador

1. Baixe **Sossego-mac.zip** na [última versão](https://github.com/gabe-rbo/sossego/releases/latest) e abra o arquivo.
2. Arraste o **Sossego** para a pasta **Aplicativos**.
3. Abra o Sossego. O macOS vai dizer que não pôde verificá-lo. Feche o aviso, **sem mover para o Lixo**.
4. Vá ao menu Apple > **Ajustes do Sistema** > **Privacidade e Segurança** e desça até **Segurança**.
5. Ao lado da mensagem sobre o Sossego, clique em **Abrir Mesmo Assim**. O botão aparece por cerca de uma hora depois da
   tentativa do passo 3.
6. Digite a senha do Mac e confirme.

É só na primeira vez. A Apple explica os mesmos passos em
[Abrir um app de um desenvolvedor não identificado](https://support.apple.com/pt-br/guide/mac-help/mh40616/mac).

### Se algo der errado

- **O botão "Abrir Mesmo Assim" não aparece:** tente abrir o app de novo e volte aos Ajustes.
- **O Mac é da escola ou da empresa:** quem administra pode ter bloqueado apps de fora da App Store.
- **As salas não encontram ninguém:** em Ajustes do Sistema > Privacidade e Segurança > **Rede Local**, ligue o Sossego.

### Desinstalar

Arraste o app para o Lixo. Para apagar também as partidas salvas, no Finder use **Ir > Ir para a Pasta…** e apague
`~/Library/Application Support/Sossego`.

## No Windows

Precisa do **Windows 11** em um PC com processador Intel ou AMD de 64 bits. O download tem cerca de 90 MB e não pede senha de
administrador.

Antes, abra **Segurança do Windows** > **Controle de aplicativos e do navegador** e veja se o **Controle Inteligente de
Aplicativos** está ligado. Se estiver, ele deve bloquear o Sossego: veja [Se algo der errado](#se-algo-der-errado-1).

1. Baixe **Sossego-windows-instalador.exe** na [última versão](https://github.com/gabe-rbo/sossego/releases/latest) e abra.
2. O programa não tem assinatura digital, que é paga. Por isso o Windows pode avisar que protegeu o computador. Se você confia
   neste repositório, clique em **Mais informações** e em **Executar assim mesmo**.
3. Avance até o fim. O Sossego fica no menu Iniciar e, se você quiser, na área de trabalho.

Se você instalar de novo por cima, as partidas ficam.

### Se algo der errado

- **O Windows bloqueia e não oferece "Executar assim mesmo":** deve ser o
  [Controle Inteligente de Aplicativos](https://support.microsoft.com/pt-BR/Windows/Security/threat-malware-protection/smart-app-control-frequently-asked-questions),
  que vem ligado em alguns PCs e não abre exceção para um programa só. Com ele ligado, o Sossego não abre. Desligá-lo tira essa
  proteção de todos os programas, não só deste: leia a página da Microsoft antes de decidir.
- **O PC é da escola ou da empresa:** quem administra pode ter bloqueado programas de fora.
- **As salas não encontram ninguém:** ao abrir uma sala, o Windows pode perguntar se o Sossego pode usar a rede. Permita só em
  **redes privadas**, em casa. Se você recusou, procure **Permitir um aplicativo pelo Firewall do Windows** no menu Iniciar,
  clique em **Alterar configurações** e marque o Sossego em **Privada**. O Wi-Fi de casa também precisa estar como **Rede
  privada**, em Configurações > Rede e Internet > Propriedades. Não mude isso em redes públicas.

### O que ainda não foi testado

Os 85 jogos foram abertos, e o instalador foi provado, em uma máquina de testes com Windows Server 2025, não em um PC com
Windows 11. Ninguém ouviu ainda os sons e as músicas no Windows, nem jogou em sala entre um Mac e um PC. O leitor de tela ainda
não descreve os tabuleiros nesta versão.

### Desinstalar

Em Configurações > Aplicativos > Aplicativos instalados, procure o Sossego e escolha **Desinstalar**. Para
apagar também as partidas salvas, apague a pasta `%LOCALAPPDATA%\Sossego`.

## Compilar

Com o Xcode 26 ou mais novo instalado:

```bash
git clone https://github.com/gabe-rbo/sossego.git
```

```bash
cd sossego && scripts/jogos run
```

Um app compilado no próprio Mac abre sem aviso.
