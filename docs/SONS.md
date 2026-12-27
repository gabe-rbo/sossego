# Origem dos sons

Todo som do Sossego foi composto e sintetizado para ele, em código, dentro de `Kits/ChimeKit`. Não há gravações,
amostras, arquivos MIDI, instrumentos virtuais nem bibliotecas de terceiros, então não há licença a acompanhar.

| O quê | Onde | Como é feito |
| --- | --- | --- |
| Efeitos (`Cue`) | `Effects.swift` | Ressonâncias curtas e ruído filtrado, com uma sala pequena |
| Sons curtos (`Voice`) | `Tone.swift` | Soma de senoides |
| Piano, violão, marimba, vibrafone, baixo e fundo | `Tones.swift` | Soma de parciais, com ataque e queda próprios |
| Músicas `felt`, `line` e `porch` | `Music.swift` | Acordes, ritmos e forma escritos para a suíte; a melodia nasce de um motivo sorteado |
| Reverberação | `Room.swift` | Rede de oito atrasos, técnica publicada e de uso livre |

Nenhuma música foi escrita a partir de outra. Como a melodia é sorteada, não dá para garantir que um trecho curto
nunca lembre algo que existe; os motivos têm de duas a quatro notas e mudam a cada poucos compassos.

Para gerar arquivos de audição:

```bash
AMOSTRAS=/uma/pasta scripts/jogos rules ChimeKit writeSamples
```
