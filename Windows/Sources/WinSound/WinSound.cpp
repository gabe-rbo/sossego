#ifdef _WIN32
#include "WinSound.h"
#include <windows.h>
#include <xaudio2.h>
#include <algorithm>
#include <memory>
#include <vector>
#pragma comment(lib, "xaudio2.lib")

struct WSVoice : IXAudio2VoiceCallback {
    IXAudio2SourceVoice *source = nullptr;
    int32_t channels = 1;

    // O XAudio2 não copia as amostras: cada trecho é solto quando termina.
    void STDMETHODCALLTYPE OnBufferEnd(void *samples) noexcept override { delete[] static_cast<float *>(samples); }
    void STDMETHODCALLTYPE OnBufferStart(void *) noexcept override {}
    void STDMETHODCALLTYPE OnLoopEnd(void *) noexcept override {}
    void STDMETHODCALLTYPE OnStreamEnd() noexcept override {}
    void STDMETHODCALLTYPE OnVoiceError(void *, HRESULT) noexcept override {}
    void STDMETHODCALLTYPE OnVoiceProcessingPassStart(UINT32) noexcept override {}
    void STDMETHODCALLTYPE OnVoiceProcessingPassEnd() noexcept override {}
};

struct WSEngine {
    IXAudio2 *audio = nullptr;
    IXAudio2MasteringVoice *output = nullptr;
    std::vector<std::unique_ptr<WSVoice>> voices;
};

WSEngine *ws_engine_create(void) {
    auto engine = std::make_unique<WSEngine>();
    if (FAILED(XAudio2Create(&engine->audio, 0, XAUDIO2_DEFAULT_PROCESSOR))) return nullptr;
    if (FAILED(engine->audio->CreateMasteringVoice(&engine->output))) {
        engine->audio->Release();
        return nullptr;
    }
    return engine.release();
}

void ws_engine_destroy(WSEngine *engine) {
    if (!engine) return;
    // Destruir uma voz devolve os trechos dela antes de voltar.
    for (auto &voice : engine->voices) {
        voice->source->Stop();
        voice->source->FlushSourceBuffers();
        voice->source->DestroyVoice();
    }
    engine->output->DestroyVoice();
    engine->audio->Release();
    delete engine;
}

int32_t ws_engine_start(WSEngine *engine) { return SUCCEEDED(engine->audio->StartEngine()); }
void ws_engine_stop(WSEngine *engine) { engine->audio->StopEngine(); }
void ws_engine_volume(WSEngine *engine, float volume) { engine->output->SetVolume(volume); }

WSVoice *ws_voice_create(WSEngine *engine, float rate, int32_t channels) {
    auto voice = std::make_unique<WSVoice>();
    voice->channels = channels;
    WAVEFORMATEX format = {};
    format.wFormatTag = WAVE_FORMAT_IEEE_FLOAT;
    format.nChannels = static_cast<WORD>(channels);
    format.nSamplesPerSec = static_cast<DWORD>(rate);
    format.wBitsPerSample = 32;
    format.nBlockAlign = static_cast<WORD>(channels * sizeof(float));
    format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;
    if (FAILED(engine->audio->CreateSourceVoice(&voice->source, &format, 0, XAUDIO2_DEFAULT_FREQ_RATIO, voice.get()))) return nullptr;
    voice->source->Start();
    engine->voices.push_back(std::move(voice));
    return engine->voices.back().get();
}

void ws_voice_queue(WSVoice *voice, const float *samples, int32_t frames) {
    const size_t count = static_cast<size_t>(frames) * voice->channels;
    if (count == 0) return;
    float *copy = new float[count];
    std::copy(samples, samples + count, copy);
    XAUDIO2_BUFFER buffer = {};
    buffer.AudioBytes = static_cast<UINT32>(count * sizeof(float));
    buffer.pAudioData = reinterpret_cast<const BYTE *>(copy);
    buffer.pContext = copy;
    if (FAILED(voice->source->SubmitSourceBuffer(&buffer))) delete[] copy;
}

int32_t ws_voice_queued(WSVoice *voice) {
    XAUDIO2_VOICE_STATE state;
    voice->source->GetState(&state, XAUDIO2_VOICE_NOSAMPLESPLAYED);
    return static_cast<int32_t>(state.BuffersQueued);
}

void ws_voice_clear(WSVoice *voice) {
    voice->source->Stop();
    voice->source->FlushSourceBuffers();
    voice->source->Start();
}
#endif
