#include "WinDraw.h"

#ifdef _WIN32
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <commctrl.h>
#include <d2d1_1.h>
#include <d2d1_1helper.h>
#include <d3d11.h>
#include <dwrite.h>
#include <dxgi.h>
#include <wrl/client.h>
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

using Microsoft::WRL::ComPtr;

// Do microsoft.ui.xaml.media.dxinterop.h, do Windows App SDK. O identificador é diferente do da versão antiga do Windows.
struct __declspec(uuid("cb833102-d5d1-448b-a31a-52a9509f24e6")) __declspec(novtable) SurfaceSourceWithD2D : public IUnknown {
    virtual HRESULT STDMETHODCALLTYPE SetDevice(IUnknown *device) = 0;
    virtual HRESULT STDMETHODCALLTYPE BeginDraw(const RECT& updateRect, REFIID iid, void **updateObject, POINT *offset) = 0;
    virtual HRESULT STDMETHODCALLTYPE EndDraw() = 0;
    virtual HRESULT STDMETHODCALLTYPE SuspendDraw() = 0;
    virtual HRESULT STDMETHODCALLTYPE ResumeDraw() = 0;
};

namespace {

// Uma placa de vídeo para o app inteiro. Se ela some (driver atualizado, notebook acordando), é aberta de novo.
struct Shared {
    ComPtr<ID2D1Factory1> factory;
    ComPtr<IDWriteFactory> write;
    ComPtr<ID3D11Device> d3d;
    ComPtr<ID2D1Device> device;

    bool factories() {
        if (!factory && FAILED(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, IID_PPV_ARGS(factory.GetAddressOf())))) return false;
        if (!write && FAILED(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
                                                 reinterpret_cast<IUnknown **>(write.GetAddressOf())))) return false;
        return true;
    }

    bool open() {
        if (!factories()) return false;
        if (d3d && SUCCEEDED(d3d->GetDeviceRemovedReason())) return true;
        d3d.Reset();
        device.Reset();
        // Sem placa de vídeo, o próprio Windows desenha com o processador.
        for (D3D_DRIVER_TYPE type : {D3D_DRIVER_TYPE_HARDWARE, D3D_DRIVER_TYPE_WARP}) {
            if (SUCCEEDED(D3D11CreateDevice(nullptr, type, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0,
                                            D3D11_SDK_VERSION, d3d.ReleaseAndGetAddressOf(), nullptr, nullptr))) break;
        }
        ComPtr<IDXGIDevice> dxgi;
        return d3d && SUCCEEDED(d3d.As(&dxgi)) && SUCCEEDED(factory->CreateDevice(dxgi.Get(), device.GetAddressOf()));
    }
};

Shared &shared() {
    static Shared value;
    return value;
}

D2D1_MATRIX_3X2_F matrix(WDMatrix m) { return D2D1::Matrix3x2F(m.a, m.b, m.c, m.d, m.tx, m.ty); }
D2D1_COLOR_F color(const WDStop &s) { return D2D1::ColorF(s.red, s.green, s.blue, s.alpha); }

ComPtr<ID2D1StrokeStyle> strokeStyle(const WDStroke &stroke) {
    const D2D1_CAP_STYLE cap = stroke.cap == 1 ? D2D1_CAP_STYLE_ROUND : stroke.cap == 2 ? D2D1_CAP_STYLE_SQUARE : D2D1_CAP_STYLE_FLAT;
    const D2D1_LINE_JOIN join = stroke.join == 1 ? D2D1_LINE_JOIN_ROUND : stroke.join == 2 ? D2D1_LINE_JOIN_BEVEL : D2D1_LINE_JOIN_MITER_OR_BEVEL;
    // O Direct2D conta o tracejado em larguras do traço; o SwiftUI, em pontos. Uma lista ímpar se repete.
    std::vector<float> dash;
    if (stroke.width > 0) {
        for (int turn = 0; turn < (stroke.dashCount % 2 ? 2 : 1); turn++)
            for (int i = 0; i < stroke.dashCount; i++) dash.push_back(stroke.dash[i] / stroke.width);
    }
    ComPtr<ID2D1StrokeStyle> style;
    shared().factory->CreateStrokeStyle(
        D2D1::StrokeStyleProperties(cap, cap, cap, join, stroke.miterLimit,
                                    dash.empty() ? D2D1_DASH_STYLE_SOLID : D2D1_DASH_STYLE_CUSTOM,
                                    stroke.width > 0 ? stroke.dashPhase / stroke.width : 0),
        dash.empty() ? nullptr : dash.data(), static_cast<UINT32>(dash.size()), style.GetAddressOf());
    return style;
}

ComPtr<IDWriteTextLayout> textLayout(const WDText &text, float width) {
    if (!shared().factories()) return nullptr;
    // Fontes que vêm em todo Windows 10 e 11. Não há uma arredondada no Windows 10, então ela usa a comum.
    static const wchar_t *families[] = {L"Segoe UI", L"Georgia", L"Segoe UI", L"Consolas", L"Segoe UI Emoji"};
    ComPtr<IDWriteTextFormat> format;
    ComPtr<IDWriteTextLayout> layout;
    if (FAILED(shared().write->CreateTextFormat(
            families[std::clamp(text.design, 0, 4)], nullptr, static_cast<DWRITE_FONT_WEIGHT>(text.weight),
            text.isItalic ? DWRITE_FONT_STYLE_ITALIC : DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL,
            std::max(text.size, 0.1f), L"pt-BR", format.GetAddressOf()))) return nullptr;
    shared().write->CreateTextLayout(reinterpret_cast<const wchar_t *>(text.text), static_cast<UINT32>(text.length), format.Get(),
                                     std::isfinite(width) && width > 0 ? width : 100000.0f, 100000.0f, layout.GetAddressOf());
    if (layout && text.isStruck) layout->SetStrikethrough(TRUE, {0, static_cast<UINT32>(text.length)});
    if (layout && text.isUnderlined) layout->SetUnderline(TRUE, {0, static_cast<UINT32>(text.length)});
    return layout;
}

} // namespace

struct WDShape {
    ComPtr<ID2D1Geometry> geometry;
};

struct WDSurface {
    ComPtr<SurfaceSourceWithD2D> source;
    ComPtr<ID2D1DeviceContext> context;
    ComPtr<ID2D1Brush> brush;
    int32_t width, height;
    float scale = 1;
    D2D1_MATRIX_3X2_F base = D2D1::Matrix3x2F::Identity();
    D2D1_MATRIX_3X2_F current = D2D1::Matrix3x2F::Identity();

    /// O que estava em uso antes de se passar a desenhar em uma imagem à parte.
    struct Layer {
        ComPtr<ID2D1DeviceContext> context;
        D2D1_MATRIX_3X2_F base, current;
        int32_t width, height;
        float scale;
        ComPtr<ID2D1Bitmap1> bitmap;
    };
    std::vector<Layer> layers;

    void apply() { context->SetTransform(current * base); }
};

WDSurface *wd_surface_create(void *source, int32_t width, int32_t height) {
    if (!shared().open()) return nullptr;
    auto surface = new WDSurface();
    surface->width = width;
    surface->height = height;
    if (FAILED(static_cast<IUnknown *>(source)->QueryInterface(__uuidof(SurfaceSourceWithD2D),
                                                              reinterpret_cast<void **>(surface->source.GetAddressOf())))
        || FAILED(surface->source->SetDevice(shared().device.Get()))) {
        delete surface;
        return nullptr;
    }
    return surface;
}

void wd_surface_destroy(WDSurface *surface) { delete surface; }

int32_t wd_is_device_lost(int32_t result) {
    return result == DXGI_ERROR_DEVICE_REMOVED || result == DXGI_ERROR_DEVICE_RESET || result == D2DERR_RECREATE_TARGET;
}

int32_t wd_begin(WDSurface *surface, float scale) {
    RECT all = {0, 0, surface->width, surface->height};
    POINT offset = {};
    HRESULT result = surface->source->BeginDraw(all, __uuidof(ID2D1DeviceContext),
                                                reinterpret_cast<void **>(surface->context.ReleaseAndGetAddressOf()), &offset);
    if (FAILED(result)) return result;
    surface->scale = scale;
    surface->layers.clear();
    surface->context->SetDpi(96, 96);
    surface->context->SetUnitMode(D2D1_UNIT_MODE_DIPS);
    // Fundo transparente não aceita o contorno colorido do ClearType.
    surface->context->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    // O Windows pode entregar um pedaço de uma imagem maior, então só se limpa o que é nosso.
    surface->context->SetTransform(D2D1::Matrix3x2F::Identity());
    surface->context->PushAxisAlignedClip(
        D2D1::RectF(static_cast<float>(offset.x), static_cast<float>(offset.y),
                    static_cast<float>(offset.x + surface->width), static_cast<float>(offset.y + surface->height)),
        D2D1_ANTIALIAS_MODE_ALIASED);
    surface->context->Clear(D2D1::ColorF(0, 0, 0, 0));
    surface->base = D2D1::Matrix3x2F::Scale(scale, scale)
        * D2D1::Matrix3x2F::Translation(static_cast<float>(offset.x), static_cast<float>(offset.y));
    surface->current = D2D1::Matrix3x2F::Identity();
    surface->apply();
    return 0;
}

int32_t wd_end(WDSurface *surface) {
    surface->context->PopAxisAlignedClip();
    surface->brush.Reset();
    surface->context.Reset();
    return surface->source->EndDraw();
}

// MARK: Contornos

WDShape *wd_shape_create(const uint8_t *verbs, int32_t verbCount, const float *points, int32_t isEvenOdd) {
    if (!shared().factories()) return nullptr;
    ComPtr<ID2D1PathGeometry> path;
    ComPtr<ID2D1GeometrySink> sink;
    if (FAILED(shared().factory->CreatePathGeometry(path.GetAddressOf())) || FAILED(path->Open(sink.GetAddressOf()))) return nullptr;
    sink->SetFillMode(isEvenOdd ? D2D1_FILL_MODE_ALTERNATE : D2D1_FILL_MODE_WINDING);
    bool isOpen = false;
    auto point = [&]() {
        D2D1_POINT_2F p = D2D1::Point2F(points[0], points[1]);
        points += 2;
        return p;
    };
    for (int i = 0; i < verbCount; i++) {
        switch (verbs[i]) {
        case 0:
            if (isOpen) sink->EndFigure(D2D1_FIGURE_END_OPEN);
            sink->BeginFigure(point(), D2D1_FIGURE_BEGIN_FILLED);
            isOpen = true;
            break;
        case 1: sink->AddLine(point()); break;
        case 2: {
            D2D1_QUADRATIC_BEZIER_SEGMENT curve;
            curve.point1 = point();
            curve.point2 = point();
            sink->AddQuadraticBezier(curve);
            break;
        }
        case 3: {
            D2D1_BEZIER_SEGMENT curve;
            curve.point1 = point();
            curve.point2 = point();
            curve.point3 = point();
            sink->AddBezier(curve);
            break;
        }
        default:
            if (isOpen) sink->EndFigure(D2D1_FIGURE_END_CLOSED);
            isOpen = false;
        }
    }
    if (isOpen) sink->EndFigure(D2D1_FIGURE_END_OPEN);
    if (FAILED(sink->Close())) return nullptr;
    auto shape = new WDShape();
    shape->geometry = path;
    return shape;
}

template <typename Build> static WDShape *derived(Build build) {
    ComPtr<ID2D1PathGeometry> path;
    ComPtr<ID2D1GeometrySink> sink;
    if (FAILED(shared().factory->CreatePathGeometry(path.GetAddressOf())) || FAILED(path->Open(sink.GetAddressOf()))) return nullptr;
    sink->SetFillMode(D2D1_FILL_MODE_WINDING);
    const HRESULT built = build(sink.Get());
    if (FAILED(sink->Close()) || FAILED(built)) return nullptr;
    auto shape = new WDShape();
    shape->geometry = path;
    return shape;
}

WDShape *wd_shape_stroked(WDShape *shape, const WDStroke *stroke) {
    auto style = strokeStyle(*stroke);
    return derived([&](ID2D1GeometrySink *sink) { return shape->geometry->Widen(stroke->width, style.Get(), nullptr, 0.05f, sink); });
}

WDShape *wd_shape_union(WDShape *a, WDShape *b) {
    return derived([&](ID2D1GeometrySink *sink) {
        return a->geometry->CombineWithGeometry(b->geometry.Get(), D2D1_COMBINE_MODE_UNION, nullptr, 0.05f, sink);
    });
}

void wd_shape_destroy(WDShape *shape) { delete shape; }

// MARK: Estado

void wd_set_transform(WDSurface *surface, WDMatrix m) {
    surface->current = matrix(m);
    surface->apply();
}

void wd_push_clip(WDSurface *surface, WDShape *shape, WDMatrix m) {
    // O recorte fica preso à posição de quando foi criado.
    surface->context->SetTransform(matrix(m) * surface->base);
    surface->context->PushLayer(D2D1::LayerParameters1(D2D1::InfiniteRect(), shape->geometry.Get()), nullptr);
    surface->apply();
}

void wd_pop_clip(WDSurface *surface) { surface->context->PopLayer(); }

// Uma imagem à parte tem o seu próprio contexto: os recortes do outro não valem nela.
static bool pushTarget(WDSurface *surface, int32_t width, int32_t height, float scale) {
    WDSurface::Layer layer = {surface->context, surface->base, surface->current, surface->width, surface->height, surface->scale, nullptr};
    ComPtr<ID2D1DeviceContext> context;
    if (SUCCEEDED(shared().device->CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, context.GetAddressOf()))) {
        context->CreateBitmap(
            D2D1::SizeU(width, height), nullptr, 0,
            D2D1::BitmapProperties1(D2D1_BITMAP_OPTIONS_TARGET, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED)),
            layer.bitmap.GetAddressOf());
    }
    surface->layers.push_back(layer);
    if (!layer.bitmap) return false;
    context->SetTarget(layer.bitmap.Get());
    context->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    context->BeginDraw();
    context->Clear(D2D1::ColorF(0, 0, 0, 0));
    surface->context = context;
    surface->width = width;
    surface->height = height;
    surface->scale = scale;
    surface->base = D2D1::Matrix3x2F::Scale(scale, scale);
    surface->apply();
    return true;
}

/// Volta ao que se desenhava antes. A imagem vem vazia se algo falhou.
static WDSurface::Layer popTarget(WDSurface *surface) {
    WDSurface::Layer layer = surface->layers.back();
    surface->layers.pop_back();
    if (!layer.bitmap) return layer;
    if (FAILED(surface->context->EndDraw())) layer.bitmap.Reset();
    surface->context = layer.context;
    surface->width = layer.width;
    surface->height = layer.height;
    surface->scale = layer.scale;
    surface->base = layer.base;
    surface->current = layer.current;
    surface->apply();
    return layer;
}

void wd_push_layer(WDSurface *surface) { pushTarget(surface, surface->width, surface->height, surface->scale); }

void wd_pop_layer(WDSurface *surface, float opacity, int32_t blend) {
    const WDSurface::Layer layer = popTarget(surface);
    if (!layer.bitmap) return;
    // A camada já está em pixels: volta para o lugar dela sem escala.
    const D2D1_POINT_2F origin = D2D1::Point2F(layer.base._31, layer.base._32);
    surface->context->SetTransform(D2D1::Matrix3x2F::Translation(origin.x, origin.y));
    if (blend == 0) {
        surface->context->DrawBitmap(layer.bitmap.Get(), nullptr, opacity, D2D1_INTERPOLATION_MODE_NEAREST_NEIGHBOR);
    } else {
        surface->context->DrawImage(layer.bitmap.Get(), D2D1_INTERPOLATION_MODE_NEAREST_NEIGHBOR,
                                    blend == 1 ? D2D1_COMPOSITE_MODE_DESTINATION_IN : D2D1_COMPOSITE_MODE_DESTINATION_OUT);
    }
    surface->apply();
}

// MARK: Imagens guardadas

struct WDPicture {
    ComPtr<ID2D1Bitmap1> bitmap;
    ComPtr<ID2D1Device> device;
};

int32_t wd_begin_picture(WDSurface *surface, int32_t width, int32_t height, float scale) {
    if (!pushTarget(surface, width, height, scale)) {
        popTarget(surface);
        return 0;
    }
    return 1;
}

WDPicture *wd_end_picture(WDSurface *surface) {
    const WDSurface::Layer layer = popTarget(surface);
    return layer.bitmap ? new WDPicture{layer.bitmap, shared().device} : nullptr;
}

int32_t wd_picture_is_current(WDPicture *picture) { return picture->device == shared().device ? 1 : 0; }
void wd_picture_destroy(WDPicture *picture) { delete picture; }

void wd_draw_picture(WDSurface *surface, WDPicture *picture, float x, float y, float width, float height, float opacity) {
    surface->context->DrawBitmap(picture->bitmap.Get(), D2D1::RectF(x, y, x + width, y + height), opacity,
                                 D2D1_INTERPOLATION_MODE_LINEAR);
}

// MARK: Tinta

void wd_paint_solid(WDSurface *surface, WDStop stop, float opacity) {
    ComPtr<ID2D1SolidColorBrush> solid;
    if (surface->brush && SUCCEEDED(surface->brush.As(&solid))) {
        solid->SetColor(color(stop));
        solid->SetOpacity(opacity);
        return;
    }
    surface->context->CreateSolidColorBrush(color(stop), solid.GetAddressOf());
    if (solid) solid->SetOpacity(opacity);
    surface->brush = solid;
}

static ComPtr<ID2D1GradientStopCollection> collection(WDSurface *surface, const WDStop *stops, int32_t count) {
    std::vector<D2D1_GRADIENT_STOP> list;
    for (int i = 0; i < count; i++) list.push_back({stops[i].location, color(stops[i])});
    ComPtr<ID2D1GradientStopCollection> result;
    static_cast<ID2D1RenderTarget *>(surface->context.Get())->CreateGradientStopCollection(
        list.data(), static_cast<UINT32>(list.size()), result.GetAddressOf());
    return result;
}

void wd_paint_linear(WDSurface *surface, const WDStop *stops, int32_t count, float x0, float y0, float x1, float y1, float opacity) {
    auto list = collection(surface, stops, count);
    ComPtr<ID2D1LinearGradientBrush> brush;
    if (list) surface->context->CreateLinearGradientBrush(
        D2D1::LinearGradientBrushProperties(D2D1::Point2F(x0, y0), D2D1::Point2F(x1, y1)), list.Get(), brush.GetAddressOf());
    if (brush) brush->SetOpacity(opacity);
    surface->brush = brush;
}

void wd_paint_radial(WDSurface *surface, const WDStop *stops, int32_t count, float x, float y, float radius, float opacity) {
    auto list = collection(surface, stops, count);
    ComPtr<ID2D1RadialGradientBrush> brush;
    if (list) surface->context->CreateRadialGradientBrush(
        D2D1::RadialGradientBrushProperties(D2D1::Point2F(x, y), D2D1::Point2F(0, 0), radius, radius), list.Get(), brush.GetAddressOf());
    if (brush) brush->SetOpacity(opacity);
    surface->brush = brush;
}

// MARK: Desenhar

void wd_fill(WDSurface *surface, WDShape *shape, int32_t smooth) {
    if (!surface->brush) return;
    if (!smooth) surface->context->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
    surface->context->FillGeometry(shape->geometry.Get(), surface->brush.Get());
    if (!smooth) surface->context->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
}

void wd_stroke(WDSurface *surface, WDShape *shape, const WDStroke *stroke) {
    if (!surface->brush) return;
    auto style = strokeStyle(*stroke);
    surface->context->DrawGeometry(shape->geometry.Get(), surface->brush.Get(), stroke->width, style.Get());
}

void wd_text(WDSurface *surface, const WDText *text, float x, float y, float width) {
    auto layout = textLayout(*text, width);
    if (layout && surface->brush)
        surface->context->DrawTextLayout(D2D1::Point2F(x, y), layout.Get(), surface->brush.Get(),
            // Os ícones tirados da fonte de emoji saem em uma cor só.
            text->design == 4 ? D2D1_DRAW_TEXT_OPTIONS_NONE : D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT);
}

void wd_measure(const WDText *text, float width, float *outWidth, float *outHeight) {
    *outWidth = 0;
    *outHeight = 0;
    auto layout = textLayout(*text, width);
    DWRITE_TEXT_METRICS metrics;
    if (!layout || FAILED(layout->GetMetrics(&metrics))) return;
    *outWidth = std::ceil(metrics.widthIncludingTrailingWhitespace);
    *outHeight = std::ceil(metrics.height);
}

void wd_copy_text(const uint16_t *text, int32_t length) {
    if (!text || length <= 0 || !OpenClipboard(nullptr)) return;
    EmptyClipboard();
    if (HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, (static_cast<size_t>(length) + 1) * sizeof(wchar_t))) {
        if (auto place = static_cast<wchar_t *>(GlobalLock(memory))) {
            std::copy(text, text + length, place);
            place[length] = 0;
            GlobalUnlock(memory);
        }
        // Dado certo, a memória passa a ser do sistema.
        if (!SetClipboardData(CF_UNICODETEXT, memory)) GlobalFree(memory);
    }
    CloseClipboard();
}

// A janela.

namespace {

SIZE minimumSize;

LRESULT CALLBACK limitSize(HWND window, UINT message, WPARAM w, LPARAM l, UINT_PTR id, DWORD_PTR) {
    if (message == WM_NCDESTROY) RemoveWindowSubclass(window, limitSize, id);
    LRESULT result = DefSubclassProc(window, message, w, l);
    if (message == WM_GETMINMAXINFO) {
        UINT dpi = GetDpiForWindow(window);
        auto info = reinterpret_cast<MINMAXINFO *>(l);
        MONITORINFO monitor = {sizeof(monitor)};
        GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor);
        // Em uma tela pequena, o mínimo é a tela.
        info->ptMinTrackSize.x = std::min<LONG>(MulDiv(minimumSize.cx, dpi, 96), monitor.rcWork.right - monitor.rcWork.left);
        info->ptMinTrackSize.y = std::min<LONG>(MulDiv(minimumSize.cy, dpi, 96), monitor.rcWork.bottom - monitor.rcWork.top);
    }
    return result;
}

BOOL CALLBACK findWindow(HWND window, LPARAM found) {
    wchar_t name[64] = {};
    GetClassNameW(window, name, 64);
    if (wcscmp(name, L"WinUIDesktopWin32WindowClass") != 0) return TRUE;
    *reinterpret_cast<HWND *>(found) = window;
    return FALSE;
}

} // namespace

extern "C" int32_t wd_window_fit(int32_t width, int32_t height, int32_t minimumWidth, int32_t minimumHeight) {
    HWND window = nullptr;
    EnumThreadWindows(GetCurrentThreadId(), findWindow, reinterpret_cast<LPARAM>(&window));
    if (!window) return 0;
    minimumSize = {minimumWidth, minimumHeight};
    SetWindowSubclass(window, limitSize, 1, 0);
    MONITORINFO monitor = {sizeof(monitor)};
    GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor);
    RECT area = monitor.rcWork;
    UINT dpi = GetDpiForWindow(window);
    int fitWidth = std::min<LONG>(MulDiv(width, dpi, 96), area.right - area.left);
    int fitHeight = std::min<LONG>(MulDiv(height, dpi, 96), area.bottom - area.top);
    SetWindowPos(window, nullptr, area.left + (area.right - area.left - fitWidth) / 2,
                 area.top + (area.bottom - area.top - fitHeight) / 2, fitWidth, fitHeight, SWP_NOZORDER | SWP_NOACTIVATE);
    return 1;
}

#endif
