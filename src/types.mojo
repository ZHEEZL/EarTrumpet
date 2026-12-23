"""Shared C-ABI types and constants mirroring native/bridge_abi.h."""

# Event kinds
comptime ETM_EV_NONE: Int32 = 0
comptime ETM_EV_QUIT: Int32 = 1
comptime ETM_EV_TRAY_LEFT: Int32 = 2
comptime ETM_EV_TRAY_RIGHT: Int32 = 3
comptime ETM_EV_TRAY_MIDDLE: Int32 = 4
comptime ETM_EV_TRAY_WHEEL: Int32 = 5
comptime ETM_EV_AUDIO_DIRTY: Int32 = 6
comptime ETM_EV_THEME_CHANGED: Int32 = 7
comptime ETM_EV_HOTKEY: Int32 = 8
comptime ETM_EV_FLYOUT_POINTER: Int32 = 9
comptime ETM_EV_FLYOUT_KEY: Int32 = 10
comptime ETM_EV_FLYOUT_CHAR: Int32 = 11
comptime ETM_EV_FLYOUT_DEACTIVATE: Int32 = 12
comptime ETM_EV_MENU_CMD: Int32 = 13
comptime ETM_EV_TICK: Int32 = 14
comptime ETM_EV_GLOBAL_WHEEL: Int32 = 15
comptime ETM_EV_MIXER_CLOSE: Int32 = 16
comptime ETM_EV_SETTINGS_CHANGED: Int32 = 17
comptime ETM_EV_SETTINGS_HOTKEY: Int32 = 18
comptime ETM_EV_MIXER_ACTION: Int32 = 19
comptime ETM_EV_TASKBAR_CREATED: Int32 = 20
comptime ETM_EV_RULE_DELETE: Int32 = 21
comptime ETM_EV_SETTINGS_ACTION: Int32 = 22
comptime ETM_EV_OPEN_SETTINGS: Int32 = 23
comptime ETM_EV_OPEN_MIXER: Int32 = 24
comptime ETM_EV_TRAY_HOVER: Int32 = 25

# Pointer sub-kinds
comptime ETM_PTR_MOVE: Int32 = 0
comptime ETM_PTR_DOWN: Int32 = 1
comptime ETM_PTR_UP: Int32 = 2
comptime ETM_PTR_RIGHT_UP: Int32 = 3
comptime ETM_PTR_LEAVE: Int32 = 4
comptime ETM_PTR_WHEEL: Int32 = 5
comptime ETM_PTR_MIDDLE_UP: Int32 = 6

# Draw command kinds
comptime ETM_CMD_CLEAR: Int32 = 0
comptime ETM_CMD_ROUND_RECT: Int32 = 1
comptime ETM_CMD_TEXT: Int32 = 2
comptime ETM_CMD_APP_ICON: Int32 = 3
comptime ETM_CMD_DEV_ICON: Int32 = 4
comptime ETM_CMD_LINE: Int32 = 5
comptime ETM_CMD_CLIP_PUSH: Int32 = 6
comptime ETM_CMD_CLIP_POP: Int32 = 7
comptime ETM_CMD_GRAD_RECT: Int32 = 8
comptime ETM_CMD_CIRCLE: Int32 = 9

# Text flags
comptime ETM_TXT_LEFT: Int32 = 0
comptime ETM_TXT_CENTER: Int32 = 1
comptime ETM_TXT_RIGHT: Int32 = 2
comptime ETM_TXT_BOLD: Int32 = 4
comptime ETM_TXT_SEMIBOLD: Int32 = 8
comptime ETM_TXT_GLYPH: Int32 = 16
comptime ETM_TXT_ELLIPSIS: Int32 = 32
comptime ETM_TXT_VCENTER: Int32 = 64
comptime ETM_TXT_WRAP: Int32 = 128
comptime ETM_TXT_MONO: Int32 = 256

# Hotkey IDs (1-indexed)
comptime ETM_HK_FLYOUT: Int32 = 1
comptime ETM_HK_MIXER: Int32 = 2
comptime ETM_HK_SETTINGS: Int32 = 3
comptime ETM_HK_MASTER_MUTE: Int32 = 4
comptime ETM_HK_MIC_MUTE: Int32 = 5
comptime ETM_HK_VOL_UP: Int32 = 6
comptime ETM_HK_VOL_DOWN: Int32 = 7
comptime ETM_HK_ABS_VOL_UP: Int32 = 8
comptime ETM_HK_ABS_VOL_DOWN: Int32 = 9

# Menu command IDs
comptime ETM_MCMD_SET_DEFAULT_DEV: Int32 = 100
comptime ETM_MCMD_SET_COMM_DEV: Int32 = 101
comptime ETM_MCMD_OPEN_MIXER: Int32 = 200
comptime ETM_MCMD_OPEN_SETTINGS: Int32 = 201
comptime ETM_MCMD_EXIT: Int32 = 202
comptime ETM_MCMD_LEGACY_MIXER: Int32 = 203
comptime ETM_MCMD_CPL_PLAYBACK: Int32 = 204
comptime ETM_MCMD_CPL_RECORDING: Int32 = 205
comptime ETM_MCMD_CPL_SOUNDS: Int32 = 206
comptime ETM_MCMD_URI_SOUND: Int32 = 207
comptime ETM_MCMD_URI_APPS_VOL: Int32 = 208
comptime ETM_MCMD_TOGGLE_EXPAND: Int32 = 209
comptime ETM_MCMD_PIN_APP: Int32 = 300
comptime ETM_MCMD_HIDE_APP: Int32 = 301
comptime ETM_MCMD_SAVE_RULE: Int32 = 302
comptime ETM_MCMD_REMOVE_RULE: Int32 = 303
comptime ETM_MCMD_OPEN_LOCATION: Int32 = 304
comptime ETM_MCMD_MOVE_APP_DEFAULT: Int32 = 305
comptime ETM_MCMD_MOVE_APP_DEV: Int32 = 310
comptime ETM_MCMD_RESET_ENDPOINTS: Int32 = 390
comptime ETM_MCMD_TOGGLE_MUTE_APP: Int32 = 391
comptime ETM_MCMD_TOGGLE_CHANNELS: Int32 = 392
comptime ETM_MCMD_SHOW_HIDDEN: Int32 = 393
comptime ETM_MCMD_MUTE_ALL: Int32 = 394
comptime ETM_MCMD_UNMUTE_ALL: Int32 = 395
comptime ETM_MCMD_UNHIDE_APP: Int32 = 396
comptime ETM_MCMD_CURVE_LINEAR: Int32 = 397
comptime ETM_MCMD_CURVE_LOG: Int32 = 398
comptime ETM_MCMD_CURVE_CUBE: Int32 = 399

# Menu item flags
comptime MENU_CHECKED: Int32 = 1
comptime MENU_DISABLED: Int32 = 2
comptime MENU_SEPARATOR: Int32 = 4
comptime MENU_SUBMENU_START: Int32 = 8
comptime MENU_SUBMENU_END: Int32 = 16

# Flow kinds
comptime FLOW_RENDER: Int32 = 0
comptime FLOW_CAPTURE: Int32 = 1

# Volume curve kinds
comptime CURVE_LINEAR: Int32 = 0
comptime CURVE_EARTRUMPET_LOG: Int32 = 1
comptime CURVE_PERCEPTUAL_CUBE: Int32 = 2

# Theme modes
comptime THEME_AUTO: Int32 = 0
comptime THEME_DARK: Int32 = 1
comptime THEME_LIGHT: Int32 = 2

# Backdrop modes
comptime BACKDROP_ACRYLIC: Int32 = 0
comptime BACKDROP_MICA: Int32 = 1
comptime BACKDROP_SOLID: Int32 = 2

# Language modes
comptime LANG_AUTO: Int32 = 0
comptime LANG_RU: Int32 = 1
comptime LANG_EN: Int32 = 2

# Win32 Virtual Keys
comptime VK_BACK: Int32 = 0x08
comptime VK_TAB: Int32 = 0x09
comptime VK_RETURN: Int32 = 0x0D
comptime VK_ESCAPE: Int32 = 0x1B
comptime VK_LEFT: Int32 = 0x25
comptime VK_UP: Int32 = 0x26
comptime VK_RIGHT: Int32 = 0x27
comptime VK_DOWN: Int32 = 0x28
comptime VK_DELETE: Int32 = 0x2E
comptime VK_F: Int32 = 0x46
comptime VK_M: Int32 = 0x4D


struct EtmEvent(Copyable, Movable):
    var kind: Int32
    var arg0: Int32
    var arg1: Int32
    var arg2: Int32
    var x: Float32
    var y: Float32
    var f0: Float32
    var reserved: Int32

    def __init__(out self):
        self.kind = 0
        self.arg0 = 0
        self.arg1 = 0
        self.arg2 = 0
        self.x = 0.0
        self.y = 0.0
        self.f0 = 0.0
        self.reserved = 0


struct EtmDeviceInfo(Copyable, Movable):
    var id: Array[UInt8, 256]
    var name: Array[UInt8, 256]
    var flow: Int32
    var is_default_media: Int32
    var is_default_comm: Int32
    var is_muted: Int32
    var volume: Float32
    var peak_l: Float32
    var peak_r: Float32
    var channel_count: Int32
    var ch_vol: Array[Float32, 8]

    def __init__(out self):
        self.id = Array[UInt8, 256](fill=0)
        self.name = Array[UInt8, 256](fill=0)
        self.flow = 0
        self.is_default_media = 0
        self.is_default_comm = 0
        self.is_muted = 0
        self.volume = 0.0
        self.peak_l = 0.0
        self.peak_r = 0.0
        self.channel_count = 0
        self.ch_vol = Array[Float32, 8](fill=1.0)


struct EtmSessionInfo(Copyable, Movable):
    var dev_idx: Int32
    var pid: UInt32
    var state: Int32
    var is_muted: Int32
    var is_system_sounds: Int32
    var is_desktop_app: Int32
    var volume: Float32
    var peak_l: Float32
    var peak_r: Float32
    var channel_count: Int32
    var ch_vol: Array[Float32, 8]
    var display_name: Array[UInt8, 256]
    var exe_name: Array[UInt8, 128]
    var app_id: Array[UInt8, 512]
    var grouping: Array[UInt8, 64]
    var session_id: Array[UInt8, 256]
    var persisted_dev_id: Array[UInt8, 256]

    def __init__(out self):
        self.dev_idx = 0
        self.pid = 0
        self.state = 0
        self.is_muted = 0
        self.is_system_sounds = 0
        self.is_desktop_app = 1
        self.volume = 1.0
        self.peak_l = 0.0
        self.peak_r = 0.0
        self.channel_count = 0
        self.ch_vol = Array[Float32, 8](fill=1.0)
        self.display_name = Array[UInt8, 256](fill=0)
        self.exe_name = Array[UInt8, 128](fill=0)
        self.app_id = Array[UInt8, 512](fill=0)
        self.grouping = Array[UInt8, 64](fill=0)
        self.session_id = Array[UInt8, 256](fill=0)
        self.persisted_dev_id = Array[UInt8, 256](fill=0)


@fieldwise_init
struct EtmDrawCmd(Copyable, Movable):
    var kind: Int32
    var flags: Int32
    var x: Float32
    var y: Float32
    var w: Float32
    var h: Float32
    var radius: Float32
    var stroke_w: Float32
    var color: UInt32
    var color2: UInt32
    var font_size: Float32
    var text_offset: Int32
    var text_len: Int32
    var icon_pid: UInt32


struct EtmMenuItem(Copyable, Movable):
    var id: Int32
    var flags: Int32
    var text: Array[UInt8, 256]

    def __init__(out self):
        self.id = 0
        self.flags = 0
        self.text = Array[UInt8, 256](fill=0)


struct EtmSettingsSnapshot(Copyable, Movable):
    var theme_mode: Int32
    var backdrop_mode: Int32
    var lang_mode: Int32
    var volume_curve: Int32
    var tray_icon_style: Int32
    var scroll_tray: Int32
    var scroll_global: Int32
    var show_peak_meters: Int32
    var show_hidden: Int32
    var is_expanded: Int32
    var autostart: Int32
    var active_tab: Int32
    var hk_vk: Array[Int32, 9]
    var hk_mods: Array[Int32, 9]
    var rule_count: Int32
    var version_label: Int32
    var readout_mode: Int32

    def __init__(out self):
        self.theme_mode = 0
        self.backdrop_mode = 0
        self.lang_mode = 0
        self.volume_curve = 1
        self.tray_icon_style = 0
        self.scroll_tray = 1
        self.scroll_global = 0
        self.show_peak_meters = 1
        self.show_hidden = 0
        self.is_expanded = 0
        self.autostart = 0
        self.active_tab = 0
        self.hk_vk = Array[Int32, 9](fill=0)
        self.hk_mods = Array[Int32, 9](fill=0)
        self.rule_count = 0
        self.version_label = 1
        self.readout_mode = 0


struct EtmRuleDisplay(Copyable, Movable):
    var label: Array[UInt8, 128]
    var detail: Array[UInt8, 256]

    def __init__(out self):
        self.label = Array[UInt8, 128](fill=0)
        self.detail = Array[UInt8, 256](fill=0)


struct EtmMixerRow(Copyable, Movable):
    var is_device: Int32
    var dev_idx: Int32
    var sess_idx: Int32
    var is_muted: Int32
    var is_default: Int32
    var is_active: Int32
    var is_pinned: Int32
    var is_system_sounds: Int32
    var flow: Int32
    var pid: UInt32
    var display_vol: Float32
    var peak_l: Float32
    var peak_r: Float32
    var hold_l: Float32
    var hold_r: Float32
    var title: Array[UInt8, 192]
    var subtitle: Array[UInt8, 192]
    var icon_key: Array[UInt8, 256]

    def __init__(out self):
        self.is_device = 0
        self.dev_idx = 0
        self.sess_idx = 0
        self.is_muted = 0
        self.is_default = 0
        self.is_active = 0
        self.is_pinned = 0
        self.is_system_sounds = 0
        self.flow = 0
        self.pid = 0
        self.display_vol = 0.0
        self.peak_l = 0.0
        self.peak_r = 0.0
        self.hold_l = 0.0
        self.hold_r = 0.0
        self.title = Array[UInt8, 192](fill=0)
        self.subtitle = Array[UInt8, 192](fill=0)
        self.icon_key = Array[UInt8, 256](fill=0)


def c_array_to_string[N: Int](arr: Array[UInt8, N]) -> String:
    """Decode a NUL-terminated UTF-8 fixed byte array into a Mojo String."""
    var n = 0
    while n < N and arr[n] != 0:
        n += 1
    if n == 0:
        return String("")
    var buf = List[UInt8](capacity=n)
    for i in range(n):
        buf.append(arr[i])
    return String(from_utf8_lossy=buf)


def string_to_c_array[N: Int](mut arr: Array[UInt8, N], s: String):
    """Copy UTF-8 string bytes into a NUL-terminated fixed array."""
    var bytes = s.as_bytes()
    var n = len(bytes)
    if n >= N:
        n = N - 1
    for i in range(n):
        arr[i] = bytes[i]
    for i in range(n, N):
        arr[i] = 0


def make_menu_item(id: Int32, flags: Int32, text: String) -> EtmMenuItem:
    var item = EtmMenuItem()
    item.id = id
    item.flags = flags
    string_to_c_array(item.text, text)
    return item^


def make_menu_sep() -> EtmMenuItem:
    var item = EtmMenuItem()
    item.flags = MENU_SEPARATOR
    return item^
