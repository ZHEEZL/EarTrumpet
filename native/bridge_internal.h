#pragma once
#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include <windows.h>
#include <windowsx.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shobjidl.h>
#include <psapi.h>
#include <commdlg.h>
#include <dwmapi.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <audiopolicy.h>
#include <functiondiscoverykeys_devpkey.h>
#include <propvarutil.h>
#include <appmodel.h>
#include <roapi.h>
#include <winstring.h>
#include <d2d1.h>
#include <dwrite.h>
#include <wincodec.h>
#include <winternl.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <map>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

#include "bridge_abi.h"

// Helpers shared across native translation units
std::string WideToUtf8(const wchar_t* w, int len = -1);
std::wstring Utf8ToWide(const char* s, int len = -1);
void CopyUtf8(char* dst, int dstSize, const std::string& src);
void PushEvent(const EtmEvent& ev);
void DrainEventKind(int kind);
void PostWakeMessage();
void SignalAudioDirty();
void RequestFlyoutRepaint();

extern HWND g_msgHwnd;
extern std::atomic<bool> g_headless;
extern std::atomic<bool> g_audioDirty;
extern std::atomic<bool> g_inAudioRefresh;
extern std::atomic<int64_t> g_lastSelfAudioWriteMs;
extern UINT g_wmTaskbarCreated;
extern UINT g_wmWake;

// Audio subsystem (audio_core.cpp)
int AudioCoreInit();
void AudioCoreShutdown();
int AudioCoreRefresh();
int AudioCorePollPeaks();
int AudioCoreGetDeviceCount();
int AudioCoreGetDeviceInfo(int idx, EtmDeviceInfo* outDev);
int AudioCoreGetSessionCount(int devIdx);
int AudioCoreGetSessionInfo(int devIdx, int sessIdx, EtmSessionInfo* outSess);
int AudioCoreSetDeviceVolume(const char* devId, float vol);
int AudioCoreSetDeviceMute(const char* devId, int muted);
int AudioCoreSetDeviceChannelVolume(const char* devId, int ch, float vol);
int AudioCoreSetDefaultDevice(const char* devId, int roleMask);
int AudioCoreSetSessionVolume(const char* devId, const char* sessionId, float vol);
int AudioCoreSetSessionMute(const char* devId, const char* sessionId, int muted);
int AudioCoreSetSessionChannelVolume(const char* devId, const char* sessionId, int ch, float vol);
int AudioCoreMovePidToDevice(uint32_t pid, int flow, const char* targetDevId);
int AudioCoreResetAllPersistedEndpoints();
std::wstring AudioCoreGetProcessPath(uint32_t pid);
std::wstring AudioCoreGetAppAumidOrPath(uint32_t pid);

// UI subsystem (ui_renderer.cpp)
int UiInit(HINSTANCE hInst);
void UiShutdown();
void UiApplyPreferredAppMode(bool dark);
void UiTrayUpdate(int visible, int volPct, int muted, int hasDevice, int style, int darkTheme, const char* tooltip);
void UiTrayEnsureRecreated();
int UiTrayShowMenu(const EtmMenuItem* items, int count, int screenX, int screenY, int darkMode);
void UiFlyoutShow(int wDip, int hDip, int darkMode, int backdropMode);
void UiFlyoutHide();
int UiFlyoutIsVisible();
void UiFlyoutResize(int wDip, int hDip);
void UiFlyoutPresent(const EtmDrawCmd* cmds, int cmdCount, const char* strPool, int poolLen, int wDip, int hDip, int darkMode, int backdropMode);
int UiFlyoutSaveBmp(const char* pathUtf8);
void UiFlyoutGetCursorDip(float* outX, float* outY);
int UiFlyoutGetPopupAnchor(int dipX, int dipY, int* outSx, int* outSy);
float UiGetTaskbarDpiScale();
int UiIsCursorOverTray();
bool UiHandleTrayMsg(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam);
void UiSetGlobalWheelHook(int enable);
void UiSetTickActive(int active);
void UiMixerShowOrToggle(int darkMode, int isRu);
void UiMixerHide();
int UiMixerIsVisible();
void UiMixerUpdate(const EtmMixerRow* rows, int rowCount, int darkMode, int isRu, int showPeaks, uint32_t accentArgb);
void UiSettingsShowOrFocus(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int ruleCount, int darkMode, uint32_t accentArgb);
void UiSettingsUpdate(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int ruleCount, int darkMode, uint32_t accentArgb);
int UiSettingsIsVisible();
