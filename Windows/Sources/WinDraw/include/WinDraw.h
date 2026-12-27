#ifndef WINDRAW_H
#define WINDRAW_H

#include <stdint.h>

// Desenho com Direct2D e texto com DirectWrite, para o Swift chamar como C. Fora do Windows não há nada aqui.
#ifdef _WIN32
#ifdef __cplusplus
extern "C" {
#endif

typedef struct WDSurface WDSurface;
typedef struct WDShape WDShape;
typedef struct WDPicture WDPicture;

typedef struct { float a, b, c, d, tx, ty; } WDMatrix;
typedef struct { float red, green, blue, alpha, location; } WDStop;
typedef struct {
    float width, miterLimit, dashPhase;
    int32_t cap, join; // 0 reto, 1 redondo, 2 quadrado; 0 ponta, 1 redonda, 2 chanfrada
    const float *_Nullable dash;
    int32_t dashCount;
} WDStroke;
typedef struct {
    const uint16_t *_Nonnull text;
    int32_t length;
    float size;
    int32_t weight, design, isItalic, isUnderlined, isStruck; // design: 0 comum, 1 serifa, 2 arredondada, 3 largura fixa
} WDText;

/// Põe a janela da thread no meio da tela, com `width` por `height` pontos ou menos, se não couber, e não a deixa
/// ficar menor que o mínimo. Devolve zero se não achou a janela.
int32_t wd_window_fit(int32_t width, int32_t height, int32_t minimumWidth, int32_t minimumHeight);

/// `source` é o IUnknown de um SurfaceImageSource de `width` por `height` pixels. Devolve nulo se o vídeo não abriu.
WDSurface *_Nullable wd_surface_create(void *_Nonnull source, int32_t width, int32_t height);
void wd_surface_destroy(WDSurface *_Nonnull surface);
/// Zero deu certo. Outro valor é o HRESULT; `wd_is_device_lost` diz se basta criar a superfície outra vez.
int32_t wd_begin(WDSurface *_Nonnull surface, float scale);
int32_t wd_end(WDSurface *_Nonnull surface);
int32_t wd_is_device_lost(int32_t result);

// Contornos. `verbs`: 0 mover, 1 reta, 2 curva de um controle, 3 curva de dois, 4 fechar.
WDShape *_Nullable wd_shape_create(const uint8_t *_Nonnull verbs, int32_t verbCount, const float *_Nonnull points, int32_t isEvenOdd);
WDShape *_Nullable wd_shape_stroked(WDShape *_Nonnull shape, const WDStroke *_Nonnull stroke);
WDShape *_Nullable wd_shape_union(WDShape *_Nonnull a, WDShape *_Nonnull b);
void wd_shape_destroy(WDShape *_Nonnull shape);

void wd_set_transform(WDSurface *_Nonnull surface, WDMatrix matrix);
void wd_push_clip(WDSurface *_Nonnull surface, WDShape *_Nonnull shape, WDMatrix matrix);
void wd_pop_clip(WDSurface *_Nonnull surface);
/// Uma camada à parte. `blend`: 0 por cima, 1 só onde já há algo, 2 apaga o que já há.
void wd_push_layer(WDSurface *_Nonnull surface);
void wd_pop_layer(WDSurface *_Nonnull surface, float opacity, int32_t blend);

/// Uma imagem guardada, em pixels. O que se desenha entre as duas primeiras chamadas vai para ela. `begin` devolve 0 se
/// não deu, e então não se chama `end`.
int32_t wd_begin_picture(WDSurface *_Nonnull surface, int32_t width, int32_t height, float scale);
WDPicture *_Nullable wd_end_picture(WDSurface *_Nonnull surface);
/// 0 se a placa de vídeo em que a imagem estava não existe mais.
int32_t wd_picture_is_current(WDPicture *_Nonnull picture);
void wd_picture_destroy(WDPicture *_Nonnull picture);
void wd_draw_picture(WDSurface *_Nonnull surface, WDPicture *_Nonnull picture, float x, float y, float width, float height, float opacity);

void wd_paint_solid(WDSurface *_Nonnull surface, WDStop color, float opacity);
void wd_paint_linear(WDSurface *_Nonnull surface, const WDStop *_Nonnull stops, int32_t count, float x0, float y0, float x1, float y1, float opacity);
void wd_paint_radial(WDSurface *_Nonnull surface, const WDStop *_Nonnull stops, int32_t count, float x, float y, float radius, float opacity);

/// Com `smooth` zero, a beirada não é suavizada.
void wd_fill(WDSurface *_Nonnull surface, WDShape *_Nonnull shape, int32_t smooth);
void wd_stroke(WDSurface *_Nonnull surface, WDShape *_Nonnull shape, const WDStroke *_Nonnull stroke);
void wd_text(WDSurface *_Nonnull surface, const WDText *_Nonnull text, float x, float y, float width);
void wd_measure(const WDText *_Nonnull text, float width, float *_Nonnull outWidth, float *_Nonnull outHeight);

/// Põe um texto na área de transferência.
void wd_copy_text(const uint16_t *_Nullable text, int32_t length);

#ifdef __cplusplus
}
#endif
#endif
#endif
