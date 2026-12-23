#include "bridge_internal.h"

// Global handles owned by AudioBridge.cpp
extern HINSTANCE g_hInst;

// D2D/DWrite factories (software render targets => 0% dGPU wakeup!)
static ID2D1Factory* g_d2d = nullptr;
static IDWriteFactory* g_dw = nullptr;
static std::wstring g_glyphFontName = L"Segoe Fluent Icons";

// Tray icon state
static const UINT WM_TRAY_CB = WM_APP + 101;
static bool g_trayCreated = false;
static bool g_trayVisible = false;
static HICON g_trayIcon = nullptr;
static int g_lastTrayKey = -1;
static std::wstring g_lastTooltip;
static bool g_btnUpDebounce = false;
static RECT g_trayIconRect = {};
static bool g_rawInputReg = false;
static bool g_tickActive = false;
static const UINT_PTR TIMER_TICK = 1;
static const UINT_PTR TIMER_TRAY_RETRY = 2;
static int g_trayRetryLeft = 0;
static bool g_menuOpen = false;
static int64_t g_lastRightClickMs = 0;
static int64_t g_lastTrayRectMs = 0;
static std::unordered_map<uint64_t, IDWriteTextFormat*> g_fmtCache;

// Global mouse wheel hook
static HHOOK g_wheelHook = nullptr;

// Flyout window state
static HWND g_flyoutHwnd = nullptr;
static bool g_flyoutVisible = false;
static int g_flyoutW = 390;
static int g_flyoutH = 440;
static int g_flyoutDark = 1;
static int g_flyoutBackdrop = 0;
static float g_flyoutScale = 1.0f;
static HDC g_flyoutMemDc = nullptr;
static HBITMAP g_flyoutDib = nullptr;
static HGDIOBJ g_flyoutOldBmp = nullptr;
static void* g_flyoutBits = nullptr;
static int g_flyoutPixW = 0;
static int g_flyoutPixH = 0;
static ID2D1DCRenderTarget* g_flyoutRt = nullptr;

// Mixer window state
static HWND g_mixerHwnd = nullptr;
static bool g_mixerVisible = false;
static int g_mixerDark = 1;
static int g_mixerIsRu = 1;
static int g_mixerShowPeaks = 1;
static uint32_t g_mixerAccent = 0xFF60CDFF;
static std::vector<EtmMixerRow> g_mixerRows;
static int g_mixerScrollX = 0;
static int g_mixerDragRow = -1;
static ID2D1DCRenderTarget* g_mixerRt = nullptr;
static HDC g_mixerMemDc = nullptr;
static HBITMAP g_mixerDib = nullptr;
static HGDIOBJ g_mixerOldBmp = nullptr;
static int g_mixerPixW = 0, g_mixerPixH = 0;

// Settings window state
static HWND g_settingsHwnd = nullptr;
static bool g_settingsVisible = false;
static int g_settingsDark = 1;
static uint32_t g_settingsAccent = 0xFF60CDFF;
static EtmSettingsSnapshot g_snap = {};
static std::vector<EtmRuleDisplay> g_rules;
static int g_settingsScrollY = 0;
static int g_captureHkId = 0; // nonzero when waiting for user to press a hotkey
static ID2D1DCRenderTarget* g_settingsRt = nullptr;
static HDC g_settingsMemDc = nullptr;
static HBITMAP g_settingsDib = nullptr;
static HGDIOBJ g_settingsOldBmp = nullptr;
static int g_settingsPixW = 0, g_settingsPixH = 0;

// Cached HBITMAP/D2D icon cache (cleaned up cleanly on shutdown!)
struct IconEntry {
    uint32_t* bgra = nullptr;
    int w = 0;
    int h = 0;
    ID2D1Bitmap* flyoutBmp = nullptr;
    ID2D1Bitmap* mixerBmp = nullptr;
};
static std::unordered_map<std::string, IconEntry> g_iconCache;

static void ClearIconTargetBitmaps(bool flyout, bool mixer) {
    for (auto& kv : g_iconCache) {
        if (flyout && kv.second.flyoutBmp) { kv.second.flyoutBmp->Release(); kv.second.flyoutBmp = nullptr; }
        if (mixer && kv.second.mixerBmp) { kv.second.mixerBmp->Release(); kv.second.mixerBmp = nullptr; }
    }
}

static void ClearAllIcons() {
    for (auto& kv : g_iconCache) {
        if (kv.second.flyoutBmp) kv.second.flyoutBmp->Release();
        if (kv.second.mixerBmp) kv.second.mixerBmp->Release();
        delete[] kv.second.bgra;
    }
    g_iconCache.clear();
}

static D2D1_COLOR_F ArgbToColor(uint32_t argb) {
    float a = ((argb >> 24) & 0xFF) / 255.0f;
    float r = ((argb >> 16) & 0xFF) / 255.0f;
    float g = ((argb >> 8) & 0xFF) / 255.0f;
    float b = (argb & 0xFF) / 255.0f;
    return D2D1::ColorF(r, g, b, a);
}

static void DetectGlyphFont() {
    IDWriteFontCollection* fc = nullptr;
    if (SUCCEEDED(g_dw->GetSystemFontCollection(&fc)) && fc) {
        UINT32 idx = 0;
        BOOL exists = FALSE;
        fc->FindFamilyName(L"Segoe Fluent Icons", &idx, &exists);
        g_glyphFontName = exists ? L"Segoe Fluent Icons" : L"Segoe MDL2 Assets";
        fc->Release();
    }
}

// Dark mode menu helper (uxtheme ordinal 135/136)
void UiApplyPreferredAppMode(bool dark) {
    HMODULE ux = GetModuleHandleW(L"uxtheme.dll");
    if (!ux) ux = LoadLibraryW(L"uxtheme.dll");
    if (!ux) return;
    typedef int (WINAPI* PFN_SetPreferredAppMode)(int);
    typedef void (WINAPI* PFN_FlushMenuThemes)(void);
    auto setMode = (PFN_SetPreferredAppMode)GetProcAddress(ux, MAKEINTRESOURCEA(135));
    auto flush = (PFN_FlushMenuThemes)GetProcAddress(ux, MAKEINTRESOURCEA(136));
    if (setMode) setMode(dark ? 2 : 3); // 2=ForceDark, 3=ForceLight
    if (flush) flush();
}

// Windows 11 DWM helpers
static void ApplyWindowBackdrop(HWND hWnd, int darkMode, int backdropMode) {
    BOOL dark = darkMode ? TRUE : FALSE;
    DwmSetWindowAttribute(hWnd, 20 /*DWMWA_USE_IMMERSIVE_DARK_MODE*/, &dark, sizeof(dark));
    DWORD corner = 2 /*DWMWCP_ROUND*/;
    DwmSetWindowAttribute(hWnd, 33 /*DWMWA_WINDOW_CORNER_PREFERENCE*/, &corner, sizeof(corner));
    // Optional subtle background for Settings/Mixer icons or Windows 11 Accent border
    // Copy alpha-preserving DIB onto window DC
    COLORREF border = darkMode ? RGB(66, 68, 76) : RGB(205, 208, 214);
    DwmSetWindowAttribute(hWnd, 34 /*DWMWA_BORDER_COLOR*/, &border, sizeof(border));

    // Windows 11 22H2+ native backdrop
    DWORD sbt = 1; // DWMSBT_NONE
    if (backdropMode == 0) sbt = 3;      // DWMSBT_TRANSIENTWINDOW (Acrylic)
    else if (backdropMode == 1) sbt = 2; // DWMSBT_MAINWINDOW (Mica)
    HRESULT hr = DwmSetWindowAttribute(hWnd, 38 /*DWMWA_SYSTEMBACKDROP_TYPE*/, &sbt, sizeof(sbt));
    if (backdropMode == 2 || FAILED(hr)) {
        MARGINS m = { 0, 0, 0, 0 };
        DwmExtendFrameIntoClientArea(hWnd, &m);
    } else {
        MARGINS m = { -1, -1, -1, -1 };
        DwmExtendFrameIntoClientArea(hWnd, &m);
    }
}

// Taskbar DPI & Positioning
static HWND GetTaskbarHwnd() {
    return FindWindowW(L"Shell_TrayWnd", nullptr);
}

float UiGetTaskbarDpiScale() {
    HWND tb = GetTaskbarHwnd();
    UINT dpi = 96;
    if (tb) dpi = GetDpiForWindow(tb);
    if (dpi == 0) dpi = GetDpiForSystem();
    if (dpi < 96) dpi = 96;
    return (float)dpi / 96.0f;
}

static void PositionFlyoutWindow(HWND hWnd, int pixW, int pixH) {
    HWND tb = GetTaskbarHwnd();
    APPBARDATA abd = { sizeof(abd), tb };
    RECT tbRect = {};
    UINT edge = ABE_BOTTOM;
    if (tb && SHAppBarMessage(ABM_GETTASKBARPOS, &abd)) {
        tbRect = abd.rc;
        edge = abd.uEdge;
    } else if (tb) {
        GetWindowRect(tb, &tbRect);
    }

    HMONITOR mon = tb ? MonitorFromWindow(tb, MONITOR_DEFAULTTONEAREST) : MonitorFromPoint({ 0, 0 }, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi = { sizeof(mi) };
    GetMonitorInfoW(mon, &mi);
    RECT wa = mi.rcWork;
    RECT mb = mi.rcMonitor;

    int margin = (int)std::round(12.0f * UiGetTaskbarDpiScale());
    int x = wa.right - pixW - margin;
    int y = wa.bottom - pixH - margin;

    if (edge == ABE_TOP) {
        x = wa.right - pixW - margin;
        y = wa.top + margin;
    } else if (edge == ABE_LEFT) {
        x = wa.left + margin;
        y = wa.bottom - pixH - margin;
    } else if (edge == ABE_RIGHT) {
        x = wa.right - pixW - margin;
        y = wa.bottom - pixH - margin;
    } else {
        // Bottom taskbar: align to right edge of work area (or above tray icon if found on this monitor)
        x = wa.right - pixW - margin;
        y = wa.bottom - pixH - margin;
    }

    // Clamp strictly inside monitor bounds
    if (x < mb.left + 4) x = mb.left + 4;
    if (y < mb.top + 4) y = mb.top + 4;
    if (x + pixW > mb.right - 4) x = mb.right - pixW - 4;
    if (y + pixH > mb.bottom - 4) y = mb.bottom - pixH - 4;

    SetWindowPos(hWnd, HWND_TOPMOST, x, y, pixW, pixH, SWP_NOACTIVATE | SWP_SHOWWINDOW);
}

// Create/resize 32bpp top-down premultiplied DIB backing surface
static bool EnsureDibSurface(HWND hWnd, int pixW, int pixH, HDC& memDc, HBITMAP& dib, HGDIOBJ& oldBmp, void** outBits, int& curW, int& curH, ID2D1DCRenderTarget*& rt, bool isFlyout) {
    if (pixW < 1) pixW = 1;
    if (pixH < 1) pixH = 1;
    if (memDc && dib && curW == pixW && curH == pixH && rt) return true;

    if (isFlyout) ClearIconTargetBitmaps(true, false);
    else ClearIconTargetBitmaps(false, true);

    if (memDc && oldBmp) { SelectObject(memDc, oldBmp); oldBmp = nullptr; }
    if (dib) { DeleteObject(dib); dib = nullptr; }
    if (!memDc) {
        HDC sdc = GetDC(hWnd);
        memDc = CreateCompatibleDC(sdc);
        ReleaseDC(hWnd, sdc);
    }

    BITMAPINFO bi = {};
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = pixW;
    bi.bmiHeader.biHeight = -pixH; // top-down
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;
    void* bits = nullptr;
    dib = CreateDIBSection(memDc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!dib) return false;
    oldBmp = SelectObject(memDc, dib);
    if (outBits) *outBits = bits;
    curW = pixW;
    curH = pixH;

    if (!rt && g_d2d) {
        D2D1_RENDER_TARGET_PROPERTIES props = D2D1::RenderTargetProperties(
            D2D1_RENDER_TARGET_TYPE_SOFTWARE, // Keep 0% dGPU wake!
            D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
            96.0f, 96.0f,
            D2D1_RENDER_TARGET_USAGE_GDI_COMPATIBLE
        );
        g_d2d->CreateDCRenderTarget(&props, &rt);
    }
    return rt != nullptr;
}

// Extract icon pixels (32bpp premultiplied BGRA) from HICON
static bool HiconToBgra(HICON hIcon, int size, std::vector<uint32_t>& out) {
    if (!hIcon) return false;
    BITMAPINFO bi = {};
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = size;
    bi.bmiHeader.biHeight = -size;
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;

    HDC dc = CreateCompatibleDC(nullptr);
    void* bits = nullptr;
    HBITMAP bmp = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!bmp || !bits) {
        if (bmp) DeleteObject(bmp);
        DeleteDC(dc);
        return false;
    }
    HGDIOBJ old = SelectObject(dc, bmp);
    memset(bits, 0, (size_t)size * size * 4);
    DrawIconEx(dc, 0, 0, hIcon, size, size, 0, nullptr, DI_NORMAL);
    out.resize((size_t)size * size);
    const uint32_t* src = (const uint32_t*)bits;
    bool anyAlpha = false;
    for (int i = 0; i < size * size; i++) {
        if ((src[i] >> 24) != 0) anyAlpha = true;
    }
    for (int i = 0; i < size * size; i++) {
        uint32_t p = src[i];
        uint32_t a = (p >> 24) & 0xFF;
        uint32_t r = (p >> 16) & 0xFF;
        uint32_t g = (p >> 8) & 0xFF;
        uint32_t b = p & 0xFF;
        if (!anyAlpha && (r | g | b) != 0) a = 255;
        // Premultiply for D2D
        r = (r * a + 127) / 255;
        g = (g * a + 127) / 255;
        b = (b * a + 127) / 255;
        out[i] = (a << 24) | (r << 16) | (g << 8) | b;
    }
    SelectObject(dc, old);
    DeleteObject(bmp);
    DeleteDC(dc);
    return true;
}

static bool HbitmapToBgra(HBITMAP hBmp, std::vector<uint32_t>& out, int& outW, int& outH) {
    BITMAP bm = {};
    if (!GetObjectW(hBmp, sizeof(bm), &bm) || bm.bmWidth <= 0 || bm.bmHeight <= 0) return false;
    outW = bm.bmWidth;
    outH = bm.bmHeight;
    BITMAPINFO bi = {};
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = outW;
    bi.bmiHeader.biHeight = -outH;
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;
    HDC dc = CreateCompatibleDC(nullptr);
    std::vector<uint32_t> raw((size_t)outW * outH);
    GetDIBits(dc, hBmp, 0, outH, raw.data(), &bi, DIB_RGB_COLORS);
    DeleteDC(dc);
    out.resize(raw.size());
    for (size_t i = 0; i < raw.size(); i++) {
        uint32_t p = raw[i];
        uint32_t a = (p >> 24) & 0xFF;
        uint32_t r = (p >> 16) & 0xFF;
        uint32_t g = (p >> 8) & 0xFF;
        uint32_t b = p & 0xFF;
        r = (r * a + 127) / 255;
        g = (g * a + 127) / 255;
        b = (b * a + 127) / 255;
        out[i] = (a << 24) | (r << 16) | (g << 8) | b;
    }
    return true;
}

static IconEntry* GetOrLoadAppIcon(uint32_t pid, const std::string& keyStr) {
    if (keyStr.empty() && pid == 0) return nullptr;
    std::string cacheKey = keyStr.empty() ? ("pid:" + std::to_string(pid)) : keyStr;
    auto it = g_iconCache.find(cacheKey);
    if (it != g_iconCache.end()) {
        return it->second.bgra ? &it->second : nullptr;
    }

    IconEntry entry;
    std::vector<uint32_t> pix;
    int sz = 48;
    bool loaded = false;

    std::wstring aumidOrPath = AudioCoreGetAppAumidOrPath(pid);
    if (!aumidOrPath.empty()) {
        // Try Shell AppsFolder image factory first (great for UWP & packaged apps)
        IShellItemImageFactory* factory = nullptr;
        if (SUCCEEDED(SHCreateItemInKnownFolder(FOLDERID_AppsFolder, KF_FLAG_DONT_VERIFY, aumidOrPath.c_str(), IID_PPV_ARGS(&factory))) && factory) {
            HBITMAP hbm = nullptr;
            if (SUCCEEDED(factory->GetImage({ sz, sz }, SIIGBF_RESIZETOFIT | SIIGBF_ICONONLY, &hbm)) && hbm) {
                if (HbitmapToBgra(hbm, pix, entry.w, entry.h)) loaded = true;
                DeleteObject(hbm);
            }
            factory->Release();
        }
        if (!loaded) {
            std::wstring exePath = AudioCoreGetProcessPath(pid);
            if (!exePath.empty()) {
                HICON hLarge = nullptr;
                if (ExtractIconExW(exePath.c_str(), 0, &hLarge, nullptr, 1) > 0 && hLarge) {
                    if (HiconToBgra(hLarge, sz, pix)) {
                        entry.w = sz; entry.h = sz; loaded = true;
                    }
                    DestroyIcon(hLarge);
                }
                if (!loaded) {
                    SHFILEINFOW sfi = {};
                    if (SHGetFileInfoW(exePath.c_str(), 0, &sfi, sizeof(sfi), SHGFI_ICON | SHGFI_LARGEICON) && sfi.hIcon) {
                        if (HiconToBgra(sfi.hIcon, sz, pix)) {
                            entry.w = sz; entry.h = sz; loaded = true;
                        }
                        DestroyIcon(sfi.hIcon);
                    }
                }
            }
        }
    }

    if (loaded && !pix.empty()) {
        entry.bgra = new uint32_t[pix.size()];
        memcpy(entry.bgra, pix.data(), pix.size() * 4);
    }
    auto res = g_iconCache.emplace(cacheKey, entry);
    return res.first->second.bgra ? &res.first->second : nullptr;
}

static ID2D1Bitmap* EnsureD2DBitmap(ID2D1DCRenderTarget* rt, IconEntry* entry, bool isFlyout) {
    if (!rt || !entry || !entry->bgra) return nullptr;
    ID2D1Bitmap*& slot = isFlyout ? entry->flyoutBmp : entry->mixerBmp;
    if (slot) return slot;
    D2D1_BITMAP_PROPERTIES bp = D2D1::BitmapProperties(D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED));
    rt->CreateBitmap(D2D1::SizeU((UINT32)entry->w, (UINT32)entry->h), entry->bgra, (UINT32)entry->w * 4, &bp, &slot);
    return slot;
}

// Tray icon creation (zero handle leaks!)
static HICON CreateRecoloredSndVolIcon(int iconId, bool darkTheme, int sz) {
    wchar_t path[MAX_PATH] = {};
    ExpandEnvironmentStringsW(L"%SystemRoot%\\System32\\SndVolSSO.dll", path, MAX_PATH);
    HMODULE mod = LoadLibraryExW(path, nullptr, LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE);
    if (!mod) return nullptr;
    HICON hSrc = (HICON)LoadImageW(mod, MAKEINTRESOURCEW(iconId), IMAGE_ICON, sz, sz, LR_DEFAULTCOLOR);
    FreeLibrary(mod);
    if (!hSrc) return nullptr;
    if (darkTheme) return hSrc; // SndVolSSO icons are white (ideal on dark taskbar)

    // Recolor white glyph to crisp dark ink on light taskbar while keeping red X on NoDevice (125)
    std::vector<uint32_t> pix;
    if (!HiconToBgra(hSrc, sz, pix)) return hSrc;
    DestroyIcon(hSrc);

    BITMAPINFO bi = {};
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = sz;
    bi.bmiHeader.biHeight = -sz;
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;
    void* bits = nullptr;
    HDC dc = CreateCompatibleDC(nullptr);
    HBITMAP colorBmp = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    HBITMAP maskBmp = CreateBitmap(sz, sz, 1, 1, nullptr);
    DeleteDC(dc);
    if (!colorBmp || !bits || !maskBmp) {
        if (colorBmp) DeleteObject(colorBmp);
        if (maskBmp) DeleteObject(maskBmp);
        return nullptr;
    }
    uint32_t* dst = (uint32_t*)bits;
    for (int i = 0; i < sz * sz; i++) {
        uint32_t p = pix[i];
        uint32_t a = (p >> 24) & 0xFF;
        uint32_t r = (p >> 16) & 0xFF;
        uint32_t g = (p >> 8) & 0xFF;
        uint32_t b = p & 0xFF;
        if (a > 0) {
            // Keep reddish pixels on NoDevice icon intact
            if (iconId == 125 && r > g + 35 && r > b + 35) {
                dst[i] = p;
            } else {
                // Dark neutral ink (unpremultiplied BGRA)
                dst[i] = (a << 24) | (0x18u << 16) | (0x18u << 8) | 0x18u;
            }
        } else {
            dst[i] = 0;
        }
    }
    ICONINFO ii = {};
    ii.fIcon = TRUE;
    ii.hbmMask = maskBmp;
    ii.hbmColor = colorBmp;
    HICON out = CreateIconIndirect(&ii);
    DeleteObject(colorBmp);
    DeleteObject(maskBmp);
    return out;
}

static HICON CreateBadgeTrayIcon(int volPct, bool muted, bool hasDevice, bool darkTheme, int sz) {
    BITMAPINFO bi = {};
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = sz;
    bi.bmiHeader.biHeight = -sz;
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;
    HDC dc = CreateCompatibleDC(nullptr);
    void* bits = nullptr;
    HBITMAP bmp = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    HBITMAP mask = CreateBitmap(sz, sz, 1, 1, nullptr);
    if (!bmp || !bits || !mask) {
        if (bmp) DeleteObject(bmp);
        if (mask) DeleteObject(mask);
        DeleteDC(dc);
        return nullptr;
    }
    HGDIOBJ old = SelectObject(dc, bmp);
    memset(bits, 0, (size_t)sz * sz * 4);

    // Draw pill background
    COLORREF bg = !hasDevice ? RGB(196, 62, 62) : (muted ? RGB(145, 72, 72) : (darkTheme ? RGB(44, 118, 178) : RGB(24, 96, 158)));
    HBRUSH br = CreateSolidBrush(bg);
    HPEN pen = CreatePen(PS_NULL, 0, 0);
    HGDIOBJ ob = SelectObject(dc, br);
    HGDIOBJ op = SelectObject(dc, pen);
    RoundRect(dc, 1, 1, sz - 1, sz - 1, sz / 3, sz / 3);
    SelectObject(dc, ob);
    SelectObject(dc, op);
    DeleteObject(br);
    DeleteObject(pen);

    // Crisp numeric text
    wchar_t txt[16];
    if (!hasDevice) wcscpy_s(txt, L"×");
    else if (muted) wcscpy_s(txt, L"M");
    else if (volPct >= 100) wcscpy_s(txt, L"99+");
    else swprintf_s(txt, L"%d", volPct);

    int fsz = (wcslen(txt) >= 3) ? -(sz * 38 / 100) : -(sz * 54 / 100);
    HFONT font = CreateFontW(fsz, 0, 0, 0, FW_BOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HGDIOBJ of = SelectObject(dc, font);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(255, 255, 255));
    RECT rc = { 0, 0, sz, sz };
    DrawTextW(dc, txt, -1, &rc, DT_SINGLELINE | DT_CENTER | DT_VCENTER);
    SelectObject(dc, of);
    DeleteObject(font);
    SelectObject(dc, old);

    // Ensure drawn pixels have alpha=255 while untouched corners stay 0
    uint32_t* p = (uint32_t*)bits;
    for (int i = 0; i < sz * sz; i++) {
        if ((p[i] & 0x00FFFFFF) != 0) p[i] |= 0xFF000000;
    }

    DeleteDC(dc);
    ICONINFO ii = { TRUE, 0, 0, mask, bmp };
    HICON out = CreateIconIndirect(&ii);
    DeleteObject(bmp);
    DeleteObject(mask);
    return out;
}

static HICON CreateMojoAppIcon(bool darkTheme, int sz) {
    // Load bundled EarTrumpet icon from exe_dir\assets\ if present, fallback to badge/SndVolSSO
    wchar_t exeBuf[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, exeBuf, MAX_PATH);
    wchar_t* slash = wcsrchr(exeBuf, L'\\');
    if (slash) *(slash + 1) = 0;
    std::wstring icoPath = std::wstring(exeBuf) + (darkTheme ? L"assets\\Icon-Dark.ico" : L"assets\\Icon-Light.ico");
    HICON h = (HICON)LoadImageW(nullptr, icoPath.c_str(), IMAGE_ICON, sz, sz, LR_LOADFROMFILE);
    if (h) return h;
    return CreateRecoloredSndVolIcon(124, darkTheme, sz);
}

static void PushTrayData(DWORD msg) {
    if (!g_msgHwnd || !g_trayIcon) return;
    NOTIFYICONDATAW nid = {};
    nid.cbSize = sizeof(nid);
    nid.hWnd = g_msgHwnd;
    nid.uID = 1;
    nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
    nid.uCallbackMessage = WM_TRAY_CB;
    nid.hIcon = g_trayIcon;
    wcsncpy_s(nid.szTip, g_lastTooltip.c_str(), _TRUNCATE);
    if (msg == NIM_ADD) {
        if (Shell_NotifyIconW(NIM_ADD, &nid)) {
            g_trayCreated = true;
            nid.uVersion = NOTIFYICON_VERSION_4;
            Shell_NotifyIconW(NIM_SETVERSION, &nid);
        }
    } else if (msg == NIM_MODIFY) {
        if (!Shell_NotifyIconW(NIM_MODIFY, &nid)) {
            g_trayCreated = false;
            PushTrayData(NIM_ADD);
        }
    } else if (msg == NIM_DELETE) {
        Shell_NotifyIconW(NIM_DELETE, &nid);
        g_trayCreated = false;
    }
}

void UiTrayUpdate(int visible, int volPct, int muted, int hasDevice, int style, int darkTheme, const char* tooltip) {
    if (g_headless) return;
    g_trayVisible = (visible != 0);
    g_lastTooltip = tooltip ? Utf8ToWide(tooltip) : L"EarTrumpet Mojo";

    int sz = GetSystemMetricsForDpi(SM_CXSMICON, (UINT)std::round(96.0f * UiGetTaskbarDpiScale()));
    if (sz < 16) sz = 16;
    if (sz > 64) sz = 64;

    int bucket = !hasDevice ? 0 : (muted ? 1 : (volPct <= 0 ? 2 : (volPct <= 33 ? 3 : (volPct <= 66 ? 4 : 5))));
    int key = (style << 20) | (darkTheme << 19) | (sz << 10) | ((style == 1 ? volPct : bucket) << 2) | (muted << 1) | (hasDevice ? 1 : 0);

    if (key != g_lastTrayKey || !g_trayIcon) {
        g_lastTrayKey = key;
        HICON nextIcon = nullptr;
        if (style == 1) {
            nextIcon = CreateBadgeTrayIcon(volPct, muted != 0, hasDevice != 0, darkTheme != 0, sz);
        } else if (style == 2) {
            nextIcon = CreateMojoAppIcon(darkTheme != 0, sz);
        } else {
            int resId = 124;
            if (!hasDevice) resId = 125;
            else if (muted) resId = 120;
            else if (volPct <= 0) resId = 121;
            else if (volPct <= 33) resId = 122;
            else if (volPct <= 66) resId = 123;
            else resId = 124;
            nextIcon = CreateRecoloredSndVolIcon(resId, darkTheme != 0, sz);
        }
        if (nextIcon) {
            if (g_trayIcon) DestroyIcon(g_trayIcon);
            g_trayIcon = nextIcon;
        }
    }

    if (g_trayVisible) {
        PushTrayData(g_trayCreated ? NIM_MODIFY : NIM_ADD);
    } else if (g_trayCreated) {
        PushTrayData(NIM_DELETE);
    }
}

void UiTrayEnsureRecreated() {
    g_trayCreated = false;
    g_trayRetryLeft = 6;
    if (g_msgHwnd) SetTimer(g_msgHwnd, TIMER_TRAY_RETRY, 400, nullptr);
}

static void RegisterTrayRawMouse(bool enable) {
    if (enable == g_rawInputReg || !g_msgHwnd) return;
    RAWINPUTDEVICE rid = {};
    rid.usUsagePage = 0x01;
    rid.usUsage = 0x02;
    rid.dwFlags = enable ? RIDEV_INPUTSINK : RIDEV_REMOVE;
    rid.hwndTarget = enable ? g_msgHwnd : nullptr;
    if (RegisterRawInputDevices(&rid, 1, sizeof(rid))) {
        g_rawInputReg = enable;
    }
}

int UiIsCursorOverTray() {
    if (!g_msgHwnd || !g_trayCreated) return 0;
    int64_t now = (int64_t)GetTickCount64();
    if (now - g_lastTrayRectMs >= 120 || (g_trayIconRect.right == g_trayIconRect.left)) {
        g_lastTrayRectMs = now;
        NOTIFYICONIDENTIFIER nii = { sizeof(nii), g_msgHwnd, 1 };
        RECT r = {};
        if (SUCCEEDED(Shell_NotifyIconGetRect(&nii, &r))) {
            g_trayIconRect = r;
        }
    }
    POINT pt = {};
    GetCursorPos(&pt);
    return PtInRect(&g_trayIconRect, pt) ? 1 : 0;
}

bool UiHandleTrayMsg(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    if (msg == WM_TIMER) {
        if (wParam == TIMER_TICK && g_tickActive && !g_menuOpen && (g_flyoutVisible || g_mixerVisible)) {
            EtmEvent ev = {};
            ev.kind = ETM_EV_TICK;
            PushEvent(ev);
            return true;
        }
        if (wParam == TIMER_TRAY_RETRY) {
            if (g_trayVisible) PushTrayData(NIM_ADD);
            if (--g_trayRetryLeft <= 0) KillTimer(hWnd, TIMER_TRAY_RETRY);
            return true;
        }
    }
    if (msg == WM_INPUT) {
        UINT sz = 0;
        GetRawInputData((HRAWINPUT)lParam, RID_INPUT, nullptr, &sz, sizeof(RAWINPUTHEADER));
        if (sz > 0 && sz <= 128) {
            BYTE buf[128];
            if (GetRawInputData((HRAWINPUT)lParam, RID_INPUT, buf, &sz, sizeof(RAWINPUTHEADER)) == sz) {
                RAWINPUT* ri = (RAWINPUT*)buf;
                if (ri->header.dwType == RIM_TYPEMOUSE && (ri->data.mouse.usButtonFlags & RI_MOUSE_WHEEL)) {
                    short delta = (short)ri->data.mouse.usButtonData;
                    if (UiIsCursorOverTray() && delta != 0) {
                        EtmEvent ev = {};
                        ev.kind = ETM_EV_TRAY_WHEEL;
                        ev.arg0 = (int32_t)delta;
                        ev.arg1 = (GetKeyState(VK_SHIFT) & 0x8000) ? 1 : 0;
                        PushEvent(ev);
                    } else if (!UiIsCursorOverTray()) {
                        RegisterTrayRawMouse(false);
                    }
                }
            }
        }
        return true;
    }
    if (msg == WM_TRAY_CB) {
        WORD code = LOWORD(lParam);
        switch (code) {
        case NIN_SELECT:
        case WM_LBUTTONUP:
            if (!g_btnUpDebounce) {
                g_btnUpDebounce = true;
                SetTimer(hWnd, 3, 40, nullptr);
                EtmEvent ev = {};
                ev.kind = ETM_EV_TRAY_LEFT;
                ev.arg0 = 0;
                PushEvent(ev);
            }
            break;
        case NIN_KEYSELECT: {
            EtmEvent ev = {};
            ev.kind = ETM_EV_TRAY_LEFT;
            ev.arg0 = 1;
            PushEvent(ev);
            break;
        }
        case WM_MBUTTONUP: {
            EtmEvent ev = {};
            ev.kind = ETM_EV_TRAY_MIDDLE;
            PushEvent(ev);
            break;
        }
        case WM_CONTEXTMENU:
        case WM_RBUTTONUP: {
            // NOTIFYICON_VERSION_4 sends both WM_RBUTTONUP and WM_CONTEXTMENU for one click;
            // guard & debounce so the menu never double-opens or feels stuck.
            if (g_menuOpen) break;
            int64_t now = (int64_t)GetTickCount64();
            if (now - g_lastRightClickMs < 350) break;
            g_lastRightClickMs = now;
            POINT pt = {};
            GetCursorPos(&pt);
            EtmEvent ev = {};
            ev.kind = ETM_EV_TRAY_RIGHT;
            ev.arg0 = pt.x;
            ev.arg1 = pt.y;
            PushEvent(ev);
            break;
        }
        case WM_MOUSEMOVE: {
            if (UiIsCursorOverTray()) RegisterTrayRawMouse(true);
            else RegisterTrayRawMouse(false);
            EtmEvent ev = {};
            ev.kind = ETM_EV_TRAY_HOVER;
            PushEvent(ev);
            break;
        }
        }
        return true;
    }
    if (msg == WM_TIMER && wParam == 3) {
        g_btnUpDebounce = false;
        KillTimer(hWnd, 3);
        return true;
    }
    return false;
}

int UiTrayShowMenu(const EtmMenuItem* items, int count, int screenX, int screenY, int darkMode) {
    if (!items || count <= 0 || !g_msgHwnd || g_menuOpen) return 0;
    g_menuOpen = true;
    UiApplyPreferredAppMode(darkMode != 0);

    HMENU root = CreatePopupMenu();
    if (!root) { g_menuOpen = false; return 0; }
    std::vector<HMENU> stack;
    stack.push_back(root);

    for (int i = 0; i < count; i++) {
        const EtmMenuItem& it = items[i];
        HMENU cur = stack.back();
        if (it.flags & 4) { // separator
            AppendMenuW(cur, MF_SEPARATOR, 0, nullptr);
        } else if (it.flags & 8) { // submenu header
            HMENU sub = CreatePopupMenu();
            std::wstring w = Utf8ToWide(it.text);
            UINT fl = MF_POPUP | MF_STRING;
            if (it.flags & 2) fl |= MF_GRAYED;
            AppendMenuW(cur, fl, (UINT_PTR)sub, w.c_str());
            stack.push_back(sub);
        } else if (it.flags & 16) { // submenu end
            if (stack.size() > 1) stack.pop_back();
        } else {
            UINT fl = MF_STRING;
            if (it.flags & 1) fl |= MF_CHECKED;
            if (it.flags & 2) fl |= MF_GRAYED;
            std::wstring w = Utf8ToWide(it.text);
            AppendMenuW(cur, fl, (UINT_PTR)it.id, w.c_str());
        }
    }

    // Clamp anchor cleanly to work area so menu sits neatly above the taskbar
    POINT anchor = { screenX, screenY };
    HMONITOR mon = MonitorFromPoint(anchor, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi = { sizeof(mi) };
    UINT tpmFlags = TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON;
    if (GetMonitorInfoW(mon, &mi)) {
        if (anchor.y >= mi.rcWork.bottom - 10) {
            anchor.y = mi.rcWork.bottom - 4;
            tpmFlags |= TPM_BOTTOMALIGN;
        } else if (anchor.y <= mi.rcWork.top + 10) {
            anchor.y = mi.rcWork.top + 4;
        }
        if (anchor.x >= mi.rcWork.right - 8) {
            anchor.x = mi.rcWork.right - 8;
            tpmFlags |= TPM_RIGHTALIGN;
        }
        if (anchor.x < mi.rcWork.left + 4) anchor.x = mi.rcWork.left + 4;
    }

    HWND owner = g_flyoutVisible && g_flyoutHwnd ? g_flyoutHwnd : g_msgHwnd;
    SetForegroundWindow(owner);
    UINT cmd = (UINT)TrackPopupMenuEx(root, tpmFlags, anchor.x, anchor.y, owner, nullptr);
    PostMessageW(owner, WM_NULL, 0, 0);
    DestroyMenu(root);
    g_lastRightClickMs = (int64_t)GetTickCount64();
    DrainEventKind(ETM_EV_TRAY_RIGHT);
    g_menuOpen = false;
    return (int)cmd;
}

// Optional global mouse wheel hook (same logic as EarTrumpet's MouseHook)
static LRESULT CALLBACK LowLevelWheelProc(int nCode, WPARAM wParam, LPARAM lParam) {
    if (nCode >= 0 && wParam == WM_MOUSEWHEEL) {
        const MSLLHOOKSTRUCT* ms = (const MSLLHOOKSTRUCT*)lParam;
        short delta = (short)HIWORD(ms->mouseData);
        if (delta != 0 && !g_flyoutVisible && !g_mixerVisible && !g_settingsVisible) {
            EtmEvent ev = {};
            ev.kind = ETM_EV_GLOBAL_WHEEL;
            ev.arg0 = (int32_t)delta;
            ev.arg1 = (GetKeyState(VK_SHIFT) & 0x8000) ? 1 : 0;
            PushEvent(ev);
        }
    }
    return CallNextHookEx(g_wheelHook, nCode, wParam, lParam);
}

void UiSetGlobalWheelHook(int enable) {
    if (enable && !g_wheelHook && !g_headless) {
        g_wheelHook = SetWindowsHookExW(WH_MOUSE_LL, LowLevelWheelProc, g_hInst, 0);
    } else if (!enable && g_wheelHook) {
        UnhookWindowsHookEx(g_wheelHook);
        g_wheelHook = nullptr;
    }
}

void UiSetTickActive(int active) {
    bool want = (active != 0) && !g_headless;
    if (want == g_tickActive) return;
    g_tickActive = want;
    if (!g_msgHwnd) return;
    if (want) {
        SetTimer(g_msgHwnd, TIMER_TICK, 50, nullptr); // 20 Hz smooth peak meters only while visible!
    } else {
        KillTimer(g_msgHwnd, TIMER_TICK);
    }
}

// Cached DirectWrite text helper (avoids hundreds of COM allocations per frame)
static void DrawDWriteText(
    ID2D1DCRenderTarget* rt,
    ID2D1SolidColorBrush* brush,
    const std::wstring& txt,
    D2D1_RECT_F rc,
    float fontSize,
    int flags,
    uint32_t color
) {
    if (!g_dw || txt.empty()) return;
    uint32_t szKey = (uint32_t)std::round(fontSize * 10.0f);
    uint64_t key = ((uint64_t)(flags & 0x1FF) << 32) | (uint64_t)szKey;
    IDWriteTextFormat* fmt = nullptr;
    auto it = g_fmtCache.find(key);
    if (it != g_fmtCache.end()) {
        fmt = it->second;
    } else {
        const wchar_t* fam = (flags & ETM_TXT_GLYPH) ? g_glyphFontName.c_str() : ((flags & ETM_TXT_MONO) ? L"Cascadia Mono" : L"Segoe UI Variable Text");
        DWRITE_FONT_WEIGHT wt = (flags & ETM_TXT_BOLD) ? DWRITE_FONT_WEIGHT_BOLD : ((flags & ETM_TXT_SEMIBOLD) ? DWRITE_FONT_WEIGHT_SEMI_BOLD : DWRITE_FONT_WEIGHT_NORMAL);
        if (FAILED(g_dw->CreateTextFormat(fam, nullptr, wt, DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, fontSize, L"", &fmt)) || !fmt) {
            if (FAILED(g_dw->CreateTextFormat(L"Segoe UI", nullptr, wt, DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, fontSize, L"", &fmt)) || !fmt) {
                return;
            }
        }
        int ha = flags & 3;
        fmt->SetTextAlignment(ha == ETM_TXT_CENTER ? DWRITE_TEXT_ALIGNMENT_CENTER : (ha == ETM_TXT_RIGHT ? DWRITE_TEXT_ALIGNMENT_TRAILING : DWRITE_TEXT_ALIGNMENT_LEADING));
        if (flags & ETM_TXT_VCENTER) fmt->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
        fmt->SetWordWrapping((flags & ETM_TXT_WRAP) ? DWRITE_WORD_WRAPPING_WRAP : DWRITE_WORD_WRAPPING_NO_WRAP);
        if (flags & ETM_TXT_ELLIPSIS) {
            DWRITE_TRIMMING tr = { DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0 };
            IDWriteInlineObject* ell = nullptr;
            if (SUCCEEDED(g_dw->CreateEllipsisTrimmingSign(fmt, &ell))) {
                fmt->SetTrimming(&tr, ell);
                ell->Release();
            }
        }
        if (g_fmtCache.size() > 96) {
            for (auto& kv : g_fmtCache) kv.second->Release();
            g_fmtCache.clear();
        }
        g_fmtCache[key] = fmt;
    }
    brush->SetColor(ArgbToColor(color));
    rt->DrawText(txt.c_str(), (UINT32)txt.size(), fmt, rc, brush, D2D1_DRAW_TEXT_OPTIONS_CLIP);
}

// Flyout window proc
static LRESULT CALLBACK FlyoutWndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    switch (msg) {
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC dst = BeginPaint(hWnd, &ps);
        if (g_flyoutMemDc && g_flyoutPixW > 0 && g_flyoutPixH > 0) {
            BitBlt(dst, 0, 0, g_flyoutPixW, g_flyoutPixH, g_flyoutMemDc, 0, 0, SRCCOPY);
        }
        EndPaint(hWnd, &ps);
        return 0;
    }
    case WM_ERASEBKGND:
        return 1;
    case WM_MOUSEMOVE: {
        TRACKMOUSEEVENT tme = { sizeof(tme), TME_LEAVE, hWnd, 0 };
        TrackMouseEvent(&tme);
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_MOVE;
        ev.x = (float)GET_X_LPARAM(lParam) / g_flyoutScale;
        ev.y = (float)GET_Y_LPARAM(lParam) / g_flyoutScale;
        PushEvent(ev);
        return 0;
    }
    case WM_MOUSELEAVE: {
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_LEAVE;
        ev.x = -1; ev.y = -1;
        PushEvent(ev);
        return 0;
    }
    case WM_LBUTTONDOWN: {
        SetCapture(hWnd);
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_DOWN;
        ev.x = (float)GET_X_LPARAM(lParam) / g_flyoutScale;
        ev.y = (float)GET_Y_LPARAM(lParam) / g_flyoutScale;
        ev.arg1 = (GetKeyState(VK_SHIFT) & 0x8000) ? 1 : 0;
        PushEvent(ev);
        return 0;
    }
    case WM_LBUTTONUP: {
        ReleaseCapture();
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_UP;
        ev.x = (float)GET_X_LPARAM(lParam) / g_flyoutScale;
        ev.y = (float)GET_Y_LPARAM(lParam) / g_flyoutScale;
        PushEvent(ev);
        return 0;
    }
    case WM_RBUTTONUP: {
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_RIGHT_UP;
        ev.x = (float)GET_X_LPARAM(lParam) / g_flyoutScale;
        ev.y = (float)GET_Y_LPARAM(lParam) / g_flyoutScale;
        PushEvent(ev);
        return 0;
    }
    case WM_MBUTTONUP: {
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_MIDDLE_UP;
        ev.x = (float)GET_X_LPARAM(lParam) / g_flyoutScale;
        ev.y = (float)GET_Y_LPARAM(lParam) / g_flyoutScale;
        PushEvent(ev);
        return 0;
    }
    case WM_MOUSEWHEEL: {
        POINT pt = { GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam) };
        ScreenToClient(hWnd, &pt);
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_POINTER;
        ev.arg0 = ETM_PTR_WHEEL;
        ev.arg1 = (int32_t)GET_WHEEL_DELTA_WPARAM(wParam);
        ev.arg2 = (GetKeyState(VK_SHIFT) & 0x8000) ? 1 : 0;
        ev.x = (float)pt.x / g_flyoutScale;
        ev.y = (float)pt.y / g_flyoutScale;
        PushEvent(ev);
        return 0;
    }
    case WM_KEYDOWN: {
        EtmEvent ev = {};
        ev.kind = ETM_EV_FLYOUT_KEY;
        ev.arg0 = (int32_t)wParam;
        int mods = 0;
        if (GetKeyState(VK_SHIFT) & 0x8000) mods |= 1;
        if (GetKeyState(VK_CONTROL) & 0x8000) mods |= 2;
        if (GetKeyState(VK_MENU) & 0x8000) mods |= 4;
        ev.arg1 = mods;
        PushEvent(ev);
        return 0;
    }
    case WM_CHAR: {
        if (wParam >= 32 || wParam == 8) {
            EtmEvent ev = {};
            ev.kind = ETM_EV_FLYOUT_CHAR;
            ev.arg0 = (int32_t)wParam;
            PushEvent(ev);
        }
        return 0;
    }
    case WM_ACTIVATE: {
        if (LOWORD(wParam) == WA_INACTIVE && g_flyoutVisible) {
            EtmEvent ev = {};
            ev.kind = ETM_EV_FLYOUT_DEACTIVATE;
            PushEvent(ev);
        }
        return 0;
    }
    case WM_CLOSE:
        UiFlyoutHide();
        return 0;
    }
    return DefWindowProcW(hWnd, msg, wParam, lParam);
}

static bool EnsureFlyoutWindow() {
    if (g_flyoutHwnd) return true;
    WNDCLASSEXW wc = { sizeof(wc) };
    wc.lpfnWndProc = FlyoutWndProc;
    wc.hInstance = g_hInst;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = L"EarTrumpetMojoFlyout";
    RegisterClassExW(&wc);

    g_flyoutScale = UiGetTaskbarDpiScale();
    int pw = (int)std::round(g_flyoutW * g_flyoutScale);
    int ph = (int)std::round(g_flyoutH * g_flyoutScale);
    g_flyoutHwnd = CreateWindowExW(
        WS_EX_TOOLWINDOW | WS_EX_TOPMOST,
        wc.lpszClassName, L"EarTrumpet Mojo",
        WS_POPUP,
        -2000, -2000, pw, ph,
        nullptr, nullptr, g_hInst, nullptr
    );
    return g_flyoutHwnd != nullptr;
}

void UiFlyoutShow(int wDip, int hDip, int darkMode, int backdropMode) {
    if (g_headless) return;
    if (!EnsureFlyoutWindow()) return;
    g_flyoutW = wDip; g_flyoutH = hDip;
    g_flyoutDark = darkMode; g_flyoutBackdrop = backdropMode;
    g_flyoutScale = UiGetTaskbarDpiScale();
    int pw = (int)std::round(wDip * g_flyoutScale);
    int ph = (int)std::round(hDip * g_flyoutScale);
    ApplyWindowBackdrop(g_flyoutHwnd, darkMode, backdropMode);
    EnsureDibSurface(g_flyoutHwnd, pw, ph, g_flyoutMemDc, g_flyoutDib, g_flyoutOldBmp, &g_flyoutBits, g_flyoutPixW, g_flyoutPixH, g_flyoutRt, true);
    PositionFlyoutWindow(g_flyoutHwnd, pw, ph);
    g_flyoutVisible = true;
    ShowWindow(g_flyoutHwnd, SW_SHOW);
    SetForegroundWindow(g_flyoutHwnd);
    SetFocus(g_flyoutHwnd);
}

void UiFlyoutHide() {
    if (g_flyoutHwnd) ShowWindow(g_flyoutHwnd, SW_HIDE);
    g_flyoutVisible = false;
    if (!g_mixerVisible) UiSetTickActive(0);
}

int UiFlyoutIsVisible() {
    return g_flyoutVisible ? 1 : 0;
}

void UiFlyoutResize(int wDip, int hDip) {
    g_flyoutW = wDip; g_flyoutH = hDip;
    if (!g_flyoutHwnd) return;
    g_flyoutScale = UiGetTaskbarDpiScale();
    int pw = (int)std::round(wDip * g_flyoutScale);
    int ph = (int)std::round(hDip * g_flyoutScale);
    EnsureDibSurface(g_flyoutHwnd, pw, ph, g_flyoutMemDc, g_flyoutDib, g_flyoutOldBmp, &g_flyoutBits, g_flyoutPixW, g_flyoutPixH, g_flyoutRt, true);
    if (g_flyoutVisible) {
        PositionFlyoutWindow(g_flyoutHwnd, pw, ph);
    }
}

void UiFlyoutGetCursorDip(float* outX, float* outY) {
    POINT pt = {};
    GetCursorPos(&pt);
    if (g_flyoutHwnd) ScreenToClient(g_flyoutHwnd, &pt);
    if (outX) *outX = (float)pt.x / g_flyoutScale;
    if (outY) *outY = (float)pt.y / g_flyoutScale;
}

int UiFlyoutGetPopupAnchor(int dipX, int dipY, int* outSx, int* outSy) {
    POINT pt = { (int)std::round(dipX * g_flyoutScale), (int)std::round(dipY * g_flyoutScale) };
    if (g_flyoutHwnd) ClientToScreen(g_flyoutHwnd, &pt);
    if (outSx) *outSx = pt.x;
    if (outSy) *outSy = pt.y;
    return 0;
}

void UiFlyoutPresent(const EtmDrawCmd* cmds, int cmdCount, const char* strPool, int poolLen, int wDip, int hDip, int darkMode, int backdropMode) {
    if (!EnsureFlyoutWindow()) return;
    bool backdropChanged = (darkMode != g_flyoutDark || backdropMode != g_flyoutBackdrop);
    g_flyoutDark = darkMode;
    g_flyoutBackdrop = backdropMode;
    g_flyoutScale = UiGetTaskbarDpiScale();
    int pw = (int)std::round(wDip * g_flyoutScale);
    int ph = (int)std::round(hDip * g_flyoutScale);
    bool sizeChanged = (wDip != g_flyoutW || hDip != g_flyoutH || pw != g_flyoutPixW || ph != g_flyoutPixH);
    g_flyoutW = wDip; g_flyoutH = hDip;
    if (backdropChanged && !g_headless) {
        ApplyWindowBackdrop(g_flyoutHwnd, darkMode, backdropMode);
    }
    if (!EnsureDibSurface(g_flyoutHwnd, pw, ph, g_flyoutMemDc, g_flyoutDib, g_flyoutOldBmp, &g_flyoutBits, g_flyoutPixW, g_flyoutPixH, g_flyoutRt, true)) return;

    RECT bindRc = { 0, 0, pw, ph };
    g_flyoutRt->BindDC(g_flyoutMemDc, &bindRc);
    g_flyoutRt->BeginDraw();
    g_flyoutRt->SetTransform(D2D1::Matrix3x2F::Scale(g_flyoutScale, g_flyoutScale));

    ID2D1SolidColorBrush* brush = nullptr;
    g_flyoutRt->CreateSolidColorBrush(D2D1::ColorF(1, 1, 1, 1), &brush);
    int clipDepth = 0;

    if (brush) {
        for (int i = 0; i < cmdCount; i++) {
            const EtmDrawCmd& c = cmds[i];
            switch (c.kind) {
            case ETM_CMD_CLEAR:
                g_flyoutRt->Clear(ArgbToColor(c.color));
                break;
            case ETM_CMD_ROUND_RECT: {
                D2D1_ROUNDED_RECT rr = D2D1::RoundedRect(D2D1::RectF(c.x, c.y, c.x + c.w, c.y + c.h), c.radius, c.radius);
                if ((c.color >> 24) > 0) {
                    brush->SetColor(ArgbToColor(c.color));
                    g_flyoutRt->FillRoundedRectangle(&rr, brush);
                }
                if (c.stroke_w > 0.0f && (c.color2 >> 24) > 0) {
                    brush->SetColor(ArgbToColor(c.color2));
                    g_flyoutRt->DrawRoundedRectangle(&rr, brush, c.stroke_w);
                }
                break;
            }
            case ETM_CMD_GRAD_RECT: {
                D2D1_GRADIENT_STOP stops[2];
                stops[0].color = ArgbToColor(c.color); stops[0].position = 0.0f;
                stops[1].color = ArgbToColor(c.color2); stops[1].position = 1.0f;
                ID2D1GradientStopCollection* gsc = nullptr;
                if (SUCCEEDED(g_flyoutRt->CreateGradientStopCollection(stops, 2, &gsc)) && gsc) {
                    ID2D1LinearGradientBrush* lgb = nullptr;
                    D2D1_LINEAR_GRADIENT_BRUSH_PROPERTIES lbp = D2D1::LinearGradientBrushProperties(
                        D2D1::Point2F(c.x, c.y), D2D1::Point2F(c.x + c.w, c.y));
                    if (SUCCEEDED(g_flyoutRt->CreateLinearGradientBrush(lbp, gsc, &lgb)) && lgb) {
                        D2D1_ROUNDED_RECT rr = D2D1::RoundedRect(D2D1::RectF(c.x, c.y, c.x + c.w, c.y + c.h), c.radius, c.radius);
                        g_flyoutRt->FillRoundedRectangle(&rr, lgb);
                        lgb->Release();
                    }
                    gsc->Release();
                }
                break;
            }
            case ETM_CMD_CIRCLE: {
                D2D1_ELLIPSE el = D2D1::Ellipse(D2D1::Point2F(c.x, c.y), c.w, c.w);
                if ((c.color >> 24) > 0) {
                    brush->SetColor(ArgbToColor(c.color));
                    g_flyoutRt->FillEllipse(&el, brush);
                }
                if (c.stroke_w > 0.0f && (c.color2 >> 24) > 0) {
                    brush->SetColor(ArgbToColor(c.color2));
                    g_flyoutRt->DrawEllipse(&el, brush, c.stroke_w);
                }
                break;
            }
            case ETM_CMD_LINE:
                brush->SetColor(ArgbToColor(c.color));
                g_flyoutRt->DrawLine(D2D1::Point2F(c.x, c.y), D2D1::Point2F(c.w, c.h), brush, c.stroke_w > 0 ? c.stroke_w : 1.0f);
                break;
            case ETM_CMD_TEXT: {
                if (strPool && c.text_offset >= 0 && c.text_len > 0 && c.text_offset + c.text_len <= poolLen) {
                    std::wstring wt = Utf8ToWide(strPool + c.text_offset, c.text_len);
                    DrawDWriteText(g_flyoutRt, brush, wt, D2D1::RectF(c.x, c.y, c.x + c.w, c.y + c.h), c.font_size > 0 ? c.font_size : 13.0f, c.flags, c.color);
                }
                break;
            }
            case ETM_CMD_APP_ICON: {
                std::string key;
                if (strPool && c.text_offset >= 0 && c.text_len > 0 && c.text_offset + c.text_len <= poolLen) {
                    key.assign(strPool + c.text_offset, (size_t)c.text_len);
                }
                IconEntry* ie = (c.flags == 1) ? nullptr : GetOrLoadAppIcon(c.icon_pid, key);
                ID2D1Bitmap* bmp = EnsureD2DBitmap(g_flyoutRt, ie, true);
                if (bmp) {
                    g_flyoutRt->DrawBitmap(bmp, D2D1::RectF(c.x, c.y, c.x + c.w, c.y + c.h));
                } else {
                    // Crisp glyph fallback (System sounds bell / generic app audio wave)
                    const wchar_t* gl = (c.flags == 1) ? L"\xEA8F" : L"\xE8D6";
                    DrawDWriteText(g_flyoutRt, brush, gl, D2D1::RectF(c.x, c.y, c.x + c.w, c.y + c.h), c.w * 0.72f, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER, c.color);
                }
                break;
            }
            case ETM_CMD_CLIP_PUSH:
                g_flyoutRt->PushAxisAlignedClip(D2D1::RectF(c.x, c.y, c.x + c.w, c.y + c.h), D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
                clipDepth++;
                break;
            case ETM_CMD_CLIP_POP:
                if (clipDepth > 0) {
                    g_flyoutRt->PopAxisAlignedClip();
                    clipDepth--;
                }
                break;
            }
        }
        while (clipDepth > 0) { g_flyoutRt->PopAxisAlignedClip(); clipDepth--; }
        brush->Release();
    }

    HRESULT hr = g_flyoutRt->EndDraw();
    if (hr == D2DERR_RECREATE_TARGET) {
        ClearIconTargetBitmaps(true, false);
        g_flyoutRt->Release(); g_flyoutRt = nullptr;
    }

    if (g_flyoutVisible && !g_headless) {
        // Resize/re-anchor AFTER finishing the new frame so stretching to Mixer has zero stale flash!
        if (sizeChanged) {
            PositionFlyoutWindow(g_flyoutHwnd, pw, ph);
        }
        HDC dst = GetDC(g_flyoutHwnd);
        if (dst) {
            BitBlt(dst, 0, 0, pw, ph, g_flyoutMemDc, 0, 0, SRCCOPY);
            ReleaseDC(g_flyoutHwnd, dst);
        }
    }
}

int UiFlyoutSaveBmp(const char* pathUtf8) {
    if (!pathUtf8 || !g_flyoutBits || g_flyoutPixW <= 0 || g_flyoutPixH <= 0) return -1;
    std::wstring wp = Utf8ToWide(pathUtf8);
    FILE* f = nullptr;
    if (_wfopen_s(&f, wp.c_str(), L"wb") != 0 || !f) return -1;
    uint32_t dataSz = (uint32_t)(g_flyoutPixW * g_flyoutPixH * 4);
    BITMAPFILEHEADER bfh = {};
    bfh.bfType = 0x4D42;
    bfh.bfOffBits = sizeof(BITMAPFILEHEADER) + sizeof(BITMAPINFOHEADER);
    bfh.bfSize = bfh.bfOffBits + dataSz;
    BITMAPINFOHEADER bih = {};
    bih.biSize = sizeof(bih);
    bih.biWidth = g_flyoutPixW;
    bih.biHeight = -g_flyoutPixH;
    bih.biPlanes = 1;
    bih.biBitCount = 32;
    bih.biCompression = BI_RGB;
    fwrite(&bfh, sizeof(bfh), 1, f);
    fwrite(&bih, sizeof(bih), 1, f);
    fwrite(g_flyoutBits, 1, dataSz, f);
    fclose(f);
    return 0;
}

// =========================================================================
// Full Side-by-Side Mixer Window (D2D/DWrite Software Rendered)
// =========================================================================
struct MixerColGeom {
    int devIdx;
    float x, w;
    float masterTop, masterBot;
};
static std::vector<MixerColGeom> g_mixerCols;
static float g_mixerMaxScrollX = 0.0f;
static float g_mixerLastViewW = 1180.0f;

static void ClampMixerScroll(float viewW) {
    int devCount = 0;
    for (const auto& r : g_mixerRows) if (r.is_device) devCount++;
    float colW = 272.0f, gap = 12.0f;
    float totalW = (devCount > 0) ? (40.0f + devCount * colW + (devCount - 1) * gap) : 0.0f;
    g_mixerMaxScrollX = std::max(0.0f, totalW - viewW);
    g_mixerLastViewW = viewW;
    if (g_mixerScrollX < 0) g_mixerScrollX = 0;
    if ((float)g_mixerScrollX > g_mixerMaxScrollX) g_mixerScrollX = (int)std::ceil(g_mixerMaxScrollX);
}

static void RenderMixer() {
    if (!g_mixerHwnd || !g_mixerVisible) return;
    RECT cr = {};
    GetClientRect(g_mixerHwnd, &cr);
    int pw = cr.right - cr.left;
    int ph = cr.bottom - cr.top;
    if (pw < 10 || ph < 10) return;
    float sc = (float)GetDpiForWindow(g_mixerHwnd) / 96.0f;
    if (sc < 1.0f) sc = 1.0f;
    if (!EnsureDibSurface(g_mixerHwnd, pw, ph, g_mixerMemDc, g_mixerDib, g_mixerOldBmp, nullptr, g_mixerPixW, g_mixerPixH, g_mixerRt, false)) return;

    float W = pw / sc, H = ph / sc;
    ClampMixerScroll(W);
    // Unslopped Graphite Studio Console ramp
    uint32_t bg = g_mixerDark ? 0xFF141415 : 0xFFF6F6F7;
    uint32_t card = g_mixerDark ? 0xFF19191B : 0xFFFFFFFF;
    uint32_t hairline = g_mixerDark ? 0x14EDEDED : 0x14171717;
    uint32_t fg = g_mixerDark ? 0xFFEDEDED : 0xFF171717;
    uint32_t dim = g_mixerDark ? 0xFFA1A1A6 : 0xFF525252;
    uint32_t muted = g_mixerDark ? 0xFF7D7D84 : 0xFF737373;
    uint32_t track = g_mixerDark ? 0xFF2D2D31 : 0xFFE1E1E5;
    uint32_t detent = g_mixerDark ? 0x24EDEDED : 0x1F171717;
    uint32_t faderMaster = g_mixerDark ? 0xFFEDEDED : 0xFF171717;
    uint32_t faderApp = g_mixerDark ? 0xFFB5B5BC : 0xFF4B4B52;
    uint32_t signal = g_mixerDark ? 0xFF4CC38A : 0xFF16A34A;
    uint32_t danger = g_mixerDark ? 0xFFE5484D : 0xFFDC2626;
    uint32_t warn = g_mixerDark ? 0xFFD9A036 : 0xFFB47B14;

    RECT brc = { 0, 0, pw, ph };
    g_mixerRt->BindDC(g_mixerMemDc, &brc);
    g_mixerRt->BeginDraw();
    g_mixerRt->SetTransform(D2D1::Matrix3x2F::Scale(sc, sc));
    g_mixerRt->Clear(ArgbToColor(bg));

    ID2D1SolidColorBrush* br = nullptr;
    g_mixerRt->CreateSolidColorBrush(D2D1::ColorF(1, 1, 1, 1), &br);
    g_mixerCols.clear();

    if (br) {
        DrawDWriteText(g_mixerRt, br, g_mixerIsRu ? L"Микшер громкости" : L"Volume mixer", D2D1::RectF(24, 16, W - 24, 40), 20, ETM_TXT_SEMIBOLD, fg);
        DrawDWriteText(g_mixerRt, br, g_mixerIsRu ? L"Колёсико — уровень · иконка — mute · двойной клик — по умолчанию" : L"Scroll for level · click icon to mute · double-click header for default", D2D1::RectF(24, 40, W - 24, 60), 12, 0, muted);

        g_mixerRt->PushAxisAlignedClip(D2D1::RectF(0, 68, W, H - 12), D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);

        std::vector<int> devList;
        for (const auto& r : g_mixerRows) {
            if (r.is_device) devList.push_back(r.dev_idx);
        }
        float colW = 272.0f;
        float gap = 12.0f;
        float cardBot = (g_mixerMaxScrollX > 0.5f) ? (H - 28.0f) : (H - 20.0f);
        float x = 24.0f - (float)g_mixerScrollX;
        for (int di : devList) {
            const EtmMixerRow* devRow = nullptr;
            std::vector<const EtmMixerRow*> apps;
            for (const auto& r : g_mixerRows) {
                if (r.is_device && r.dev_idx == di) devRow = &r;
                else if (!r.is_device && r.dev_idx == di) apps.push_back(&r);
            }
            if (!devRow) continue;
            MixerColGeom cg = { di, x, colW, 72.0f, 160.0f };
            g_mixerCols.push_back(cg);

            D2D1_ROUNDED_RECT rr = D2D1::RoundedRect(D2D1::RectF(x, 72, x + colW, cardBot), 12, 12);
            br->SetColor(ArgbToColor(card)); g_mixerRt->FillRoundedRectangle(&rr, br);
            br->SetColor(ArgbToColor(hairline)); g_mixerRt->DrawRoundedRectangle(&rr, br, 1.0f);

            // Sentence-case quiet role label + small signal dot when default
            const wchar_t* tag = devRow->flow == 1 ? (g_mixerIsRu ? L"Микрофон" : L"Input") : (g_mixerIsRu ? L"Вывод" : L"Output");
            DrawDWriteText(g_mixerRt, br, tag, D2D1::RectF(x + 16, 84, x + 120, 100), 11, 0, muted);
            if (devRow->is_default) {
                D2D1_ELLIPSE dot = D2D1::Ellipse(D2D1::Point2F(x + colW - 22, 92), 3.5f, 3.5f);
                br->SetColor(ArgbToColor(signal)); g_mixerRt->FillEllipse(&dot, br);
            } else {
                DrawDWriteText(g_mixerRt, br, L"\xE734", D2D1::RectF(x + colW - 32, 82, x + colW - 12, 102), 12, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER, muted);
            }

            std::wstring dTitle = Utf8ToWide(devRow->title);
            DrawDWriteText(g_mixerRt, br, dTitle, D2D1::RectF(x + 16, 100, x + colW - 16, 120), 13.0f, ETM_TXT_SEMIBOLD | ETM_TXT_ELLIPSIS, fg);

            const wchar_t* mGlyph = devRow->is_muted ? L"\xE74F" : (devRow->flow == 1 ? L"\xE720" : L"\xE767");
            DrawDWriteText(g_mixerRt, br, mGlyph, D2D1::RectF(x + 12, 124, x + 40, 152), 16, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER, devRow->is_muted ? danger : dim);
            float sx = x + 48, sw = colW - 108, sy = 136;
            // Calibrated scale detents
            br->SetColor(ArgbToColor(detent));
            g_mixerRt->DrawLine(D2D1::Point2F(sx + sw * 0.25f, sy - 3), D2D1::Point2F(sx + sw * 0.25f, sy - 1), br, 1.0f);
            g_mixerRt->DrawLine(D2D1::Point2F(sx + sw * 0.50f, sy - 4), D2D1::Point2F(sx + sw * 0.50f, sy - 1), br, 1.0f);
            g_mixerRt->DrawLine(D2D1::Point2F(sx + sw * 0.75f, sy - 3), D2D1::Point2F(sx + sw * 0.75f, sy - 1), br, 1.0f);

            D2D1_ROUNDED_RECT tr = D2D1::RoundedRect(D2D1::RectF(sx, sy, sx + sw, sy + 4), 2, 2);
            br->SetColor(ArgbToColor(track)); g_mixerRt->FillRoundedRectangle(&tr, br);
            float fv = std::max(0.0f, std::min(1.0f, devRow->display_vol));
            if (fv > 0.0f) {
                D2D1_ROUNDED_RECT fr = D2D1::RoundedRect(D2D1::RectF(sx, sy, sx + sw * fv, sy + 4), 2, 2);
                br->SetColor(ArgbToColor(devRow->is_muted ? muted : faderMaster)); g_mixerRt->FillRoundedRectangle(&fr, br);
            }
            if (g_mixerShowPeaks) {
                float pk = std::max(devRow->peak_l, devRow->peak_r);
                D2D1_ROUNDED_RECT prbg = D2D1::RoundedRect(D2D1::RectF(sx, sy + 8, sx + sw, sy + 10), 1, 1);
                br->SetColor(ArgbToColor(track)); g_mixerRt->FillRoundedRectangle(&prbg, br);
                if (pk > 0.004f) {
                    D2D1_ROUNDED_RECT pr = D2D1::RoundedRect(D2D1::RectF(sx, sy + 8, sx + sw * std::min(1.0f, pk), sy + 10), 1, 1);
                    br->SetColor(ArgbToColor(pk > 0.90f ? danger : (pk > 0.70f ? warn : signal))); g_mixerRt->FillRoundedRectangle(&pr, br);
                }
            }
            D2D1_ELLIPSE th = D2D1::Ellipse(D2D1::Point2F(sx + sw * fv, sy + 2), 5.5f, 5.5f);
            br->SetColor(ArgbToColor(devRow->is_muted ? muted : faderMaster)); g_mixerRt->FillEllipse(&th, br);
            br->SetColor(ArgbToColor(card)); g_mixerRt->DrawEllipse(&th, br, 1.5f);
            wchar_t vbuf[16]; swprintf_s(vbuf, L"%d", (int)std::round(fv * 100.0f));
            DrawDWriteText(g_mixerRt, br, vbuf, D2D1::RectF(x + colW - 52, 124, x + colW - 16, 152), 13, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER, devRow->is_muted ? danger : fg);

            br->SetColor(ArgbToColor(hairline));
            g_mixerRt->DrawLine(D2D1::Point2F(x + 12, 164), D2D1::Point2F(x + colW - 12, 164), br, 1.0f);

            float ay = 172.0f;
            for (const auto* a : apps) {
                if (ay + 52 > cardBot - 4) break;
                IconEntry* ie = a->is_system_sounds ? nullptr : GetOrLoadAppIcon(a->pid, a->icon_key);
                ID2D1Bitmap* ib = EnsureD2DBitmap(g_mixerRt, ie, false);
                if (ib) g_mixerRt->DrawBitmap(ib, D2D1::RectF(x + 16, ay + 12, x + 40, ay + 36));
                else DrawDWriteText(g_mixerRt, br, a->is_system_sounds ? L"\xEA8F" : L"\xE8D6", D2D1::RectF(x + 16, ay + 12, x + 40, ay + 36), 16, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER, a->is_muted ? danger : dim);

                std::wstring at = Utf8ToWide(a->title);
                DrawDWriteText(g_mixerRt, br, at, D2D1::RectF(x + 48, ay + 4, x + colW - 56, ay + 24), 12.0f, ETM_TXT_ELLIPSIS | ETM_TXT_VCENTER | (a->is_active ? ETM_TXT_SEMIBOLD : 0), a->is_active ? fg : dim);
                wchar_t av[16]; swprintf_s(av, L"%d", (int)std::round(a->display_vol * 100.0f));
                DrawDWriteText(g_mixerRt, br, av, D2D1::RectF(x + colW - 52, ay + 4, x + colW - 16, ay + 24), 11, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER, a->is_muted ? danger : muted);

                float asx = x + 48, asw = colW - 64, asy = ay + 30;
                br->SetColor(ArgbToColor(detent));
                g_mixerRt->DrawLine(D2D1::Point2F(asx + asw * 0.25f, asy - 3), D2D1::Point2F(asx + asw * 0.25f, asy - 1), br, 1.0f);
                g_mixerRt->DrawLine(D2D1::Point2F(asx + asw * 0.50f, asy - 4), D2D1::Point2F(asx + asw * 0.50f, asy - 1), br, 1.0f);
                g_mixerRt->DrawLine(D2D1::Point2F(asx + asw * 0.75f, asy - 3), D2D1::Point2F(asx + asw * 0.75f, asy - 1), br, 1.0f);

                D2D1_ROUNDED_RECT atr = D2D1::RoundedRect(D2D1::RectF(asx, asy, asx + asw, asy + 4), 2, 2);
                br->SetColor(ArgbToColor(track)); g_mixerRt->FillRoundedRectangle(&atr, br);
                float afv = std::max(0.0f, std::min(1.0f, a->display_vol));
                if (afv > 0.0f) {
                    D2D1_ROUNDED_RECT afr = D2D1::RoundedRect(D2D1::RectF(asx, asy, asx + asw * afv, asy + 4), 2, 2);
                    br->SetColor(ArgbToColor(a->is_muted ? muted : faderApp)); g_mixerRt->FillRoundedRectangle(&afr, br);
                }
                if (g_mixerShowPeaks) {
                    float apk = std::max(a->peak_l, a->peak_r);
                    D2D1_ROUNDED_RECT apbg = D2D1::RoundedRect(D2D1::RectF(asx, asy + 8, asx + asw, asy + 10), 1, 1);
                    br->SetColor(ArgbToColor(track)); g_mixerRt->FillRoundedRectangle(&apbg, br);
                    if (apk > 0.004f) {
                        D2D1_ROUNDED_RECT apr = D2D1::RoundedRect(D2D1::RectF(asx, asy + 8, asx + asw * std::min(1.0f, apk), asy + 10), 1, 1);
                        br->SetColor(ArgbToColor(apk > 0.90f ? danger : (apk > 0.70f ? warn : signal))); g_mixerRt->FillRoundedRectangle(&apr, br);
                    }
                }
                D2D1_ELLIPSE ath = D2D1::Ellipse(D2D1::Point2F(asx + asw * afv, asy + 2), 5, 5);
                br->SetColor(ArgbToColor(a->is_muted ? muted : faderApp)); g_mixerRt->FillEllipse(&ath, br);
                br->SetColor(ArgbToColor(card)); g_mixerRt->DrawEllipse(&ath, br, 1.2f);
                ay += 52.0f;
            }
            x += colW + gap;
        }
        g_mixerRt->PopAxisAlignedClip();

        if (g_mixerMaxScrollX > 0.5f) {
            float totalW = W + g_mixerMaxScrollX;
            float trackW = W - 48.0f;
            float thumbW = std::max(48.0f, trackW * (W / totalW));
            float thumbX = 24.0f + (trackW - thumbW) * ((float)g_mixerScrollX / g_mixerMaxScrollX);
            D2D1_ROUNDED_RECT sb = D2D1::RoundedRect(D2D1::RectF(thumbX, H - 14.0f, thumbX + thumbW, H - 10.0f), 2.0f, 2.0f);
            br->SetColor(ArgbToColor(muted));
            g_mixerRt->FillRoundedRectangle(&sb, br);
        }
        br->Release();
    }
    if (g_mixerRt->EndDraw() == D2DERR_RECREATE_TARGET) {
        ClearIconTargetBitmaps(false, true);
        g_mixerRt->Release(); g_mixerRt = nullptr;
    }
    HDC dst = GetDC(g_mixerHwnd);
    if (dst) { BitBlt(dst, 0, 0, pw, ph, g_mixerMemDc, 0, 0, SRCCOPY); ReleaseDC(g_mixerHwnd, dst); }
}

static void HandleMixerPointer(float mx, float my, int kind, int wheelDelta) {
    for (const auto& cg : g_mixerCols) {
        if (mx < cg.x || mx > cg.x + cg.w) continue;
        // Find device row
        int dRowIdx = -1;
        std::vector<int> appRows;
        for (int i = 0; i < (int)g_mixerRows.size(); i++) {
            if (g_mixerRows[i].is_device && g_mixerRows[i].dev_idx == cg.devIdx) dRowIdx = i;
            else if (!g_mixerRows[i].is_device && g_mixerRows[i].dev_idx == cg.devIdx) appRows.push_back(i);
        }
        if (dRowIdx < 0) continue;
        const auto& d = g_mixerRows[dRowIdx];
        if (my >= 74 && my <= 106 && mx >= cg.x + cg.w - 38 && kind == 1) {
            EtmEvent ev = { ETM_EV_MIXER_ACTION, 3, d.dev_idx, -1, 0, 0, 0, 0 }; // set default
            PushEvent(ev); return;
        }
        if (my >= 118 && my <= 156) {
            if (kind == 1 && mx < cg.x + 42) {
                EtmEvent ev = { ETM_EV_MIXER_ACTION, 2, d.dev_idx, -1, 0, 0, 0, 0 }; // toggle mute
                PushEvent(ev); return;
            }
            if ((kind == 1 || (kind == 0 && g_mixerDragRow == dRowIdx)) && mx >= cg.x + 42) {
                float nv = (mx - (cg.x + 46)) / (cg.w - 102);
                nv = std::max(0.0f, std::min(1.0f, nv));
                g_mixerDragRow = dRowIdx;
                EtmEvent ev = { ETM_EV_MIXER_ACTION, 1, d.dev_idx, -1, 0, 0, nv, 0 };
                PushEvent(ev); return;
            }
            if (kind == 5) {
                float nv = std::max(0.0f, std::min(1.0f, d.display_vol + (wheelDelta > 0 ? 0.02f : -0.02f)));
                EtmEvent ev = { ETM_EV_MIXER_ACTION, 1, d.dev_idx, -1, 0, 0, nv, 0 };
                PushEvent(ev); return;
            }
        }
        float ay = 170.0f;
        for (int ri : appRows) {
            const auto& a = g_mixerRows[ri];
            if (my >= ay && my <= ay + 48) {
                if (kind == 1 && mx < cg.x + 40) {
                    EtmEvent ev = { ETM_EV_MIXER_ACTION, 2, a.dev_idx, a.sess_idx, 0, 0, 0, 0 };
                    PushEvent(ev); return;
                }
                if ((kind == 1 || (kind == 0 && g_mixerDragRow == ri)) && mx >= cg.x + 40) {
                    float nv = std::max(0.0f, std::min(1.0f, (mx - (cg.x + 44)) / (cg.w - 60)));
                    g_mixerDragRow = ri;
                    EtmEvent ev = { ETM_EV_MIXER_ACTION, 1, a.dev_idx, a.sess_idx, 0, 0, nv, 0 };
                    PushEvent(ev); return;
                }
                if (kind == 5) {
                    float nv = std::max(0.0f, std::min(1.0f, a.display_vol + (wheelDelta > 0 ? 0.02f : -0.02f)));
                    EtmEvent ev = { ETM_EV_MIXER_ACTION, 1, a.dev_idx, a.sess_idx, 0, 0, nv, 0 };
                    PushEvent(ev); return;
                }
            }
            ay += 50.0f;
        }
    }
    if (kind == 5 && g_mixerMaxScrollX > 0.5f) {
        g_mixerScrollX -= (wheelDelta > 0 ? 56 : -56);
        ClampMixerScroll(g_mixerLastViewW);
        RenderMixer();
    }
}

static LRESULT CALLBACK MixerWndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    float sc = (float)GetDpiForWindow(hWnd) / 96.0f; if (sc < 1.0f) sc = 1.0f;
    switch (msg) {
    case WM_PAINT: {
        PAINTSTRUCT ps; BeginPaint(hWnd, &ps); RenderMixer(); EndPaint(hWnd, &ps); return 0;
    }
    case WM_ERASEBKGND: return 1;
    case WM_SIZE: RenderMixer(); return 0;
    case WM_LBUTTONDBLCLK: {
        float mx = GET_X_LPARAM(lParam) / sc, my = GET_Y_LPARAM(lParam) / sc;
        for (const auto& cg : g_mixerCols) {
            if (mx >= cg.x && mx <= cg.x + cg.w && my >= 74 && my <= 122) {
                EtmEvent ev = { ETM_EV_MIXER_ACTION, 3, cg.devIdx, -1, 0, 0, 0, 0 };
                PushEvent(ev);
                return 0;
            }
        }
        return 0;
    }
    case WM_LBUTTONDOWN: SetCapture(hWnd); HandleMixerPointer(GET_X_LPARAM(lParam) / sc, GET_Y_LPARAM(lParam) / sc, 1, 0); return 0;
    case WM_MOUSEMOVE: if (g_mixerDragRow >= 0) HandleMixerPointer(GET_X_LPARAM(lParam) / sc, GET_Y_LPARAM(lParam) / sc, 0, 0); return 0;
    case WM_LBUTTONUP: g_mixerDragRow = -1; ReleaseCapture(); return 0;
    case WM_MOUSEWHEEL: {
        POINT pt = { GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam) }; ScreenToClient(hWnd, &pt);
        HandleMixerPointer(pt.x / sc, pt.y / sc, 5, GET_WHEEL_DELTA_WPARAM(wParam));
        return 0;
    }
    case WM_CLOSE: {
        UiMixerHide();
        EtmEvent ev = {}; ev.kind = ETM_EV_MIXER_CLOSE; PushEvent(ev);
        return 0;
    }
    }
    return DefWindowProcW(hWnd, msg, wParam, lParam);
}

void UiMixerShowOrToggle(int darkMode, int isRu) {
    if (g_headless) return;
    if (g_mixerVisible) { UiMixerHide(); return; }
    g_mixerDark = darkMode; g_mixerIsRu = isRu;
    if (!g_mixerHwnd) {
        WNDCLASSEXW wc = { sizeof(wc) };
        wc.style = CS_DBLCLKS;
        wc.lpfnWndProc = MixerWndProc; wc.hInstance = g_hInst;
        wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
        wc.lpszClassName = L"EarTrumpetMojoMixer";
        RegisterClassExW(&wc);
        float sc = UiGetTaskbarDpiScale();
        g_mixerHwnd = CreateWindowExW(0, wc.lpszClassName,
            isRu ? L"EarTrumpet Mojo — Микшер громкости" : L"EarTrumpet Mojo — Volume Mixer",
            WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT,
            (int)(1180 * sc), (int)(540 * sc), nullptr, nullptr, g_hInst, nullptr);
    }
    g_mixerScrollX = 0;
    BOOL dark = darkMode ? TRUE : FALSE;
    DwmSetWindowAttribute(g_mixerHwnd, 20, &dark, sizeof(dark));
    g_mixerVisible = true;
    ShowWindow(g_mixerHwnd, SW_SHOW);
    SetForegroundWindow(g_mixerHwnd);
    RenderMixer();
}

void UiMixerHide() {
    if (g_mixerHwnd) ShowWindow(g_mixerHwnd, SW_HIDE);
    g_mixerVisible = false;
    g_mixerDragRow = -1;
    if (!g_flyoutVisible) UiSetTickActive(0);
}

int UiMixerIsVisible() { return g_mixerVisible ? 1 : 0; }

void UiMixerUpdate(const EtmMixerRow* rows, int rowCount, int darkMode, int isRu, int showPeaks, uint32_t accentArgb) {
    g_mixerDark = darkMode; g_mixerIsRu = isRu; g_mixerShowPeaks = showPeaks; g_mixerAccent = accentArgb;
    g_mixerRows.assign(rows, rows + std::max(0, rowCount));
    if (g_mixerVisible) RenderMixer();
}

// =========================================================================
// Native Fluent Settings Window (D2D/DWrite Software Rendered)
// =========================================================================
struct SettingsHit {
    float x, y, w, h;
    int kind; // 1=setting(id,val), 2=hotkey(id), 3=action(id), 4=rule_del(idx)
    int id;
    int val;
};
static std::vector<SettingsHit> g_sHits;

static std::wstring FormatHotkey(int vk, int mods) {
    if (vk <= 0) return L"—";
    std::wstring s;
    if (mods & MOD_CONTROL) s += L"Ctrl+";
    if (mods & MOD_ALT) s += L"Alt+";
    if (mods & MOD_SHIFT) s += L"Shift+";
    if (mods & MOD_WIN) s += L"Win+";
    UINT scan = MapVirtualKeyW((UINT)vk, MAPVK_VK_TO_VSC);
    wchar_t name[64] = {};
    if (GetKeyNameTextW((LONG)(scan << 16), name, 64) > 0) s += name;
    else { wchar_t b[16]; swprintf_s(b, L"0x%02X", vk); s += b; }
    return s;
}

static void RenderSettings() {
    if (!g_settingsHwnd || !g_settingsVisible) return;
    RECT cr = {}; GetClientRect(g_settingsHwnd, &cr);
    int pw = cr.right - cr.left, ph = cr.bottom - cr.top;
    if (pw < 10 || ph < 10) return;
    float sc = (float)GetDpiForWindow(g_settingsHwnd) / 96.0f; if (sc < 1.0f) sc = 1.0f;
    if (!EnsureDibSurface(g_settingsHwnd, pw, ph, g_settingsMemDc, g_settingsDib, g_settingsOldBmp, nullptr, g_settingsPixW, g_settingsPixH, g_settingsRt, false)) return;

    bool ru = (g_snap.lang_mode == 1) || (g_snap.lang_mode == 0 && PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_RUSSIAN);
    float W = pw / sc, H = ph / sc;
    // Unslopped Graphite Studio Console ramp
    uint32_t bg = g_settingsDark ? 0xFF141415 : 0xFFF6F6F7;
    uint32_t card = g_settingsDark ? 0xFF19191B : 0xFFFFFFFF;
    uint32_t border = g_settingsDark ? 0x14EDEDED : 0x14171717;
    uint32_t fg = g_settingsDark ? 0xFFEDEDED : 0xFF171717;
    uint32_t dim = g_settingsDark ? 0xFFA1A1A6 : 0xFF525252;
    uint32_t muted = g_settingsDark ? 0xFF7D7D84 : 0xFF737373;
    uint32_t pill = g_settingsDark ? 0xFF232325 : 0xFFEEEEF0;
    uint32_t selBg = g_settingsDark ? 0xFFEDEDED : 0xFF171717;
    uint32_t selFg = g_settingsDark ? 0xFF141415 : 0xFFFFFFFF;
    uint32_t signal = g_settingsDark ? 0xFF4CC38A : 0xFF16A34A;
    uint32_t dangerBg = g_settingsDark ? 0xFF2A1819 : 0xFFFEF2F2;
    uint32_t dangerFg = g_settingsDark ? 0xFFE5484D : 0xFFDC2626;

    RECT brc = { 0, 0, pw, ph };
    g_settingsRt->BindDC(g_settingsMemDc, &brc);
    g_settingsRt->BeginDraw();
    g_settingsRt->SetTransform(D2D1::Matrix3x2F::Scale(sc, sc));
    g_settingsRt->Clear(ArgbToColor(bg));

    ID2D1SolidColorBrush* br = nullptr;
    g_settingsRt->CreateSolidColorBrush(D2D1::ColorF(1, 1, 1, 1), &br);
    g_sHits.clear();

    auto drawSegRow = [&](float& y, const wchar_t* label, int settingId, int curVal, std::vector<std::pair<int, const wchar_t*>> opts) {
        D2D1_ROUNDED_RECT cr2 = D2D1::RoundedRect(D2D1::RectF(24, y, W - 24, y + 40), 8, 8);
        br->SetColor(ArgbToColor(card)); g_settingsRt->FillRoundedRectangle(&cr2, br);
        br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&cr2, br, 1);
        DrawDWriteText(g_settingsRt, br, label, D2D1::RectF(36, y, W * 0.48f, y + 40), 12.5f, ETM_TXT_VCENTER, fg);
        float totalW = W * 0.46f;
        float bx = W - 32 - totalW;
        float ow = totalW / (float)opts.size();
        for (size_t i = 0; i < opts.size(); i++) {
            float ox = bx + i * ow + 2;
            float iw = ow - 4;
            D2D1_ROUNDED_RECT orr = D2D1::RoundedRect(D2D1::RectF(ox, y + 8, ox + iw, y + 32), 6, 6);
            bool sel = (opts[i].first == curVal);
            br->SetColor(ArgbToColor(sel ? selBg : pill)); g_settingsRt->FillRoundedRectangle(&orr, br);
            DrawDWriteText(g_settingsRt, br, opts[i].second, D2D1::RectF(ox, y + 8, ox + iw, y + 32), 11.5f, ETM_TXT_CENTER | ETM_TXT_VCENTER | (sel ? ETM_TXT_SEMIBOLD : 0), sel ? selFg : dim);
            g_sHits.push_back({ ox, y + 8, iw, 24, 1, settingId, opts[i].first });
        }
        y += 44;
    };

    auto drawToggle = [&](float& y, const wchar_t* label, int settingId, int val) {
        D2D1_ROUNDED_RECT cr2 = D2D1::RoundedRect(D2D1::RectF(24, y, W - 24, y + 40), 8, 8);
        br->SetColor(ArgbToColor(card)); g_settingsRt->FillRoundedRectangle(&cr2, br);
        br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&cr2, br, 1);
        DrawDWriteText(g_settingsRt, br, label, D2D1::RectF(36, y, W - 88, y + 40), 12.5f, ETM_TXT_VCENTER, fg);
        float tx = W - 76, ty = y + 10;
        D2D1_ROUNDED_RECT tr = D2D1::RoundedRect(D2D1::RectF(tx, ty, tx + 36, ty + 20), 10, 10);
        br->SetColor(ArgbToColor(val ? signal : pill)); g_settingsRt->FillRoundedRectangle(&tr, br);
        if (!val) { br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&tr, br, 1); }
        D2D1_ELLIPSE kn = D2D1::Ellipse(D2D1::Point2F(val ? tx + 26 : tx + 10, ty + 10), 6.5f, 6.5f);
        br->SetColor(ArgbToColor(val ? 0xFF0E1412 : dim)); g_settingsRt->FillEllipse(&kn, br);
        g_sHits.push_back({ tx - 12, y, 64, 40, 1, settingId, val ? 0 : 1 });
        y += 44;
    };

    if (br) {
        float y = 20.0f - (float)g_settingsScrollY;
        DrawDWriteText(g_settingsRt, br, ru ? L"Настройки" : L"Settings", D2D1::RectF(24, y, W - 24, y + 28), 20, ETM_TXT_SEMIBOLD, fg);
        y += 28;
        DrawDWriteText(g_settingsRt, br, L"EarTrumpet Mojo · v1.0 · x64 · Mojo 1.4.0", D2D1::RectF(24, y, W - 24, y + 20), 11, ETM_TXT_MONO, muted);
        y += 32;

        drawSegRow(y, ru ? L"Тема" : L"Theme", 1, g_snap.theme_mode, { {0, ru ? L"Авто" : L"Auto"}, {1, ru ? L"Тёмная" : L"Dark"}, {2, ru ? L"Светлая" : L"Light"} });
        drawSegRow(y, ru ? L"Фон окна" : L"Backdrop", 2, g_snap.backdrop_mode, { {0, L"Acrylic"}, {1, L"Mica"}, {2, ru ? L"Сплошн." : L"Solid"} });
        drawSegRow(y, ru ? L"Язык" : L"Language", 3, g_snap.lang_mode, { {0, ru ? L"Авто" : L"Auto"}, {1, L"Ru"}, {2, L"En"} });
        drawSegRow(y, ru ? L"Кривая громкости" : L"Volume curve", 4, g_snap.volume_curve, { {0, L"Lin"}, {1, L"Log"}, {2, L"Cubic"} });
        drawSegRow(y, ru ? L"Индикация уровня" : L"Level readout", 11, g_snap.readout_mode, { {0, L"0–100"}, {1, ru ? L"dB (изм.)" : L"dB (drag)"}, {2, ru ? L"Всегда dB" : L"Always dB"} });
        drawSegRow(y, ru ? L"Иконка в трее" : L"Tray icon", 5, g_snap.tray_icon_style, { {0, ru ? L"Систем." : L"System"}, {1, ru ? L"Бейдж %" : L"Badge %"}, {2, L"Classic"} });

        y += 12;
        drawToggle(y, ru ? L"Колёсико над иконкой в трее" : L"Scroll wheel over tray icon", 6, g_snap.scroll_tray);
        drawToggle(y, ru ? L"Глобальное колёсико мыши" : L"Global scroll wheel volume", 7, g_snap.scroll_global);
        drawToggle(y, ru ? L"Стерео пик-метры (L/R + hold)" : L"Stereo peak meters (L/R + hold)", 8, g_snap.show_peak_meters);
        drawToggle(y, ru ? L"Показывать скрытые приложения" : L"Show hidden apps", 9, g_snap.show_hidden);
        drawToggle(y, ru ? L"Запуск вместе с Windows" : L"Start with Windows", 10, g_snap.autostart);

        y += 16;
        DrawDWriteText(g_settingsRt, br, ru ? L"Горячие клавиши" : L"Hotkeys", D2D1::RectF(24, y, W - 24, y + 20), 12.5f, ETM_TXT_SEMIBOLD, fg);
        y += 24;
        const wchar_t* hkNamesRu[9] = { L"Открыть Flyout", L"Открыть Микшер", L"Открыть Настройки", L"Mute вывод", L"Mute микрофон", L"Громкость +", L"Громкость −", L"Абс. громкость +", L"Абс. громкость −" };
        const wchar_t* hkNamesEn[9] = { L"Toggle Flyout", L"Toggle Mixer", L"Open Settings", L"Mute Output", L"Mute Microphone", L"Volume Up", L"Volume Down", L"Absolute Vol +", L"Absolute Vol −" };
        for (int i = 0; i < 9; i++) {
            int hkId = i + 1;
            D2D1_ROUNDED_RECT cr2 = D2D1::RoundedRect(D2D1::RectF(24, y, W - 24, y + 36), 8, 8);
            br->SetColor(ArgbToColor(card)); g_settingsRt->FillRoundedRectangle(&cr2, br);
            br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&cr2, br, 1);
            DrawDWriteText(g_settingsRt, br, ru ? hkNamesRu[i] : hkNamesEn[i], D2D1::RectF(36, y, W - 208, y + 36), 12, ETM_TXT_VCENTER, fg);
            bool cap = (g_captureHkId == hkId);
            std::wstring hkTxt = cap ? (ru ? L"Нажми клавиши" : L"Press keys") : FormatHotkey(g_snap.hk_vk[i], g_snap.hk_mods[i]);
            D2D1_ROUNDED_RECT br2 = D2D1::RoundedRect(D2D1::RectF(W - 196, y + 6, W - 32, y + 30), 4, 4);
            br->SetColor(ArgbToColor(cap ? selBg : pill)); g_settingsRt->FillRoundedRectangle(&br2, br);
            br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&br2, br, 1);
            DrawDWriteText(g_settingsRt, br, hkTxt, D2D1::RectF(W - 196, y + 6, W - 32, y + 30), 11, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER, cap ? selFg : dim);
            g_sHits.push_back({ W - 196, y + 6, 164, 24, 2, hkId, 0 });
            y += 40;
        }

        y += 16;
        DrawDWriteText(g_settingsRt, br, ru ? L"Правила приложений" : L"Saved app rules", D2D1::RectF(24, y, W - 24, y + 20), 12.5f, ETM_TXT_SEMIBOLD, fg);
        y += 24;
        if (g_rules.empty()) {
            DrawDWriteText(g_settingsRt, br, ru ? L"Пока пусто — ПКМ по приложению во Flyout" : L"Empty — right-click an app in Flyout", D2D1::RectF(24, y, W - 24, y + 24), 12, 0, muted);
            y += 28;
        } else {
            for (int i = 0; i < (int)g_rules.size(); i++) {
                D2D1_ROUNDED_RECT cr2 = D2D1::RoundedRect(D2D1::RectF(24, y, W - 24, y + 36), 8, 8);
                br->SetColor(ArgbToColor(card)); g_settingsRt->FillRoundedRectangle(&cr2, br);
                br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&cr2, br, 1);
                std::wstring rl = Utf8ToWide(g_rules[i].label) + L"  ·  " + Utf8ToWide(g_rules[i].detail);
                DrawDWriteText(g_settingsRt, br, rl, D2D1::RectF(36, y, W - 96, y + 36), 12, ETM_TXT_VCENTER | ETM_TXT_ELLIPSIS, fg);
                D2D1_ROUNDED_RECT dr = D2D1::RoundedRect(D2D1::RectF(W - 88, y + 6, W - 32, y + 30), 6, 6);
                br->SetColor(ArgbToColor(dangerBg)); g_settingsRt->FillRoundedRectangle(&dr, br);
                DrawDWriteText(g_settingsRt, br, ru ? L"Удал." : L"Del", D2D1::RectF(W - 88, y + 6, W - 32, y + 30), 11, ETM_TXT_CENTER | ETM_TXT_VCENTER, dangerFg);
                g_sHits.push_back({ W - 88, y + 6, 56, 24, 4, i, 0 });
                y += 40;
            }
        }

        y += 12;
        auto drawActionBtn = [&](float bx, float bw, const wchar_t* text, int actId) {
            D2D1_ROUNDED_RECT br2 = D2D1::RoundedRect(D2D1::RectF(bx, y, bx + bw, y + 36), 8, 8);
            br->SetColor(ArgbToColor(pill)); g_settingsRt->FillRoundedRectangle(&br2, br);
            br->SetColor(ArgbToColor(border)); g_settingsRt->DrawRoundedRectangle(&br2, br, 1);
            DrawDWriteText(g_settingsRt, br, text, D2D1::RectF(bx, y, bx + bw, y + 36), 12, ETM_TXT_CENTER | ETM_TXT_VCENTER, fg);
            g_sHits.push_back({ bx, y, bw, 36, 3, actId, 0 });
        };
        float bw = (W - 64) / 3.0f;
        drawActionBtn(24, bw, ru ? L"Экспорт диагн." : L"Diagnostics", 1);
        drawActionBtn(32 + bw, bw, ru ? L"Папка конфига" : L"Config folder", 2);
        drawActionBtn(40 + bw * 2, bw, ru ? L"Сбросить скрытые" : L"Unhide all", 3);
        br->Release();
    }
    if (g_settingsRt->EndDraw() == D2DERR_RECREATE_TARGET) {
        g_settingsRt->Release(); g_settingsRt = nullptr;
    }
    HDC dst = GetDC(g_settingsHwnd);
    if (dst) { BitBlt(dst, 0, 0, pw, ph, g_settingsMemDc, 0, 0, SRCCOPY); ReleaseDC(g_settingsHwnd, dst); }
}

static LRESULT CALLBACK SettingsWndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    float sc = (float)GetDpiForWindow(hWnd) / 96.0f; if (sc < 1.0f) sc = 1.0f;
    switch (msg) {
    case WM_PAINT: {
        PAINTSTRUCT ps; BeginPaint(hWnd, &ps); RenderSettings(); EndPaint(hWnd, &ps); return 0;
    }
    case WM_ERASEBKGND: return 1;
    case WM_SIZE: RenderSettings(); return 0;
    case WM_MOUSEWHEEL:
        g_settingsScrollY = std::max(0, std::min(760, g_settingsScrollY - (GET_WHEEL_DELTA_WPARAM(wParam) > 0 ? 48 : -48)));
        RenderSettings();
        return 0;
    case WM_LBUTTONDOWN: {
        float mx = GET_X_LPARAM(lParam) / sc, my = GET_Y_LPARAM(lParam) / sc;
        g_captureHkId = 0;
        for (const auto& h : g_sHits) {
            if (mx >= h.x && mx <= h.x + h.w && my >= h.y && my <= h.y + h.h) {
                if (h.kind == 1) {
                    EtmEvent ev = { ETM_EV_SETTINGS_CHANGED, h.id, h.val, 0, 0, 0, 0, 0 };
                    PushEvent(ev);
                } else if (h.kind == 2) {
                    g_captureHkId = h.id;
                    RenderSettings();
                } else if (h.kind == 3) {
                    EtmEvent ev = { ETM_EV_SETTINGS_ACTION, h.id, 0, 0, 0, 0, 0, 0 };
                    PushEvent(ev);
                } else if (h.kind == 4) {
                    EtmEvent ev = { ETM_EV_RULE_DELETE, h.id, 0, 0, 0, 0, 0, 0 };
                    PushEvent(ev);
                }
                return 0;
            }
        }
        RenderSettings();
        return 0;
    }
    case WM_KEYDOWN:
    case WM_SYSKEYDOWN: {
        if (g_captureHkId != 0) {
            UINT vk = (UINT)wParam;
            if (vk == VK_CONTROL || vk == VK_SHIFT || vk == VK_MENU || vk == VK_LWIN || vk == VK_RWIN) return 0;
            int mods = 0;
            if (GetKeyState(VK_CONTROL) & 0x8000) mods |= MOD_CONTROL;
            if (GetKeyState(VK_MENU) & 0x8000) mods |= MOD_ALT;
            if (GetKeyState(VK_SHIFT) & 0x8000) mods |= MOD_SHIFT;
            if ((GetKeyState(VK_LWIN) & 0x8000) || (GetKeyState(VK_RWIN) & 0x8000)) mods |= MOD_WIN;
            int id = g_captureHkId;
            g_captureHkId = 0;
            if (vk == VK_ESCAPE) { vk = 0; mods = 0; }
            EtmEvent ev = { ETM_EV_SETTINGS_HOTKEY, id, (int32_t)vk, mods, 0, 0, 0, 0 };
            PushEvent(ev);
            RenderSettings();
            return 0;
        }
        break;
    }
    case WM_CLOSE:
        g_settingsVisible = false;
        g_captureHkId = 0;
        ShowWindow(hWnd, SW_HIDE);
        return 0;
    }
    return DefWindowProcW(hWnd, msg, wParam, lParam);
}

void UiSettingsShowOrFocus(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int ruleCount, int darkMode, uint32_t accentArgb) {
    if (g_headless) return;
    UiSettingsUpdate(snap, rules, ruleCount, darkMode, accentArgb);
    if (!g_settingsHwnd) {
        WNDCLASSEXW wc = { sizeof(wc) };
        wc.lpfnWndProc = SettingsWndProc; wc.hInstance = g_hInst;
        wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
        wc.lpszClassName = L"EarTrumpetMojoSettings";
        RegisterClassExW(&wc);
        float sc = UiGetTaskbarDpiScale();
        bool ru = (g_snap.lang_mode == 1) || (g_snap.lang_mode == 0 && PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_RUSSIAN);
        g_settingsHwnd = CreateWindowExW(0, wc.lpszClassName, ru ? L"EarTrumpet Mojo — Настройки" : L"EarTrumpet Mojo — Settings",
            WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT,
            (int)(640 * sc), (int)(740 * sc), nullptr, nullptr, g_hInst, nullptr);
    }
    bool ruTitle = (g_snap.lang_mode == 1) || (g_snap.lang_mode == 0 && PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_RUSSIAN);
    SetWindowTextW(g_settingsHwnd, ruTitle ? L"EarTrumpet Mojo — Настройки" : L"EarTrumpet Mojo — Settings");
    BOOL dark = darkMode ? TRUE : FALSE;
    DwmSetWindowAttribute(g_settingsHwnd, 20, &dark, sizeof(dark));
    g_settingsVisible = true;
    ShowWindow(g_settingsHwnd, SW_SHOW);
    SetForegroundWindow(g_settingsHwnd);
    RenderSettings();
}

void UiSettingsUpdate(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int ruleCount, int darkMode, uint32_t accentArgb) {
    if (snap) g_snap = *snap;
    g_rules.assign(rules, rules + std::max(0, ruleCount));
    g_settingsDark = darkMode;
    g_settingsAccent = accentArgb;
    if (g_settingsVisible) RenderSettings();
}

int UiSettingsIsVisible() { return g_settingsVisible ? 1 : 0; }

int UiInit(HINSTANCE hInst) {
    (void)hInst;
    if (FAILED(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, &g_d2d))) return -1;
    if (FAILED(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), (IUnknown**)&g_dw))) return -1;
    DetectGlyphFont();
    return 0;
}

void UiShutdown() {
    UiSetGlobalWheelHook(0);
    UiSetTickActive(0);
    if (g_trayCreated) PushTrayData(NIM_DELETE);
    if (g_trayIcon) { DestroyIcon(g_trayIcon); g_trayIcon = nullptr; }
    RegisterTrayRawMouse(false);
    ClearAllIcons();
    for (auto& kv : g_fmtCache) kv.second->Release();
    g_fmtCache.clear();
    if (g_flyoutRt) { g_flyoutRt->Release(); g_flyoutRt = nullptr; }
    if (g_mixerRt) { g_mixerRt->Release(); g_mixerRt = nullptr; }
    if (g_settingsRt) { g_settingsRt->Release(); g_settingsRt = nullptr; }
    if (g_flyoutMemDc) { if (g_flyoutOldBmp) SelectObject(g_flyoutMemDc, g_flyoutOldBmp); if (g_flyoutDib) DeleteObject(g_flyoutDib); DeleteDC(g_flyoutMemDc); g_flyoutMemDc = nullptr; }
    if (g_mixerMemDc) { if (g_mixerOldBmp) SelectObject(g_mixerMemDc, g_mixerOldBmp); if (g_mixerDib) DeleteObject(g_mixerDib); DeleteDC(g_mixerMemDc); g_mixerMemDc = nullptr; }
    if (g_settingsMemDc) { if (g_settingsOldBmp) SelectObject(g_settingsMemDc, g_settingsOldBmp); if (g_settingsDib) DeleteObject(g_settingsDib); DeleteDC(g_settingsMemDc); g_settingsMemDc = nullptr; }
    if (g_flyoutHwnd) { DestroyWindow(g_flyoutHwnd); g_flyoutHwnd = nullptr; }
    if (g_mixerHwnd) { DestroyWindow(g_mixerHwnd); g_mixerHwnd = nullptr; }
    if (g_settingsHwnd) { DestroyWindow(g_settingsHwnd); g_settingsHwnd = nullptr; }
    if (g_dw) { g_dw->Release(); g_dw = nullptr; }
    if (g_d2d) { g_d2d->Release(); g_d2d = nullptr; }
}
