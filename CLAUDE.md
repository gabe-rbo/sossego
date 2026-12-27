# Sossego

Suíte de jogos nativa para Mac. Leia `docs/COMO-ADICIONAR-UM-JOGO.md` antes de criar ou mudar um jogo.

- Compile e teste só com `scripts/jogos`, nunca com `swift build` direto.
- Um jogo mexe apenas em `Games/<Nome>/`. Mudar `Sources/` afeta todos: faça isso separado e rode tudo.
- Correção matemática vem antes de compatibilidade: mudou a regra, aumente `rulesVersion`.
- Identificadores em inglês; textos, comentários e documentos em português do Brasil.
- Todo defeito encontrado é corrigido assim que aparece, mesmo pequeno, contornável ou sem efeito na partida.
  Se ele estiver em arquivos de outro trabalho, avise quem cuida deles.
- Escreva do zero. Se reutilizar código ou arte de terceiros, confira a licença e mantenha o aviso dela.
- Modelos: Opus para solucionadores, geradores e adversários; Sonnet para jogos comuns e telas; Haiku para
  tarefas mecânicas.
- Vários trabalhos dividem esta pasta e o ramo `main`. Cada um grava só os caminhos do próprio jogo e
  do kit que criou: `git add Games/<Nome> Kits/<Nome>Kit` e depois `git commit -m "..." -- <os mesmos caminhos>`. Nunca `git add -A`, `git stash`,
  `git reset --hard` nem troca de ramo.
