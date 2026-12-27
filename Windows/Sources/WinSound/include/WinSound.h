#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Saída de som pelo XAudio2, que vem em todo Windows 10 e 11.
typedef struct WSEngine WSEngine;
typedef struct WSVoice WSVoice;

/// Nulo se o computador não tem saída de som.
WSEngine *ws_engine_create(void);
void ws_engine_destroy(WSEngine *engine);
int32_t ws_engine_start(WSEngine *engine);
/// Parado, o motor não gasta energia; o que faltava tocar espera.
void ws_engine_stop(WSEngine *engine);
void ws_engine_volume(WSEngine *engine, float volume);

/// Amostras de 32 bits, com os canais intercalados.
WSVoice *ws_voice_create(WSEngine *engine, float rate, int32_t channels);
/// Copia as amostras e as põe no fim da fila.
void ws_voice_queue(WSVoice *voice, const float *samples, int32_t frames);
/// Quantos trechos ainda faltam, contando o que está tocando.
int32_t ws_voice_queued(WSVoice *voice);
void ws_voice_clear(WSVoice *voice);

#ifdef __cplusplus
}
#endif
