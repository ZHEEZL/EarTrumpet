#include "bridge_internal.h"

// Undocumented Core Audio GUIDs (verified against EarTrumpet source)
static const CLSID CLSID_PolicyConfigClient_ = { 0x870AF99C, 0x171D, 0x4F9E, { 0xAF, 0x0D, 0xE6, 0x3D, 0xF4, 0x0C, 0x2B, 0xC9 } };
static const IID IID_IPolicyConfigWin7_ = { 0xF8679F50, 0x850A, 0x41CF, { 0x9C, 0x72, 0x43, 0x0F, 0x29, 0x02, 0x90, 0xC8 } };
static const IID IID_IAudioPolicyConfigFactory21H2_ = { 0xab3d4648, 0xe242, 0x459f, { 0xb0, 0x2f, 0x54, 0x1c, 0x70, 0x30, 0x63, 0x24 } };
static const IID IID_IAudioPolicyConfigFactoryDownlevel_ = { 0x2a59116d, 0x6c4f, 0x45e0, { 0xa7, 0x4f, 0x70, 0x7e, 0x3f, 0xef, 0x92, 0x58 } };
static const CLSID CLSID_ApplicationResolver_ = { 0x660b90c8, 0x73a9, 0x4b58, { 0x8c, 0xae, 0x35, 0x5b, 0x7f, 0x55, 0x34, 0x1b } };
static const IID IID_IApplicationResolver_ = { 0xDE25675A, 0x72DE, 0x44b4, { 0x93, 0x73, 0x05, 0x17, 0x04, 0x50, 0xC1, 0x40 } };

static const PROPERTYKEY PKEY_ItemNameDisplay_ = { { 0xB725F130, 0x47EF, 0x101A, { 0xA5, 0xF1, 0x02, 0x60, 0x8C, 0x9E, 0xEB, 0xAC } }, 10 };
static const PROPERTYKEY PKEY_PkgInstallPath_ = { { 0x9F4C2855, 0x9F79, 0x4B39, { 0xA8, 0xD0, 0xE1, 0xD4, 0x2D, 0xE1, 0xD5, 0xF3 } }, 15 };

// Minimal COM vtable declarations for undocumented interfaces
struct IPolicyConfigWin7 : public IUnknown {
    virtual HRESULT STDMETHODCALLTYPE Unused1() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused2() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused3() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused4() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused5() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused6() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused7() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused8() = 0;
    virtual HRESULT STDMETHODCALLTYPE GetPropertyValue(LPCWSTR, const PROPERTYKEY*, PROPVARIANT*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetPropertyValue(LPCWSTR, const PROPERTYKEY*, PROPVARIANT*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetDefaultEndpoint(LPCWSTR wszDeviceId, ERole eRole) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetEndpointVisibility(LPCWSTR wszDeviceId, INT bVisible) = 0;
};

struct IAudioPolicyConfigFactory : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE Unused01() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused02() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused03() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused04() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused05() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused06() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused07() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused08() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused09() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused10() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused11() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused12() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused13() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused14() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused15() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused16() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused17() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused18() = 0;
    virtual HRESULT STDMETHODCALLTYPE Unused19() = 0;
    virtual HRESULT STDMETHODCALLTYPE SetPersistedDefaultAudioEndpoint(UINT32 processId, EDataFlow flow, ERole role, HSTRING deviceId) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetPersistedDefaultAudioEndpoint(UINT32 processId, EDataFlow flow, ERole role, HSTRING* deviceId) = 0;
    virtual HRESULT STDMETHODCALLTYPE ClearAllPersistedApplicationDefaultEndpoints() = 0;
};

struct IApplicationResolver : public IUnknown {
    virtual HRESULT STDMETHODCALLTYPE GetAppIDForShortcut(void*, LPWSTR*) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetAppIDForShortcutObject(void*, void*, LPWSTR*) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetAppIDForWindow(HWND, LPWSTR*, BOOL*, BOOL*, BOOL*) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetAppIDForProcess(DWORD dwProcessID, LPWSTR* ppszAppId, void** ppunk, BOOL* pbCanPin, BOOL* pbIsDualMode) = 0;
};

// Dynamic combase helpers (avoids hard lib version issues)
typedef HRESULT (WINAPI* PFN_RoGetActivationFactory)(HSTRING, REFIID, void**);
typedef HRESULT (WINAPI* PFN_WindowsCreateString)(LPCWSTR, UINT32, HSTRING*);
typedef HRESULT (WINAPI* PFN_WindowsDeleteString)(HSTRING);
typedef PCWSTR (WINAPI* PFN_WindowsGetStringRawBuffer)(HSTRING, UINT32*);

static HMODULE g_combase = nullptr;
static PFN_RoGetActivationFactory g_RoGetActivationFactory = nullptr;
static PFN_WindowsCreateString g_WindowsCreateString = nullptr;
static PFN_WindowsDeleteString g_WindowsDeleteString = nullptr;
static PFN_WindowsGetStringRawBuffer g_WindowsGetStringRawBuffer = nullptr;

static void EnsureCombase() {
    if (g_combase) return;
    g_combase = LoadLibraryW(L"combase.dll");
    if (!g_combase) return;
    g_RoGetActivationFactory = (PFN_RoGetActivationFactory)GetProcAddress(g_combase, "RoGetActivationFactory");
    g_WindowsCreateString = (PFN_WindowsCreateString)GetProcAddress(g_combase, "WindowsCreateString");
    g_WindowsDeleteString = (PFN_WindowsDeleteString)GetProcAddress(g_combase, "WindowsDeleteString");
    g_WindowsGetStringRawBuffer = (PFN_WindowsGetStringRawBuffer)GetProcAddress(g_combase, "WindowsGetStringRawBuffer");
}

static std::string GuidToString(const GUID& g) {
    wchar_t buf[64];
    StringFromGUID2(g, buf, 64);
    return WideToUtf8(buf);
}

static std::string ReadPropString(IPropertyStore* store, const PROPERTYKEY& key) {
    if (!store) return "";
    PROPVARIANT pv;
    PropVariantInit(&pv);
    std::string out;
    if (SUCCEEDED(store->GetValue(key, &pv))) {
        if (pv.vt == VT_LPWSTR && pv.pwszVal) {
            out = WideToUtf8(pv.pwszVal);
        }
        PropVariantClear(&pv);
    }
    return out;
}

static std::wstring ReadShellDisplayName(const std::wstring& aumid) {
    if (aumid.empty()) return L"";
    IShellItem2* item = nullptr;
    HRESULT hr = SHCreateItemInKnownFolder(FOLDERID_AppsFolder, KF_FLAG_DONT_VERIFY, aumid.c_str(), IID_PPV_ARGS(&item));
    if (FAILED(hr) || !item) return L"";
    LPWSTR str = nullptr;
    std::wstring res;
    if (SUCCEEDED(item->GetString(PKEY_ItemNameDisplay_, &str)) && str) {
        res = str;
        CoTaskMemFree(str);
    }
    item->Release();
    return res;
}

static std::wstring ReadShellPkgPath(const std::wstring& aumid) {
    if (aumid.empty()) return L"";
    IShellItem2* item = nullptr;
    if (FAILED(SHCreateItemInKnownFolder(FOLDERID_AppsFolder, KF_FLAG_DONT_VERIFY, aumid.c_str(), IID_PPV_ARGS(&item))) || !item) {
        return L"";
    }
    LPWSTR str = nullptr;
    std::wstring res;
    if (SUCCEEDED(item->GetString(PKEY_PkgInstallPath_, &str)) && str) {
        res = str;
        CoTaskMemFree(str);
    }
    item->Release();
    return res;
}

static std::wstring ResolveAppDisplayName(uint32_t pid, const std::wstring& rawSessionName, const std::wstring& exePath, bool isSysSounds, bool& outIsDesktop, std::wstring& outAppId, std::wstring& outExeName) {
    outIsDesktop = true;
    outAppId = exePath;

    if (!exePath.empty()) {
        const wchar_t* slash = wcsrchr(exePath.c_str(), L'\\');
        std::wstring base = slash ? (slash + 1) : exePath;
        size_t dot = base.find_last_of(L'.');
        outExeName = (dot != std::wstring::npos) ? base.substr(0, dot) : base;
    }

    if (isSysSounds) {
        outExeName = L"SystemSounds";
        outAppId = L"__system_sounds__";
        return L""; // Localized by Mojo
    }

    // Check if packaged UWP/MSIX app
    std::wstring aumid;
    if (pid != 0) {
        HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
        if (hp) {
            UINT32 len = 256;
            wchar_t buf[256] = {};
            if (GetApplicationUserModelId(hp, &len, buf) == ERROR_SUCCESS && len > 1) {
                aumid = buf;
                outIsDesktop = false;
            }
            CloseHandle(hp);
        }
    }

    // Check raw session display name (resolve @dll,-id indirect strings)
    std::wstring sessionName = rawSessionName;
    if (!sessionName.empty() && sessionName[0] == L'@') {
        wchar_t resolved[512] = {};
        if (SUCCEEDED(SHLoadIndirectString(sessionName.c_str(), resolved, 512, nullptr))) {
            sessionName = resolved;
        }
    }

    if (!aumid.empty()) {
        std::wstring pkgPath = ReadShellPkgPath(aumid);
        if (!pkgPath.empty()) outAppId = pkgPath;
        else outAppId = aumid;
        std::wstring disp = ReadShellDisplayName(aumid);
        if (!disp.empty()) {
            if (outExeName.empty()) outExeName = disp;
            return disp;
        }
    }

    if (!sessionName.empty()) return sessionName;

    // Try IApplicationResolver for desktop apps
    if (pid != 0) {
        IApplicationResolver* resolver = nullptr;
        if (SUCCEEDED(CoCreateInstance(CLSID_ApplicationResolver_, nullptr, CLSCTX_INPROC_SERVER, IID_IApplicationResolver_, (void**)&resolver)) && resolver) {
            LPWSTR deskAumid = nullptr;
            if (SUCCEEDED(resolver->GetAppIDForProcess(pid, &deskAumid, nullptr, nullptr, nullptr)) && deskAumid) {
                std::wstring disp = ReadShellDisplayName(deskAumid);
                CoTaskMemFree(deskAumid);
                resolver->Release();
                if (!disp.empty()) return disp;
            } else {
                resolver->Release();
            }
        }
    }

    if (!outExeName.empty()) return outExeName;
    return L"Audio Session";
}

// Stack-buffered safe peak reader (fixes EarTrumpet's AllocHGlobal leak!)
static void ReadMeterPeaks(IAudioMeterInformation* meter, float& outL, float& outR) {
    outL = 0.0f;
    outR = 0.0f;
    if (!meter) return;
    UINT ch = 0;
    if (FAILED(meter->GetMeteringChannelCount(&ch)) || ch == 0) return;
    float stackBuf[16] = {};
    if (ch <= 16) {
        if (SUCCEEDED(meter->GetChannelsPeakValues(ch, stackBuf))) {
            outL = stackBuf[0];
            outR = (ch >= 2) ? stackBuf[1] : stackBuf[0];
        }
    } else {
        float peak = 0.0f;
        if (SUCCEEDED(meter->GetPeakValue(&peak))) {
            outL = peak;
            outR = peak;
        }
    }
    if (!std::isfinite(outL) || outL < 0.0f) outL = 0.0f;
    if (!std::isfinite(outR) || outR < 0.0f) outR = 0.0f;
    if (outL > 1.0f) outL = 1.0f;
    if (outR > 1.0f) outR = 1.0f;
}

static std::wstring QueryProcessImagePath(uint32_t pid) {
    if (pid == 0) return L"";
    HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!hp) return L"";
    wchar_t buf[1024] = {};
    DWORD sz = 1024;
    std::wstring res;
    if (QueryFullProcessImageNameW(hp, 0, buf, &sz) && sz > 0) {
        res.assign(buf, sz);
    }
    CloseHandle(hp);
    return res;
}

// Cached app metadata per PID to avoid repeatedly hitting Shell/AppsFolder on every refresh
struct PidMetaCache {
    std::wstring exePath;
    std::wstring exeName;
    std::wstring appId;
    std::wstring displayName;
    bool isDesktop = true;
    int64_t tickMs = 0;
};

struct SessionEntry;
struct DeviceEntry;

class SessionEventsSink;
class SessionNotifSink;
class EndpointVolSink;
class MMNotifSink;

struct SessionEntry {
    IAudioSessionControl* ctrl = nullptr;
    IAudioSessionControl2* ctrl2 = nullptr;
    ISimpleAudioVolume* simpleVol = nullptr;
    IChannelAudioVolume* chanVol = nullptr;
    IAudioMeterInformation* meter = nullptr;
    SessionEventsSink* events = nullptr;

    uint32_t pid = 0;
    int state = 0; // 0=inactive, 1=active, 2=expired
    bool isMuted = false;
    bool isSystemSounds = false;
    bool isDesktop = true;
    float volume = 1.0f;
    float peakL = 0.0f;
    float peakR = 0.0f;
    int channelCount = 0;
    float chVol[8] = { 1, 1, 1, 1, 1, 1, 1, 1 };
    std::string displayName;
    std::string exeName;
    std::string appId;
    std::string grouping;
    std::string sessionId;
    std::string persistedDevId;
};

struct DeviceEntry {
    IMMDevice* device = nullptr;
    IAudioEndpointVolume* epVol = nullptr;
    IAudioMeterInformation* meter = nullptr;
    IAudioSessionManager2* sessMgr = nullptr;
    EndpointVolSink* volCb = nullptr;
    SessionNotifSink* sessCb = nullptr;

    std::string id;
    std::string name;
    int flow = 0; // 0=render, 1=capture
    bool isDefaultMedia = false;
    bool isDefaultComm = false;
    bool isMuted = false;
    float volume = 1.0f;
    float peakL = 0.0f;
    float peakR = 0.0f;
    int channelCount = 0;
    float chVol[8] = { 1, 1, 1, 1, 1, 1, 1, 1 };
    std::vector<SessionEntry*> sessions;
};

static std::mutex g_audioMtx;
static IMMDeviceEnumerator* g_enumerator = nullptr;
static MMNotifSink* g_mmCb = nullptr;
static IPolicyConfigWin7* g_policyConfig = nullptr;
static IAudioPolicyConfigFactory* g_appPolicyConfig = nullptr;
static std::vector<DeviceEntry*> g_devices;
static std::unordered_map<uint32_t, PidMetaCache> g_pidCache;

// COM Notification Sinks
class MMNotifSink : public IMMNotificationClient {
    std::atomic<LONG> refs{ 1 };
public:
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override { LONG r = --refs; if (r == 0) delete this; return r; }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IMMNotificationClient)) {
            *ppv = static_cast<IMMNotificationClient*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    // Endpoint changes can arrive mid-enumeration or just after a volume event.
    // PushEvent coalesces pending refreshes without losing the last change.
    static void QueueEndpointRefresh() {
        EtmEvent ev = {};
        ev.kind = ETM_EV_AUDIO_DIRTY;
        PushEvent(ev);
    }
    HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR, DWORD) override { QueueEndpointRefresh(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { QueueEndpointRefresh(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override { QueueEndpointRefresh(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow, ERole, LPCWSTR) override { QueueEndpointRefresh(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY key) override {
        if (IsEqualPropertyKey(key, PKEY_Device_FriendlyName)) {
            QueueEndpointRefresh();
        }
        return S_OK;
    }
};

class EndpointVolSink : public IAudioEndpointVolumeCallback {
    std::atomic<LONG> refs{ 1 };
public:
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override { LONG r = --refs; if (r == 0) delete this; return r; }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IAudioEndpointVolumeCallback)) {
            *ppv = static_cast<IAudioEndpointVolumeCallback*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA) override {
        if ((int64_t)GetTickCount64() - g_lastSelfAudioWriteMs.load() < 120) return S_OK;
        SignalAudioDirty();
        return S_OK;
    }
};

class SessionNotifSink : public IAudioSessionNotification {
    std::atomic<LONG> refs{ 1 };
public:
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override { LONG r = --refs; if (r == 0) delete this; return r; }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IAudioSessionNotification)) {
            *ppv = static_cast<IAudioSessionNotification*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    HRESULT STDMETHODCALLTYPE OnSessionCreated(IAudioSessionControl*) override {
        SignalAudioDirty();
        return S_OK;
    }
};

class SessionEventsSink : public IAudioSessionEvents {
    std::atomic<LONG> refs{ 1 };
public:
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override { LONG r = --refs; if (r == 0) delete this; return r; }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IAudioSessionEvents)) {
            *ppv = static_cast<IAudioSessionEvents*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    HRESULT STDMETHODCALLTYPE OnDisplayNameChanged(LPCWSTR, LPCGUID) override { SignalAudioDirty(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnIconPathChanged(LPCWSTR, LPCGUID) override { SignalAudioDirty(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnSimpleVolumeChanged(float, BOOL, LPCGUID) override {
        if ((int64_t)GetTickCount64() - g_lastSelfAudioWriteMs.load() < 120) return S_OK;
        SignalAudioDirty();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnChannelVolumeChanged(DWORD, float[], DWORD, LPCGUID) override {
        if ((int64_t)GetTickCount64() - g_lastSelfAudioWriteMs.load() < 120) return S_OK;
        SignalAudioDirty();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnGroupingParamChanged(LPCGUID, LPCGUID) override { SignalAudioDirty(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnStateChanged(AudioSessionState) override { SignalAudioDirty(); return S_OK; }
    HRESULT STDMETHODCALLTYPE OnSessionDisconnected(AudioSessionDisconnectReason) override { SignalAudioDirty(); return S_OK; }
};

static void EnsurePolicyInterfaces() {
    if (!g_policyConfig) {
        CoCreateInstance(CLSID_PolicyConfigClient_, nullptr, CLSCTX_ALL, IID_IPolicyConfigWin7_, (void**)&g_policyConfig);
    }
    if (!g_appPolicyConfig) {
        EnsureCombase();
        if (g_RoGetActivationFactory && g_WindowsCreateString && g_WindowsDeleteString) {
            const wchar_t* cls = L"Windows.Media.Internal.AudioPolicyConfig";
            HSTRING hs = nullptr;
            if (SUCCEEDED(g_WindowsCreateString(cls, (UINT32)wcslen(cls), &hs))) {
                if (FAILED(g_RoGetActivationFactory(hs, IID_IAudioPolicyConfigFactory21H2_, (void**)&g_appPolicyConfig))) {
                    g_RoGetActivationFactory(hs, IID_IAudioPolicyConfigFactoryDownlevel_, (void**)&g_appPolicyConfig);
                }
                g_WindowsDeleteString(hs);
            }
        }
    }
}

static std::string GetPersistedEndpointForPid(uint32_t pid, EDataFlow flow) {
    if (pid == 0) return "";
    EnsurePolicyInterfaces();
    if (!g_appPolicyConfig || !g_WindowsGetStringRawBuffer || !g_WindowsDeleteString) return "";
    HSTRING hs = nullptr;
    std::string out;
    if (SUCCEEDED(g_appPolicyConfig->GetPersistedDefaultAudioEndpoint(pid, flow, eMultimedia, &hs)) && hs) {
        UINT32 len = 0;
        PCWSTR raw = g_WindowsGetStringRawBuffer(hs, &len);
        if (raw && len > 0) {
            out = WideToUtf8(raw, (int)len);
        }
        g_WindowsDeleteString(hs);
    }
    return out;
}

static void FreeSession(SessionEntry* s) {
    if (!s) return;
    if (s->ctrl && s->events) {
        s->ctrl->UnregisterAudioSessionNotification(s->events);
    }
    if (s->events) s->events->Release();
    if (s->meter) s->meter->Release();
    if (s->chanVol) s->chanVol->Release();
    if (s->simpleVol) s->simpleVol->Release();
    if (s->ctrl2) s->ctrl2->Release();
    if (s->ctrl) s->ctrl->Release();
    delete s;
}

static void FreeDevice(DeviceEntry* d) {
    if (!d) return;
    for (auto* s : d->sessions) FreeSession(s);
    d->sessions.clear();
    if (d->sessMgr && d->sessCb) {
        d->sessMgr->UnregisterSessionNotification(d->sessCb);
    }
    if (d->sessCb) d->sessCb->Release();
    if (d->sessMgr) d->sessMgr->Release();
    if (d->epVol && d->volCb) {
        d->epVol->UnregisterControlChangeNotify(d->volCb);
    }
    if (d->volCb) d->volCb->Release();
    if (d->meter) d->meter->Release();
    if (d->epVol) d->epVol->Release();
    if (d->device) d->device->Release();
    delete d;
}

static void ClearAllDevicesLocked() {
    for (auto* d : g_devices) FreeDevice(d);
    g_devices.clear();
}

static std::string GetDefaultIdFor(EDataFlow flow, ERole role) {
    if (!g_enumerator) return "";
    IMMDevice* dev = nullptr;
    if (FAILED(g_enumerator->GetDefaultAudioEndpoint(flow, role, &dev)) || !dev) return "";
    LPWSTR idw = nullptr;
    std::string id;
    if (SUCCEEDED(dev->GetId(&idw)) && idw) {
        id = WideToUtf8(idw);
        CoTaskMemFree(idw);
    }
    dev->Release();
    return id;
}

bool AudioCoreOutputChanged() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    if (!g_enumerator) return false;
    const auto id = GetDefaultIdFor(eRender, eMultimedia);
    for (auto* d : g_devices) {
        if (d->flow != 0 || !d->isDefaultMedia) continue;
        if (id != d->id || !d->epVol) return true;
        BOOL muted = FALSE;
        float volume = 0;
        return FAILED(d->epVol->GetMute(&muted)) || (muted != FALSE) != d->isMuted ||
               FAILED(d->epVol->GetMasterVolumeLevelScalar(&volume)) ||
               std::abs(volume - d->volume) > 0.0001f;
    }
    return !id.empty();
}

static void EnumerateFlowLocked(EDataFlow flow) {
    if (!g_enumerator) return;
    std::string defMedia = GetDefaultIdFor(flow, eMultimedia);
    std::string defComm = GetDefaultIdFor(flow, eCommunications);

    IMMDeviceCollection* col = nullptr;
    if (FAILED(g_enumerator->EnumAudioEndpoints(flow, DEVICE_STATE_ACTIVE, &col)) || !col) return;
    UINT count = 0;
    col->GetCount(&count);

    for (UINT i = 0; i < count; i++) {
        IMMDevice* dev = nullptr;
        if (FAILED(col->Item(i, &dev)) || !dev) continue;
        LPWSTR idw = nullptr;
        if (FAILED(dev->GetId(&idw)) || !idw) { dev->Release(); continue; }
        std::string devId = WideToUtf8(idw);
        CoTaskMemFree(idw);

        auto* entry = new DeviceEntry();
        entry->device = dev;
        entry->id = devId;
        entry->flow = (flow == eRender) ? 0 : 1;
        entry->isDefaultMedia = (!defMedia.empty() && devId == defMedia);
        entry->isDefaultComm = (!defComm.empty() && devId == defComm);

        IPropertyStore* props = nullptr;
        if (SUCCEEDED(dev->OpenPropertyStore(STGM_READ, &props)) && props) {
            entry->name = ReadPropString(props, PKEY_Device_FriendlyName);
            props->Release();
        }
        if (entry->name.empty()) entry->name = devId;

        if (SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, (void**)&entry->epVol)) && entry->epVol) {
            entry->epVol->GetMasterVolumeLevelScalar(&entry->volume);
            BOOL m = FALSE;
            entry->epVol->GetMute(&m);
            entry->isMuted = (m != FALSE);
            UINT cc = 0;
            if (SUCCEEDED(entry->epVol->GetChannelCount(&cc))) {
                entry->channelCount = (int)std::min<UINT>(cc, 8);
                for (int c = 0; c < entry->channelCount; c++) {
                    entry->epVol->GetChannelVolumeLevelScalar((UINT)c, &entry->chVol[c]);
                }
            }
            entry->volCb = new EndpointVolSink();
            entry->epVol->RegisterControlChangeNotify(entry->volCb);
        }

        dev->Activate(__uuidof(IAudioMeterInformation), CLSCTX_ALL, nullptr, (void**)&entry->meter);
        ReadMeterPeaks(entry->meter, entry->peakL, entry->peakR);

        if (SUCCEEDED(dev->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, (void**)&entry->sessMgr)) && entry->sessMgr) {
            entry->sessCb = new SessionNotifSink();
            entry->sessMgr->RegisterSessionNotification(entry->sessCb);

            IAudioSessionEnumerator* se = nullptr;
            if (SUCCEEDED(entry->sessMgr->GetSessionEnumerator(&se)) && se) {
                int sc = 0;
                se->GetCount(&sc);
                for (int j = 0; j < sc; j++) {
                    IAudioSessionControl* ctrl = nullptr;
                    if (FAILED(se->GetSession(j, &ctrl)) || !ctrl) continue;
                    AudioSessionState st = AudioSessionStateInactive;
                    ctrl->GetState(&st);
                    if (st == AudioSessionStateExpired) {
                        ctrl->Release();
                        continue;
                    }
                    IAudioSessionControl2* ctrl2 = nullptr;
                    ctrl->QueryInterface(__uuidof(IAudioSessionControl2), (void**)&ctrl2);
                    BOOL isSys = FALSE;
                    DWORD pid = 0;
                    std::string sid;
                    if (ctrl2) {
                        isSys = (ctrl2->IsSystemSoundsSession() == S_OK);
                        HRESULT hrPid = ctrl2->GetProcessId(&pid);
                        if (isSys || hrPid == (HRESULT)0x0889000D /*AUDCLNT_S_NO_SINGLE_PROCESS*/) {
                            if (isSys) pid = 0;
                        }
                        LPWSTR sidw = nullptr;
                        if (SUCCEEDED(ctrl2->GetSessionInstanceIdentifier(&sidw)) && sidw) {
                            sid = WideToUtf8(sidw);
                            CoTaskMemFree(sidw);
                        }
                    }
                    // Hide system sounds on capture endpoints
                    if (isSys && flow == eCapture) {
                        if (ctrl2) ctrl2->Release();
                        ctrl->Release();
                        continue;
                    }
                    if (sid.empty()) {
                        char tmp[64];
                        snprintf(tmp, sizeof(tmp), "pid-%u-%d", (unsigned)pid, j);
                        sid = tmp;
                    }

                    auto* s = new SessionEntry();
                    s->ctrl = ctrl;
                    s->ctrl2 = ctrl2;
                    s->pid = (uint32_t)pid;
                    s->isSystemSounds = (isSys != FALSE);
                    s->state = (st == AudioSessionStateActive) ? 1 : 0;
                    s->sessionId = sid;

                    ctrl->QueryInterface(__uuidof(ISimpleAudioVolume), (void**)&s->simpleVol);
                    ctrl->QueryInterface(__uuidof(IChannelAudioVolume), (void**)&s->chanVol);
                    ctrl->QueryInterface(__uuidof(IAudioMeterInformation), (void**)&s->meter);

                    if (s->simpleVol) {
                        s->simpleVol->GetMasterVolume(&s->volume);
                        BOOL m = FALSE;
                        s->simpleVol->GetMute(&m);
                        s->isMuted = (m != FALSE);
                    }
                    if (s->chanVol) {
                        UINT32 cc = 0;
                        if (SUCCEEDED(s->chanVol->GetChannelCount(&cc))) {
                            s->channelCount = (int)std::min<UINT32>(cc, 8);
                            for (int c = 0; c < s->channelCount; c++) {
                                s->chanVol->GetChannelVolume((UINT32)c, &s->chVol[c]);
                            }
                        }
                    }
                    GUID grp = {};
                    if (SUCCEEDED(ctrl->GetGroupingParam(&grp))) {
                        s->grouping = GuidToString(grp);
                    }

                    LPWSTR dnw = nullptr;
                    std::wstring rawName;
                    if (SUCCEEDED(ctrl->GetDisplayName(&dnw)) && dnw) {
                        rawName = dnw;
                        CoTaskMemFree(dnw);
                    }

                    int64_t nowMs = (int64_t)GetTickCount64();
                    auto it = g_pidCache.find(s->pid);
                    if (!s->isSystemSounds && s->pid != 0 && it != g_pidCache.end() && (nowMs - it->second.tickMs) < 300000 && rawName.empty()) {
                        s->exeName = WideToUtf8(it->second.exeName.c_str());
                        s->appId = WideToUtf8(it->second.appId.c_str());
                        s->displayName = WideToUtf8(it->second.displayName.c_str());
                        s->isDesktop = it->second.isDesktop;
                    } else {
                        std::wstring exePath = s->isSystemSounds ? L"" : QueryProcessImagePath(s->pid);
                        std::wstring appIdW, exeNameW;
                        bool isDesk = true;
                        std::wstring dispW = ResolveAppDisplayName(s->pid, rawName, exePath, s->isSystemSounds, isDesk, appIdW, exeNameW);
                        s->isDesktop = isDesk;
                        s->exeName = WideToUtf8(exeNameW.c_str());
                        s->appId = WideToUtf8(appIdW.c_str());
                        s->displayName = WideToUtf8(dispW.c_str());
                        if (!s->isSystemSounds && s->pid != 0 && rawName.empty()) {
                            PidMetaCache mc;
                            mc.exePath = exePath;
                            mc.exeName = exeNameW;
                            mc.appId = appIdW;
                            mc.displayName = dispW;
                            mc.isDesktop = isDesk;
                            mc.tickMs = nowMs;
                            g_pidCache[s->pid] = mc;
                        }
                    }

                    if (!s->isSystemSounds && s->pid != 0) {
                        s->persistedDevId = GetPersistedEndpointForPid(s->pid, flow);
                    }

                    ReadMeterPeaks(s->meter, s->peakL, s->peakR);
                    s->events = new SessionEventsSink();
                    ctrl->RegisterAudioSessionNotification(s->events);
                    entry->sessions.push_back(s);
                }
                se->Release();
            }
        }
        g_devices.push_back(entry);
    }
    col->Release();
}

int AudioCoreInit() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    if (g_enumerator) return 0;
    g_inAudioRefresh.store(true);
    HRESULT hr = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, __uuidof(IMMDeviceEnumerator), (void**)&g_enumerator);
    if (FAILED(hr) || !g_enumerator) { g_inAudioRefresh.store(false); return -1; }
    g_mmCb = new MMNotifSink();
    g_enumerator->RegisterEndpointNotificationCallback(g_mmCb);
    EnsurePolicyInterfaces();
    EnumerateFlowLocked(eRender);
    EnumerateFlowLocked(eCapture);
    g_audioDirty.store(false);
    g_inAudioRefresh.store(false);
    return 0;
}

void AudioCoreShutdown() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    ClearAllDevicesLocked();
    g_pidCache.clear();
    if (g_enumerator && g_mmCb) {
        g_enumerator->UnregisterEndpointNotificationCallback(g_mmCb);
    }
    if (g_mmCb) { g_mmCb->Release(); g_mmCb = nullptr; }
    if (g_enumerator) { g_enumerator->Release(); g_enumerator = nullptr; }
    if (g_appPolicyConfig) { g_appPolicyConfig->Release(); g_appPolicyConfig = nullptr; }
    if (g_policyConfig) { g_policyConfig->Release(); g_policyConfig = nullptr; }
}

int AudioCoreRefresh() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    if (!g_enumerator) return -1;
    g_inAudioRefresh.store(true);
    ClearAllDevicesLocked();
    EnumerateFlowLocked(eRender);
    EnumerateFlowLocked(eCapture);
    // Prune stale cache occasionally
    if (g_pidCache.size() > 256) {
        int64_t nowMs = (int64_t)GetTickCount64();
        for (auto it = g_pidCache.begin(); it != g_pidCache.end(); ) {
            if (nowMs - it->second.tickMs > 600000) it = g_pidCache.erase(it);
            else ++it;
        }
    }
    // Clear dirty AFTER enumeration so callbacks fired during Register* don't cause an infinite refresh loop!
    g_audioDirty.store(false);
    g_inAudioRefresh.store(false);
    return (int)g_devices.size();
}

int AudioCorePollPeaks() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    for (auto* d : g_devices) {
        ReadMeterPeaks(d->meter, d->peakL, d->peakR);
        for (auto* s : d->sessions) {
            ReadMeterPeaks(s->meter, s->peakL, s->peakR);
        }
    }
    return 0;
}

int AudioCoreGetDeviceCount() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    return (int)g_devices.size();
}

int AudioCoreGetDeviceInfo(int idx, EtmDeviceInfo* outDev) {
    if (!outDev) return -1;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    if (idx < 0 || idx >= (int)g_devices.size()) return -1;
    const DeviceEntry* d = g_devices[idx];
    memset(outDev, 0, sizeof(*outDev));
    CopyUtf8(outDev->id, sizeof(outDev->id), d->id);
    CopyUtf8(outDev->name, sizeof(outDev->name), d->name);
    outDev->flow = d->flow;
    outDev->is_default_media = d->isDefaultMedia ? 1 : 0;
    outDev->is_default_comm = d->isDefaultComm ? 1 : 0;
    outDev->is_muted = d->isMuted ? 1 : 0;
    outDev->volume = d->volume;
    outDev->peak_l = d->peakL;
    outDev->peak_r = d->peakR;
    outDev->channel_count = d->channelCount;
    for (int i = 0; i < 8; i++) outDev->ch_vol[i] = d->chVol[i];
    return 0;
}

int AudioCoreGetSessionCount(int devIdx) {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    if (devIdx < 0 || devIdx >= (int)g_devices.size()) return 0;
    return (int)g_devices[devIdx]->sessions.size();
}

int AudioCoreGetSessionInfo(int devIdx, int sessIdx, EtmSessionInfo* outSess) {
    if (!outSess) return -1;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    if (devIdx < 0 || devIdx >= (int)g_devices.size()) return -1;
    const DeviceEntry* d = g_devices[devIdx];
    if (sessIdx < 0 || sessIdx >= (int)d->sessions.size()) return -1;
    const SessionEntry* s = d->sessions[sessIdx];
    memset(outSess, 0, sizeof(*outSess));
    outSess->dev_idx = devIdx;
    outSess->pid = s->pid;
    outSess->state = s->state;
    outSess->is_muted = s->isMuted ? 1 : 0;
    outSess->is_system_sounds = s->isSystemSounds ? 1 : 0;
    outSess->is_desktop_app = s->isDesktop ? 1 : 0;
    outSess->volume = s->volume;
    outSess->peak_l = s->peakL;
    outSess->peak_r = s->peakR;
    outSess->channel_count = s->channelCount;
    for (int i = 0; i < 8; i++) outSess->ch_vol[i] = s->chVol[i];
    CopyUtf8(outSess->display_name, sizeof(outSess->display_name), s->displayName);
    CopyUtf8(outSess->exe_name, sizeof(outSess->exe_name), s->exeName);
    CopyUtf8(outSess->app_id, sizeof(outSess->app_id), s->appId);
    CopyUtf8(outSess->grouping, sizeof(outSess->grouping), s->grouping);
    CopyUtf8(outSess->session_id, sizeof(outSess->session_id), s->sessionId);
    CopyUtf8(outSess->persisted_dev_id, sizeof(outSess->persisted_dev_id), s->persistedDevId);
    return 0;
}

static DeviceEntry* FindDevLocked(const char* devId) {
    if (!devId) return nullptr;
    for (auto* d : g_devices) {
        if (d->id == devId) return d;
    }
    return nullptr;
}

static SessionEntry* FindSessLocked(DeviceEntry* d, const char* sessionId) {
    if (!d || !sessionId) return nullptr;
    for (auto* s : d->sessions) {
        if (s->sessionId == sessionId) return s;
    }
    return nullptr;
}

int AudioCoreSetDeviceVolume(const char* devId, float vol) {
    if (vol < 0.0f) vol = 0.0f;
    if (vol > 1.0f) vol = 1.0f;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    DeviceEntry* d = FindDevLocked(devId);
    if (!d || !d->epVol) return -1;
    d->volume = vol;
    g_lastSelfAudioWriteMs.store((int64_t)GetTickCount64());
    HRESULT hr = d->epVol->SetMasterVolumeLevelScalar(vol, nullptr);
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreSetDeviceMute(const char* devId, int muted) {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    DeviceEntry* d = FindDevLocked(devId);
    if (!d || !d->epVol) return -1;
    d->isMuted = (muted != 0);
    g_lastSelfAudioWriteMs.store((int64_t)GetTickCount64());
    HRESULT hr = d->epVol->SetMute(muted ? TRUE : FALSE, nullptr);
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreSetDeviceChannelVolume(const char* devId, int ch, float vol) {
    if (vol < 0.0f) vol = 0.0f;
    if (vol > 1.0f) vol = 1.0f;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    DeviceEntry* d = FindDevLocked(devId);
    if (!d || !d->epVol || ch < 0 || ch >= d->channelCount) return -1;
    d->chVol[ch] = vol;
    HRESULT hr = d->epVol->SetChannelVolumeLevelScalar((UINT)ch, vol, nullptr);
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreSetDefaultDevice(const char* devId, int roleMask) {
    if (!devId || !devId[0]) return -1;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    EnsurePolicyInterfaces();
    if (!g_policyConfig) return -1;
    std::wstring w = Utf8ToWide(devId);
    HRESULT hr = S_OK;
    if (roleMask & 1) {
        hr = g_policyConfig->SetDefaultEndpoint(w.c_str(), eConsole);
        g_policyConfig->SetDefaultEndpoint(w.c_str(), eMultimedia);
    }
    if (roleMask & 2) {
        hr = g_policyConfig->SetDefaultEndpoint(w.c_str(), eCommunications);
    }
    SignalAudioDirty();
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreSetSessionVolume(const char* devId, const char* sessionId, float vol) {
    if (vol < 0.0f) vol = 0.0f;
    if (vol > 1.0f) vol = 1.0f;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    DeviceEntry* d = FindDevLocked(devId);
    SessionEntry* s = FindSessLocked(d, sessionId);
    if (!s || !s->simpleVol) return -1;
    s->volume = vol;
    g_lastSelfAudioWriteMs.store((int64_t)GetTickCount64());
    HRESULT hr = s->simpleVol->SetMasterVolume(vol, nullptr);
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreSetSessionMute(const char* devId, const char* sessionId, int muted) {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    DeviceEntry* d = FindDevLocked(devId);
    SessionEntry* s = FindSessLocked(d, sessionId);
    if (!s || !s->simpleVol) return -1;
    s->isMuted = (muted != 0);
    g_lastSelfAudioWriteMs.store((int64_t)GetTickCount64());
    HRESULT hr = s->simpleVol->SetMute(muted ? TRUE : FALSE, nullptr);
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreSetSessionChannelVolume(const char* devId, const char* sessionId, int ch, float vol) {
    if (vol < 0.0f) vol = 0.0f;
    if (vol > 1.0f) vol = 1.0f;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    DeviceEntry* d = FindDevLocked(devId);
    SessionEntry* s = FindSessLocked(d, sessionId);
    if (!s || !s->chanVol || ch < 0 || ch >= s->channelCount) return -1;
    s->chVol[ch] = vol;
    HRESULT hr = s->chanVol->SetChannelVolume((UINT32)ch, vol, nullptr);
    return SUCCEEDED(hr) ? 0 : -1;
}

int AudioCoreMovePidToDevice(uint32_t pid, int flow, const char* targetDevId) {
    if (pid == 0) return -1;
    std::lock_guard<std::mutex> lk(g_audioMtx);
    EnsurePolicyInterfaces();
    if (!g_appPolicyConfig || !g_WindowsCreateString || !g_WindowsDeleteString) return -1;
    EDataFlow df = (flow == 0) ? eRender : eCapture;
    HSTRING hs = nullptr;
    if (targetDevId && targetDevId[0]) {
        std::wstring wid = Utf8ToWide(targetDevId);
        // Windows 21H2+ expects exact device endpoint string wrapped as HSTRING
        // Note: verify device exists first (EarTrumpet comment: invalid id silences the app!)
        if (!FindDevLocked(targetDevId)) return -1;
        g_WindowsCreateString(wid.c_str(), (UINT32)wid.size(), &hs);
    }
    HRESULT hr1 = g_appPolicyConfig->SetPersistedDefaultAudioEndpoint(pid, df, eConsole, hs);
    HRESULT hr2 = g_appPolicyConfig->SetPersistedDefaultAudioEndpoint(pid, df, eMultimedia, hs);
    HRESULT hr3 = g_appPolicyConfig->SetPersistedDefaultAudioEndpoint(pid, df, eCommunications, hs);
    if (hs) g_WindowsDeleteString(hs);
    SignalAudioDirty();
    return (SUCCEEDED(hr1) || SUCCEEDED(hr2) || SUCCEEDED(hr3)) ? 0 : -1;
}

int AudioCoreResetAllPersistedEndpoints() {
    std::lock_guard<std::mutex> lk(g_audioMtx);
    EnsurePolicyInterfaces();
    if (!g_appPolicyConfig) return -1;
    HRESULT hr = g_appPolicyConfig->ClearAllPersistedApplicationDefaultEndpoints();
    SignalAudioDirty();
    return SUCCEEDED(hr) ? 0 : -1;
}

std::wstring AudioCoreGetProcessPath(uint32_t pid) {
    return QueryProcessImagePath(pid);
}

std::wstring AudioCoreGetAppAumidOrPath(uint32_t pid) {
    if (pid == 0) return L"";
    HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (hp) {
        UINT32 len = 256;
        wchar_t buf[256] = {};
        if (GetApplicationUserModelId(hp, &len, buf) == ERROR_SUCCESS && len > 1) {
            CloseHandle(hp);
            return buf;
        }
        CloseHandle(hp);
    }
    return QueryProcessImagePath(pid);
}
