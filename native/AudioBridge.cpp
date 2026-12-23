#include "bridge_internal.h"

HINSTANCE g_hInst = nullptr;
HWND g_msgHwnd = nullptr;
std::atomic<bool> g_headless{ false };
std::atomic<bool> g_audioDirty{ false };
std::atomic<bool> g_inAudioRefresh{ false };
std::atomic<int64_t> g_lastSelfAudioWriteMs{ 0 };
UINT g_wmTaskbarCreated = 0;
UINT g_wmWake = 0;

static HANDLE g_singleMutex = nullptr;
static std::mutex g_evMtx;
static std::deque<EtmEvent> g_evQueue;
static std::atomic<bool> g_quitReq{ false };
static std::vector<std::string> g_cliArgs;
static bool g_comInited = false;
static int g_lastSysLight = -1;
static uint32_t g_lastAccentArgb = 0;
static std::atomic<int64_t> g_lastDirtyPushMs{ 0 };

std::string WideToUtf8(const wchar_t* w, int len) {
    if (!w || len == 0) return "";
    int needed = WideCharToMultiByte(CP_UTF8, 0, w, len, nullptr, 0, nullptr, nullptr);
    if (needed <= 0) return "";
    std::string out((size_t)needed, '\0');
    WideCharToMultiByte(CP_UTF8, 0, w, len, &out[0], needed, nullptr, nullptr);
    if (len == -1 && !out.empty() && out.back() == '\0') out.pop_back();
    return out;
}

std::wstring Utf8ToWide(const char* s, int len) {
    if (!s || len == 0) return L"";
    int needed = MultiByteToWideChar(CP_UTF8, 0, s, len, nullptr, 0);
    if (needed <= 0) return L"";
    std::wstring out((size_t)needed, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s, len, &out[0], needed);
    if (len == -1 && !out.empty() && out.back() == L'\0') out.pop_back();
    return out;
}

void CopyUtf8(char* dst, int dstSize, const std::string& src) {
    if (!dst || dstSize <= 0) return;
    size_t n = std::min(src.size(), (size_t)(dstSize - 1));
    if (n > 0) memcpy(dst, src.data(), n);
    dst[n] = '\0';
}

void PostWakeMessage() {
    if (g_msgHwnd && g_wmWake) {
        PostMessageW(g_msgHwnd, g_wmWake, 0, 0);
    }
}

void PushEvent(const EtmEvent& ev) {
    {
        std::lock_guard<std::mutex> lk(g_evMtx);
        // Coalesce consecutive move/dirty events so queues never bloat
        if (ev.kind == ETM_EV_AUDIO_DIRTY) {
            for (const auto& q : g_evQueue) {
                if (q.kind == ETM_EV_AUDIO_DIRTY) return;
            }
        } else if (ev.kind == ETM_EV_FLYOUT_POINTER && ev.arg0 == ETM_PTR_MOVE && !g_evQueue.empty()) {
            if (g_evQueue.back().kind == ETM_EV_FLYOUT_POINTER && g_evQueue.back().arg0 == ETM_PTR_MOVE) {
                g_evQueue.back() = ev;
                return;
            }
        }
        g_evQueue.push_back(ev);
    }
    PostWakeMessage();
}

void DrainEventKind(int kind) {
    std::lock_guard<std::mutex> lk(g_evMtx);
    for (auto it = g_evQueue.begin(); it != g_evQueue.end(); ) {
        if (it->kind == kind) it = g_evQueue.erase(it);
        else ++it;
    }
}

void SignalAudioDirty() {
    if (g_inAudioRefresh.load()) return;
    int64_t now = (int64_t)GetTickCount64();
    int64_t prev = g_lastDirtyPushMs.load();
    if (now - prev < 150) return;
    g_lastDirtyPushMs.store(now);
    bool expected = false;
    if (g_audioDirty.compare_exchange_strong(expected, true)) {
        EtmEvent ev = {};
        ev.kind = ETM_EV_AUDIO_DIRTY;
        PushEvent(ev);
    }
}

static void ParseCliArgs() {
    g_cliArgs.clear();
    int argc = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (argv) {
        for (int i = 0; i < argc; i++) {
            g_cliArgs.push_back(WideToUtf8(argv[i]));
        }
        LocalFree(argv);
    }
}

static LRESULT CALLBACK MsgWndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    if (msg == g_wmWake) return 0;
    if (msg == g_wmTaskbarCreated && g_wmTaskbarCreated != 0) {
        UiTrayEnsureRecreated();
        EtmEvent ev = {}; ev.kind = ETM_EV_TASKBAR_CREATED; PushEvent(ev);
        return 0;
    }
    if (UiHandleTrayMsg(hWnd, msg, wParam, lParam)) return 0;

    switch (msg) {
    case WM_HOTKEY: {
        EtmEvent ev = {};
        ev.kind = ETM_EV_HOTKEY;
        ev.arg0 = (int32_t)wParam;
        PushEvent(ev);
        return 0;
    }
    case WM_SETTINGCHANGE: {
        if (lParam != 0) {
            const wchar_t* s = (const wchar_t*)lParam;
            if (wcscmp(s, L"ImmersiveColorSet") != 0 &&
                wcscmp(s, L"WindowsThemeElement") != 0 &&
                wcscmp(s, L"AppsUseLightTheme") != 0) {
                return 0;
            }
        }
        // fall through
    }
    case WM_THEMECHANGED:
    case WM_DWMCOLORIZATIONCOLORCHANGED: {
        int light = etm_is_system_light_theme();
        uint32_t acc = etm_get_accent_argb();
        if (light != g_lastSysLight || acc != g_lastAccentArgb) {
            g_lastSysLight = light;
            g_lastAccentArgb = acc;
            EtmEvent ev = {};
            ev.kind = ETM_EV_THEME_CHANGED;
            ev.arg0 = light;
            ev.arg1 = (int32_t)acc;
            PushEvent(ev);
        }
        return 0;
    }
    case WM_DESTROY:
        g_quitReq = true;
        return 0;
    }
    return DefWindowProcW(hWnd, msg, wParam, lParam);
}

BOOL APIENTRY DllMain(HMODULE hMod, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_hInst = hMod;
        DisableThreadLibraryCalls(hMod);
    }
    return TRUE;
}

extern "C" {

ETM_API int32_t etm_init(int32_t headless) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    g_headless = (headless != 0);
    g_quitReq = false;
    ParseCliArgs();

    if (!g_hInst) g_hInst = GetModuleHandleW(nullptr);
    HRESULT hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    g_comInited = SUCCEEDED(hr);

    g_wmTaskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
    g_wmWake = RegisterWindowMessageW(L"EarTrumpetMojoWake");

    if (!g_headless) {
        WNDCLASSEXW wc = { sizeof(wc) };
        wc.lpfnWndProc = MsgWndProc;
        wc.hInstance = g_hInst;
        wc.lpszClassName = L"EarTrumpetMojoMsg";
        RegisterClassExW(&wc);
        g_msgHwnd = CreateWindowExW(WS_EX_TOOLWINDOW, wc.lpszClassName, L"", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr, g_hInst, nullptr);
        g_lastSysLight = etm_is_system_light_theme();
        g_lastAccentArgb = etm_get_accent_argb();
    }

    if (UiInit(g_hInst) != 0) return -2;
    if (AudioCoreInit() != 0) return -3;
    return 0;
}

ETM_API void etm_shutdown(void) {
    UiShutdown();
    AudioCoreShutdown();
    if (g_msgHwnd) { DestroyWindow(g_msgHwnd); g_msgHwnd = nullptr; }
    if (g_singleMutex) { ReleaseMutex(g_singleMutex); CloseHandle(g_singleMutex); g_singleMutex = nullptr; }
    if (g_comInited) { CoUninitialize(); g_comInited = false; }
}

ETM_API int32_t etm_take_single_instance(const char* mutex_name) {
    if (!mutex_name) return 1;
    std::wstring wm = Utf8ToWide(mutex_name);
    g_singleMutex = CreateMutexW(nullptr, TRUE, wm.c_str());
    if (!g_singleMutex) return 0;
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        CloseHandle(g_singleMutex);
        g_singleMutex = nullptr;
        return 0;
    }
    return 1;
}

ETM_API int32_t etm_poll_event(EtmEvent* out_ev, int32_t timeout_ms) {
    if (!out_ev) return -1;
    memset(out_ev, 0, sizeof(*out_ev));

    auto tryPop = [&]() -> bool {
        std::lock_guard<std::mutex> lk(g_evMtx);
        if (!g_evQueue.empty()) {
            *out_ev = g_evQueue.front();
            g_evQueue.pop_front();
            return true;
        }
        return false;
    };

    if (g_quitReq) return -1;

    // Pump any pending Win32 messages first
    MSG msg;
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
        if (msg.message == WM_QUIT) { g_quitReq = true; return -1; }
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    if (tryPop()) return 1;
    if (g_quitReq) return -1;
    if (timeout_ms <= 0) return 0;

    DWORD waitRes = MsgWaitForMultipleObjectsEx(0, nullptr, (DWORD)timeout_ms, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    if (waitRes == WAIT_OBJECT_0) {
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT) { g_quitReq = true; return -1; }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
    if (tryPop()) return 1;
    if (g_quitReq) return -1;
    return 0;
}

ETM_API void etm_request_quit(void) {
    g_quitReq = true;
    PostWakeMessage();
}

ETM_API void etm_set_tick_active(int32_t active) { UiSetTickActive(active); }

ETM_API int32_t etm_is_system_light_theme(void) {
    DWORD val = 0, sz = sizeof(val);
    if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
        L"SystemUsesLightTheme", RRF_RT_REG_DWORD, nullptr, &val, &sz) == ERROR_SUCCESS) {
        return val != 0 ? 1 : 0;
    }
    return 0;
}

ETM_API uint32_t etm_get_accent_argb(void) {
    DWORD val = 0, sz = sizeof(val);
    if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\DWM",
        L"AccentColor", RRF_RT_REG_DWORD, nullptr, &val, &sz) == ERROR_SUCCESS) {
        // Registry stores ABGR
        uint32_t r = val & 0xFF;
        uint32_t g = (val >> 8) & 0xFF;
        uint32_t b = (val >> 16) & 0xFF;
        return 0xFF000000u | (r << 16) | (g << 8) | b;
    }
    return 0xFF60CDFFu;
}

ETM_API int32_t etm_is_windows_ru(void) {
    return (PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_RUSSIAN) ? 1 : 0;
}

ETM_API int32_t etm_get_win_build(void) {
    DWORD build = 0;
    wchar_t buf[32] = {};
    DWORD sz = sizeof(buf);
    if (RegGetValueW(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion",
        L"CurrentBuildNumber", RRF_RT_REG_SZ, nullptr, buf, &sz) == ERROR_SUCCESS) {
        build = (DWORD)_wtoi(buf);
    }
    return (int32_t)build;
}

ETM_API int32_t etm_get_animations_enabled(void) {
    ANIMATIONINFO ai = { sizeof(ai) };
    if (SystemParametersInfoW(SPI_GETANIMATION, sizeof(ai), &ai, 0)) {
        return ai.iMinAnimate != 0 ? 1 : 0;
    }
    return 1;
}

ETM_API int32_t etm_get_appdata_dir(char* out_buf, int32_t buf_len) {
    wchar_t path[MAX_PATH] = {};
    if (SUCCEEDED(SHGetFolderPathW(nullptr, CSIDL_APPDATA, nullptr, 0, path))) {
        std::string s = WideToUtf8(path) + "\\EarTrumpetMojo";
        CreateDirectoryW(Utf8ToWide(s.c_str()).c_str(), nullptr);
        CopyUtf8(out_buf, buf_len, s);
        return (int32_t)s.size();
    }
    return -1;
}

ETM_API int32_t etm_get_exe_dir(char* out_buf, int32_t buf_len) {
    wchar_t path[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, path, MAX_PATH);
    wchar_t* slash = wcsrchr(path, L'\\');
    if (slash) *slash = 0;
    std::string s = WideToUtf8(path);
    CopyUtf8(out_buf, buf_len, s);
    return (int32_t)s.size();
}

ETM_API int32_t etm_get_autostart(void) {
    wchar_t buf[MAX_PATH] = {};
    DWORD sz = sizeof(buf);
    return (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
        L"EarTrumpetMojo", RRF_RT_REG_SZ, nullptr, buf, &sz) == ERROR_SUCCESS) ? 1 : 0;
}

ETM_API int32_t etm_set_autostart(int32_t enable) {
    HKEY hk = nullptr;
    if (RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", 0, KEY_SET_VALUE, &hk) != ERROR_SUCCESS) return -1;
    LSTATUS st;
    if (enable) {
        wchar_t exe[MAX_PATH] = {};
        GetModuleFileNameW(nullptr, exe, MAX_PATH);
        std::wstring q = L"\"" + std::wstring(exe) + L"\"";
        st = RegSetValueExW(hk, L"EarTrumpetMojo", 0, REG_SZ, (const BYTE*)q.c_str(), (DWORD)((q.size() + 1) * sizeof(wchar_t)));
    } else {
        st = RegDeleteValueW(hk, L"EarTrumpetMojo");
        if (st == ERROR_FILE_NOT_FOUND) st = ERROR_SUCCESS;
    }
    RegCloseKey(hk);
    return st == ERROR_SUCCESS ? 0 : -1;
}

ETM_API void etm_write_stdout(const char* utf8_text) {
    if (!utf8_text) return;
    HANDLE ho = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD ftype = (ho && ho != INVALID_HANDLE_VALUE) ? GetFileType(ho) : FILE_TYPE_UNKNOWN;
    if (ftype == FILE_TYPE_PIPE || ftype == FILE_TYPE_DISK) {
        DWORD written = 0;
        WriteFile(ho, utf8_text, (DWORD)strlen(utf8_text), &written, nullptr);
        return;
    }
    if (AttachConsole(ATTACH_PARENT_PROCESS)) {
        ho = GetStdHandle(STD_OUTPUT_HANDLE);
    }
    if (ho && ho != INVALID_HANDLE_VALUE) {
        std::wstring w = Utf8ToWide(utf8_text);
        DWORD written = 0;
        if (GetFileType(ho) == FILE_TYPE_CHAR) {
            WriteConsoleW(ho, w.c_str(), (DWORD)w.size(), &written, nullptr);
        } else {
            WriteFile(ho, utf8_text, (DWORD)strlen(utf8_text), &written, nullptr);
        }
    }
}

ETM_API int32_t etm_get_arg_count(void) {
    if (g_cliArgs.empty()) ParseCliArgs();
    return (int32_t)g_cliArgs.size();
}

ETM_API int32_t etm_get_arg(int32_t idx, char* out_buf, int32_t buf_len) {
    if (g_cliArgs.empty()) ParseCliArgs();
    if (idx < 0 || idx >= (int32_t)g_cliArgs.size()) return -1;
    CopyUtf8(out_buf, buf_len, g_cliArgs[idx]);
    return (int32_t)g_cliArgs[idx].size();
}

ETM_API int64_t etm_get_tick_ms(void) { return (int64_t)GetTickCount64(); }

ETM_API uint32_t etm_get_working_set_kb(void) {
    PROCESS_MEMORY_COUNTERS pmc = { sizeof(pmc) };
    if (GetProcessMemoryInfo(GetCurrentProcess(), &pmc, sizeof(pmc))) {
        return (uint32_t)(pmc.WorkingSetSize / 1024);
    }
    return 0;
}

ETM_API void etm_shell_open(const char* target) {
    if (!target || !target[0]) return;
    std::wstring wt = Utf8ToWide(target);
    ShellExecuteW(nullptr, L"open", wt.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
}

ETM_API void etm_open_control_panel(const char* page) {
    if (!page) return;
    std::wstring args = L"shell32.dll,Control_RunDLL mmsys.cpl,," + Utf8ToWide(page);
    ShellExecuteW(nullptr, L"open", L"rundll32.exe", args.c_str(), nullptr, SW_SHOWNORMAL);
}

ETM_API void etm_open_sound_settings(const char* page) {
    std::string uri = "ms-settings:sound";
    if (page && strcmp(page, "apps-volume") == 0) uri = "ms-settings:apps-volume";
    etm_shell_open(uri.c_str());
}

ETM_API void etm_open_legacy_mixer(void) {
    ShellExecuteW(nullptr, L"open", L"sndvol.exe", nullptr, nullptr, SW_SHOWNORMAL);
}

ETM_API void etm_open_app_location(uint32_t pid) {
    std::wstring p = AudioCoreGetProcessPath(pid);
    if (!p.empty()) {
        std::wstring args = L"/select,\"" + p + L"\"";
        ShellExecuteW(nullptr, L"open", L"explorer.exe", args.c_str(), nullptr, SW_SHOWNORMAL);
    }
}

ETM_API void etm_show_message_box(const char* title, const char* body) {
    MessageBoxW(nullptr, Utf8ToWide(body ? body : "").c_str(), Utf8ToWide(title ? title : "EarTrumpet Mojo").c_str(), MB_OK | MB_ICONINFORMATION);
}

ETM_API int32_t etm_save_text_dialog(const char* default_name, const char* utf8_text) {
    if (!utf8_text) return -1;
    wchar_t file[MAX_PATH] = {};
    if (default_name) wcsncpy_s(file, Utf8ToWide(default_name).c_str(), _TRUNCATE);
    OPENFILENAMEW ofn = { sizeof(ofn) };
    ofn.lpstrFilter = L"Text Files (*.txt)\0*.txt\0All Files (*.*)\0*.*\0";
    ofn.lpstrFile = file;
    ofn.nMaxFile = MAX_PATH;
    ofn.Flags = OFN_OVERWRITEPROMPT | OFN_PATHMUSTEXIST;
    ofn.lpstrDefExt = L"txt";
    if (!GetSaveFileNameW(&ofn)) return 0;
    FILE* f = nullptr;
    if (_wfopen_s(&f, file, L"wb") != 0 || !f) return -1;
    fwrite(utf8_text, 1, strlen(utf8_text), f);
    fclose(f);
    return 1;
}

// Audio forwarding
ETM_API int32_t etm_audio_refresh(void) { return AudioCoreRefresh(); }
ETM_API int32_t etm_audio_poll_peaks(void) { return AudioCorePollPeaks(); }
ETM_API int32_t etm_get_device_count(void) { return AudioCoreGetDeviceCount(); }
ETM_API int32_t etm_get_device_info(int32_t idx, EtmDeviceInfo* out_dev) { return AudioCoreGetDeviceInfo(idx, out_dev); }
ETM_API int32_t etm_get_session_count(int32_t dev_idx) { return AudioCoreGetSessionCount(dev_idx); }
ETM_API int32_t etm_get_session_info(int32_t dev_idx, int32_t sess_idx, EtmSessionInfo* out_sess) { return AudioCoreGetSessionInfo(dev_idx, sess_idx, out_sess); }
ETM_API int32_t etm_set_device_volume(const char* dev_id, float linear_vol) { return AudioCoreSetDeviceVolume(dev_id, linear_vol); }
ETM_API int32_t etm_set_device_mute(const char* dev_id, int32_t muted) { return AudioCoreSetDeviceMute(dev_id, muted); }
ETM_API int32_t etm_set_device_channel_volume(const char* dev_id, int32_t ch, float linear_vol) { return AudioCoreSetDeviceChannelVolume(dev_id, ch, linear_vol); }
ETM_API int32_t etm_set_default_device(const char* dev_id, int32_t role_mask) { return AudioCoreSetDefaultDevice(dev_id, role_mask); }
ETM_API int32_t etm_set_session_volume(const char* dev_id, const char* session_id, float linear_vol) { return AudioCoreSetSessionVolume(dev_id, session_id, linear_vol); }
ETM_API int32_t etm_set_session_mute(const char* dev_id, const char* session_id, int32_t muted) { return AudioCoreSetSessionMute(dev_id, session_id, muted); }
ETM_API int32_t etm_set_session_channel_volume(const char* dev_id, const char* session_id, int32_t ch, float linear_vol) { return AudioCoreSetSessionChannelVolume(dev_id, session_id, ch, linear_vol); }
ETM_API int32_t etm_move_pid_to_device(uint32_t pid, int32_t flow, const char* target_dev_id) { return AudioCoreMovePidToDevice(pid, flow, target_dev_id); }
ETM_API int32_t etm_reset_all_persisted_endpoints(void) { return AudioCoreResetAllPersistedEndpoints(); }

// Tray, hotkeys, hook
ETM_API void etm_tray_update(int32_t visible, int32_t vol_pct, int32_t muted, int32_t has_device, int32_t style, int32_t dark_theme, const char* tooltip) {
    UiTrayUpdate(visible, vol_pct, muted, has_device, style, dark_theme, tooltip);
}
ETM_API int32_t etm_tray_show_menu(const EtmMenuItem* items, int32_t count, int32_t screen_x, int32_t screen_y, int32_t dark_mode) {
    return UiTrayShowMenu(items, count, screen_x, screen_y, dark_mode);
}
ETM_API void etm_register_hotkey(int32_t hk_id, int32_t vk, int32_t mods) {
    if (!g_msgHwnd || g_headless) return;
    UnregisterHotKey(g_msgHwnd, hk_id);
    if (vk > 0) RegisterHotKey(g_msgHwnd, hk_id, (UINT)(mods | MOD_NOREPEAT), (UINT)vk);
}
ETM_API void etm_unregister_hotkey(int32_t hk_id) {
    if (!g_msgHwnd) return;
    UnregisterHotKey(g_msgHwnd, hk_id);
}
ETM_API void etm_set_global_wheel_hook(int32_t enable) { UiSetGlobalWheelHook(enable); }

// Flyout, Mixer, Settings
ETM_API void etm_flyout_show(int32_t width_dip, int32_t height_dip, int32_t dark_mode, int32_t backdrop_mode) { UiFlyoutShow(width_dip, height_dip, dark_mode, backdrop_mode); }
ETM_API void etm_flyout_hide(void) { UiFlyoutHide(); }
ETM_API int32_t etm_flyout_is_visible(void) { return UiFlyoutIsVisible(); }
ETM_API void etm_flyout_resize(int32_t width_dip, int32_t height_dip) { UiFlyoutResize(width_dip, height_dip); }
ETM_API void etm_flyout_present(const EtmDrawCmd* cmds, int32_t cmd_count, const char* str_pool, int32_t pool_len, int32_t width_dip, int32_t height_dip, int32_t dark_mode, int32_t backdrop_mode) {
    UiFlyoutPresent(cmds, cmd_count, str_pool, pool_len, width_dip, height_dip, dark_mode, backdrop_mode);
}
ETM_API int32_t etm_flyout_save_bmp(const char* path_utf8) { return UiFlyoutSaveBmp(path_utf8); }
ETM_API void etm_flyout_get_cursor_dip(float* out_x, float* out_y) { UiFlyoutGetCursorDip(out_x, out_y); }
ETM_API int32_t etm_flyout_get_popup_anchor(int32_t dip_x, int32_t dip_y, int32_t* out_sx, int32_t* out_sy) { return UiFlyoutGetPopupAnchor(dip_x, dip_y, out_sx, out_sy); }
ETM_API float etm_get_taskbar_dpi_scale(void) { return UiGetTaskbarDpiScale(); }
ETM_API int32_t etm_flyout_is_cursor_over_tray(void) { return UiIsCursorOverTray(); }

ETM_API void etm_mixer_show_or_toggle(int32_t dark_mode, int32_t is_ru) { UiMixerShowOrToggle(dark_mode, is_ru); }
ETM_API void etm_mixer_hide(void) { UiMixerHide(); }
ETM_API int32_t etm_mixer_is_visible(void) { return UiMixerIsVisible(); }
ETM_API void etm_mixer_update(const EtmMixerRow* rows, int32_t row_count, int32_t dark_mode, int32_t is_ru, int32_t show_peaks, uint32_t accent_argb) {
    UiMixerUpdate(rows, row_count, dark_mode, is_ru, show_peaks, accent_argb);
}
ETM_API void etm_settings_show_or_focus(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int32_t rule_count, int32_t dark_mode, uint32_t accent_argb) {
    UiSettingsShowOrFocus(snap, rules, rule_count, dark_mode, accent_argb);
}
ETM_API void etm_settings_update(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int32_t rule_count, int32_t dark_mode, uint32_t accent_argb) {
    UiSettingsUpdate(snap, rules, rule_count, dark_mode, accent_argb);
}
ETM_API int32_t etm_settings_is_visible(void) { return UiSettingsIsVisible(); }

} // extern "C"
