#pragma once
#include <stdint.h>

#ifdef _WIN32
#define ETM_API __declspec(dllexport)
#else
#define ETM_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

// Event kinds returned by etm_poll_event
enum EtmEventKind {
    ETM_EV_NONE = 0,
    ETM_EV_QUIT = 1,
    ETM_EV_TRAY_LEFT = 2,
    ETM_EV_TRAY_RIGHT = 3,
    ETM_EV_TRAY_MIDDLE = 4,
    ETM_EV_TRAY_WHEEL = 5,
    ETM_EV_AUDIO_DIRTY = 6,
    ETM_EV_THEME_CHANGED = 7,
    ETM_EV_HOTKEY = 8,
    ETM_EV_FLYOUT_POINTER = 9,
    ETM_EV_FLYOUT_KEY = 10,
    ETM_EV_FLYOUT_CHAR = 11,
    ETM_EV_FLYOUT_DEACTIVATE = 12,
    ETM_EV_MENU_CMD = 13,
    ETM_EV_TICK = 14,
    ETM_EV_GLOBAL_WHEEL = 15,
    ETM_EV_MIXER_CLOSE = 16,
    ETM_EV_SETTINGS_CHANGED = 17,
    ETM_EV_SETTINGS_HOTKEY = 18,
    ETM_EV_MIXER_ACTION = 19,
    ETM_EV_TASKBAR_CREATED = 20,
    ETM_EV_RULE_DELETE = 21,
    ETM_EV_SETTINGS_ACTION = 22,
    ETM_EV_OPEN_SETTINGS = 23,
    ETM_EV_OPEN_MIXER = 24,
    ETM_EV_TRAY_HOVER = 25,
};

// Pointer sub-kinds (ETM_EV_FLYOUT_POINTER arg0)
enum EtmPointerKind {
    ETM_PTR_MOVE = 0,
    ETM_PTR_DOWN = 1,
    ETM_PTR_UP = 2,
    ETM_PTR_RIGHT_UP = 3,
    ETM_PTR_LEAVE = 4,
    ETM_PTR_WHEEL = 5,
    ETM_PTR_MIDDLE_UP = 6,
};

// Draw command kinds (Mojo -> Bridge Direct2D/DirectWrite)
enum EtmDrawKind {
    ETM_CMD_CLEAR = 0,
    ETM_CMD_ROUND_RECT = 1,
    ETM_CMD_TEXT = 2,
    ETM_CMD_APP_ICON = 3,
    ETM_CMD_DEV_ICON = 4,
    ETM_CMD_LINE = 5,
    ETM_CMD_CLIP_PUSH = 6,
    ETM_CMD_CLIP_POP = 7,
    ETM_CMD_GRAD_RECT = 8,
    ETM_CMD_CIRCLE = 9,
};

// Text flags for ETM_CMD_TEXT
enum EtmTextFlags {
    ETM_TXT_LEFT = 0,
    ETM_TXT_CENTER = 1,
    ETM_TXT_RIGHT = 2,
    ETM_TXT_BOLD = 4,
    ETM_TXT_SEMIBOLD = 8,
    ETM_TXT_GLYPH = 16,       // Use Segoe Fluent Icons / Segoe MDL2 Assets
    ETM_TXT_ELLIPSIS = 32,
    ETM_TXT_VCENTER = 64,
    ETM_TXT_WRAP = 128,
    ETM_TXT_MONO = 256,
};

// Hotkey IDs
enum EtmHotkeyId {
    ETM_HK_FLYOUT = 1,
    ETM_HK_MIXER = 2,
    ETM_HK_SETTINGS = 3,
    ETM_HK_MASTER_MUTE = 4,
    ETM_HK_MIC_MUTE = 5,
    ETM_HK_VOL_UP = 6,
    ETM_HK_VOL_DOWN = 7,
    ETM_HK_ABS_VOL_UP = 8,
    ETM_HK_ABS_VOL_DOWN = 9,
};

// Menu command IDs
enum EtmMenuCmd {
    ETM_MCMD_SET_DEFAULT_DEV = 100,
    ETM_MCMD_SET_COMM_DEV = 101,
    ETM_MCMD_OPEN_MIXER = 200,
    ETM_MCMD_OPEN_SETTINGS = 201,
    ETM_MCMD_EXIT = 202,
    ETM_MCMD_LEGACY_MIXER = 203,
    ETM_MCMD_CPL_PLAYBACK = 204,
    ETM_MCMD_CPL_RECORDING = 205,
    ETM_MCMD_CPL_SOUNDS = 206,
    ETM_MCMD_URI_SOUND = 207,
    ETM_MCMD_URI_APPS_VOL = 208,
    ETM_MCMD_TOGGLE_EXPAND = 209,
    ETM_MCMD_PIN_APP = 300,
    ETM_MCMD_HIDE_APP = 301,
    ETM_MCMD_SAVE_RULE = 302,
    ETM_MCMD_REMOVE_RULE = 303,
    ETM_MCMD_OPEN_LOCATION = 304,
    ETM_MCMD_MOVE_APP_DEFAULT = 305,
    ETM_MCMD_MOVE_APP_DEV = 310, // + device index (up to 64 devices)
    ETM_MCMD_RESET_ENDPOINTS = 390,
    ETM_MCMD_TOGGLE_MUTE_APP = 391,
    ETM_MCMD_TOGGLE_CHANNELS = 392,
    ETM_MCMD_SHOW_HIDDEN = 393,
    ETM_MCMD_MUTE_ALL = 394,
    ETM_MCMD_UNMUTE_ALL = 395,
    ETM_MCMD_UNHIDE_APP = 396,
    ETM_MCMD_CURVE_LINEAR = 397,
    ETM_MCMD_CURVE_LOG = 398,
    ETM_MCMD_CURVE_CUBE = 399,
};

typedef struct EtmEvent {
    int32_t kind;
    int32_t arg0;
    int32_t arg1;
    int32_t arg2;
    float x;
    float y;
    float f0;
    int32_t reserved;
} EtmEvent;

typedef struct EtmDeviceInfo {
    char id[256];
    char name[256];
    int32_t flow;             // 0 = render (playback), 1 = capture (recording)
    int32_t is_default_media;
    int32_t is_default_comm;
    int32_t is_muted;
    float volume;             // linear scalar [0..1]
    float peak_l;
    float peak_r;
    int32_t channel_count;
    float ch_vol[8];
} EtmDeviceInfo;

typedef struct EtmSessionInfo {
    int32_t dev_idx;
    uint32_t pid;
    int32_t state;            // 0 = inactive, 1 = active, 2 = expired
    int32_t is_muted;
    int32_t is_system_sounds;
    int32_t is_desktop_app;
    float volume;             // linear scalar [0..1]
    float peak_l;
    float peak_r;
    int32_t channel_count;
    float ch_vol[8];
    char display_name[256];
    char exe_name[128];
    char app_id[512];
    char grouping[64];
    char session_id[256];
    char persisted_dev_id[256];
} EtmSessionInfo;

typedef struct EtmDrawCmd {
    int32_t kind;
    int32_t flags;
    float x;
    float y;
    float w;
    float h;
    float radius;
    float stroke_w;
    uint32_t color;           // ARGB
    uint32_t color2;          // ARGB
    float font_size;
    int32_t text_offset;      // offset into UTF-8 string pool
    int32_t text_len;         // byte length in pool
    uint32_t icon_pid;
} EtmDrawCmd;

typedef struct EtmMenuItem {
    int32_t id;
    int32_t flags;            // bit0=checked, bit1=disabled, bit2=separator, bit3=submenu_header, bit4=submenu_end
    char text[256];
} EtmMenuItem;

typedef struct EtmSettingsSnapshot {
    int32_t theme_mode;       // 0=auto, 1=dark, 2=light
    int32_t backdrop_mode;    // 0=acrylic, 1=mica, 2=solid
    int32_t lang_mode;        // 0=auto, 1=ru, 2=en
    int32_t volume_curve;     // 0=linear, 1=eartrumpet_log, 2=perceptual_cube
    int32_t tray_icon_style;  // 0=system, 1=system_badge, 2=eartrumpet
    int32_t scroll_tray;
    int32_t scroll_global;
    int32_t show_peak_meters;
    int32_t show_hidden;
    int32_t is_expanded;
    int32_t autostart;
    int32_t active_tab;       // 0=playback, 1=recording
    int32_t hk_vk[9];         // 0-indexed by (hk_id - 1)
    int32_t hk_mods[9];
    int32_t rule_count;
    int32_t version_label;
    int32_t readout_mode;     // 0=0-100 (default), 1=dB while hover/drag, 2=always dB
} EtmSettingsSnapshot;

typedef struct EtmRuleDisplay {
    char label[128];
    char detail[256];
} EtmRuleDisplay;

typedef struct EtmMixerRow {
    int32_t is_device;
    int32_t dev_idx;
    int32_t sess_idx;
    int32_t is_muted;
    int32_t is_default;
    int32_t is_active;
    int32_t is_pinned;
    int32_t is_system_sounds;
    int32_t flow;
    uint32_t pid;
    float display_vol;        // [0..1] curved
    float peak_l;
    float peak_r;
    float hold_l;
    float hold_r;
    char title[192];
    char subtitle[192];
    char icon_key[256];
} EtmMixerRow;

// Lifecycle & event loop
ETM_API int32_t etm_init(int32_t headless);
ETM_API void etm_shutdown(void);
ETM_API int32_t etm_take_single_instance(const char* mutex_name);
ETM_API int32_t etm_poll_event(EtmEvent* out_ev, int32_t timeout_ms);
ETM_API void etm_request_quit(void);
ETM_API void etm_set_tick_active(int32_t active);

// System info & theme
ETM_API int32_t etm_is_system_light_theme(void);
ETM_API uint32_t etm_get_accent_argb(void);
ETM_API int32_t etm_is_windows_ru(void);
ETM_API int32_t etm_get_win_build(void);
ETM_API int32_t etm_get_animations_enabled(void);
ETM_API int32_t etm_get_appdata_dir(char* out_buf, int32_t buf_len);
ETM_API int32_t etm_get_exe_dir(char* out_buf, int32_t buf_len);
ETM_API int32_t etm_get_autostart(void);
ETM_API int32_t etm_set_autostart(int32_t enable);
ETM_API void etm_write_stdout(const char* utf8_text);
ETM_API int32_t etm_get_arg_count(void);
ETM_API int32_t etm_get_arg(int32_t idx, char* out_buf, int32_t buf_len);
ETM_API int64_t etm_get_tick_ms(void);
ETM_API uint32_t etm_get_working_set_kb(void);
ETM_API void etm_shell_open(const char* target);
ETM_API void etm_open_control_panel(const char* page);
ETM_API void etm_open_sound_settings(const char* page);
ETM_API void etm_open_legacy_mixer(void);
ETM_API void etm_open_app_location(uint32_t pid);
ETM_API void etm_show_message_box(const char* title, const char* body);
ETM_API int32_t etm_save_text_dialog(const char* default_name, const char* utf8_text);

// Core Audio
ETM_API int32_t etm_audio_refresh(void);
ETM_API int32_t etm_audio_poll_peaks(void);
ETM_API int32_t etm_get_device_count(void);
ETM_API int32_t etm_get_device_info(int32_t idx, EtmDeviceInfo* out_dev);
ETM_API int32_t etm_get_session_count(int32_t dev_idx);
ETM_API int32_t etm_get_session_info(int32_t dev_idx, int32_t sess_idx, EtmSessionInfo* out_sess);
ETM_API int32_t etm_set_device_volume(const char* dev_id, float linear_vol);
ETM_API int32_t etm_set_device_mute(const char* dev_id, int32_t muted);
ETM_API int32_t etm_set_device_channel_volume(const char* dev_id, int32_t ch, float linear_vol);
ETM_API int32_t etm_set_default_device(const char* dev_id, int32_t role_mask);
ETM_API int32_t etm_set_session_volume(const char* dev_id, const char* session_id, float linear_vol);
ETM_API int32_t etm_set_session_mute(const char* dev_id, const char* session_id, int32_t muted);
ETM_API int32_t etm_set_session_channel_volume(const char* dev_id, const char* session_id, int32_t ch, float linear_vol);
ETM_API int32_t etm_move_pid_to_device(uint32_t pid, int32_t flow, const char* target_dev_id);
ETM_API int32_t etm_reset_all_persisted_endpoints(void);

// Tray icon, hotkeys, mouse hook
ETM_API void etm_tray_update(int32_t visible, int32_t vol_pct, int32_t muted, int32_t has_device, int32_t style, int32_t dark_theme, const char* tooltip);
ETM_API int32_t etm_tray_show_menu(const EtmMenuItem* items, int32_t count, int32_t screen_x, int32_t screen_y, int32_t dark_mode);
ETM_API void etm_register_hotkey(int32_t hk_id, int32_t vk, int32_t mods);
ETM_API void etm_unregister_hotkey(int32_t hk_id);
ETM_API void etm_set_global_wheel_hook(int32_t enable);

// Flyout window (Direct2D/DirectWrite software composited)
ETM_API void etm_flyout_show(int32_t width_dip, int32_t height_dip, int32_t dark_mode, int32_t backdrop_mode);
ETM_API void etm_flyout_hide(void);
ETM_API int32_t etm_flyout_is_visible(void);
ETM_API void etm_flyout_resize(int32_t width_dip, int32_t height_dip);
ETM_API void etm_flyout_present(const EtmDrawCmd* cmds, int32_t cmd_count, const char* str_pool, int32_t pool_len, int32_t width_dip, int32_t height_dip, int32_t dark_mode, int32_t backdrop_mode);
ETM_API int32_t etm_flyout_save_bmp(const char* path_utf8);
ETM_API void etm_flyout_get_cursor_dip(float* out_x, float* out_y);
ETM_API int32_t etm_flyout_get_popup_anchor(int32_t dip_x, int32_t dip_y, int32_t* out_sx, int32_t* out_sy);
ETM_API float etm_get_taskbar_dpi_scale(void);
ETM_API int32_t etm_flyout_is_cursor_over_tray(void);

// Full Mixer & Settings windows
ETM_API void etm_mixer_show_or_toggle(int32_t dark_mode, int32_t is_ru);
ETM_API void etm_mixer_hide(void);
ETM_API int32_t etm_mixer_is_visible(void);
ETM_API void etm_mixer_update(const EtmMixerRow* rows, int32_t row_count, int32_t dark_mode, int32_t is_ru, int32_t show_peaks, uint32_t accent_argb);

ETM_API void etm_settings_show_or_focus(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int32_t rule_count, int32_t dark_mode, uint32_t accent_argb);
ETM_API void etm_settings_update(const EtmSettingsSnapshot* snap, const EtmRuleDisplay* rules, int32_t rule_count, int32_t dark_mode, uint32_t accent_argb);
ETM_API int32_t etm_settings_is_visible(void);

#ifdef __cplusplus
}
#endif
