"""EarTrumpet Mojo — native Windows x64 Core Audio tray mixer written in Mojo 1.4.0."""

from types import (
    EtmEvent,
    EtmDeviceInfo,
    EtmSessionInfo,
    EtmMenuItem,
    EtmRuleDisplay,
    EtmMixerRow,
    ETM_EV_QUIT,
    ETM_EV_TRAY_LEFT,
    ETM_EV_TRAY_RIGHT,
    ETM_EV_TRAY_MIDDLE,
    ETM_EV_TRAY_WHEEL,
    ETM_EV_AUDIO_DIRTY,
    ETM_EV_THEME_CHANGED,
    ETM_EV_HOTKEY,
    ETM_EV_FLYOUT_POINTER,
    ETM_EV_FLYOUT_KEY,
    ETM_EV_FLYOUT_CHAR,
    ETM_EV_FLYOUT_DEACTIVATE,
    ETM_EV_TICK,
    ETM_EV_GLOBAL_WHEEL,
    ETM_EV_MIXER_CLOSE,
    ETM_EV_SETTINGS_CHANGED,
    ETM_EV_SETTINGS_HOTKEY,
    ETM_EV_MIXER_ACTION,
    ETM_EV_TASKBAR_CREATED,
    ETM_EV_RULE_DELETE,
    ETM_EV_SETTINGS_ACTION,
    ETM_PTR_MOVE,
    ETM_PTR_DOWN,
    ETM_PTR_UP,
    ETM_PTR_RIGHT_UP,
    ETM_PTR_LEAVE,
    ETM_PTR_WHEEL,
    ETM_PTR_MIDDLE_UP,
    ETM_HK_FLYOUT,
    ETM_HK_MIXER,
    ETM_HK_SETTINGS,
    ETM_HK_MASTER_MUTE,
    ETM_HK_MIC_MUTE,
    ETM_HK_VOL_UP,
    ETM_HK_VOL_DOWN,
    ETM_HK_ABS_VOL_UP,
    ETM_HK_ABS_VOL_DOWN,
    ETM_MCMD_SET_DEFAULT_DEV,
    ETM_MCMD_SET_COMM_DEV,
    ETM_MCMD_OPEN_MIXER,
    ETM_MCMD_OPEN_SETTINGS,
    ETM_MCMD_EXIT,
    ETM_MCMD_LEGACY_MIXER,
    ETM_MCMD_CPL_PLAYBACK,
    ETM_MCMD_CPL_RECORDING,
    ETM_MCMD_CPL_SOUNDS,
    ETM_MCMD_URI_SOUND,
    ETM_MCMD_URI_APPS_VOL,
    ETM_MCMD_TOGGLE_EXPAND,
    ETM_MCMD_PIN_APP,
    ETM_MCMD_HIDE_APP,
    ETM_MCMD_SAVE_RULE,
    ETM_MCMD_REMOVE_RULE,
    ETM_MCMD_OPEN_LOCATION,
    ETM_MCMD_MOVE_APP_DEFAULT,
    ETM_MCMD_MOVE_APP_DEV,
    ETM_MCMD_RESET_ENDPOINTS,
    ETM_MCMD_TOGGLE_MUTE_APP,
    ETM_MCMD_TOGGLE_CHANNELS,
    ETM_MCMD_SHOW_HIDDEN,
    ETM_MCMD_MUTE_ALL,
    ETM_MCMD_UNMUTE_ALL,
    ETM_MCMD_CURVE_LINEAR,
    ETM_MCMD_CURVE_LOG,
    ETM_MCMD_CURVE_CUBE,
    MENU_CHECKED,
    MENU_DISABLED,
    MENU_SUBMENU_START,
    MENU_SUBMENU_END,
    FLOW_RENDER,
    FLOW_CAPTURE,
    THEME_DARK,
    THEME_LIGHT,
    LANG_RU,
    LANG_EN,
    VK_BACK,
    VK_ESCAPE,
    VK_F,
    VK_M,
    string_to_c_array,
    make_menu_item,
    make_menu_sep,
)
from audio_math import (
    clamp01,
    display_to_linear,
    linear_to_display,
    to_volume_pct,
    format_db,
    should_auto_mute,
    adaptive_wheel_step,
)
from config import AppConfig, load_config, save_config
from model import AudioStateModel
from bridge import AudioBridge
from ui_layout import (
    DrawList,
    FlyoutUIState,
    FLYOUT_W,
    HIT_TAB_PLAYBACK,
    HIT_TAB_RECORDING,
    HIT_CURVE_CHIP,
    HIT_EXPAND_BTN,
    HIT_SEARCH_BOX,
    HIT_SEARCH_CLEAR,
    HIT_DEV_MUTE,
    HIT_DEV_SLIDER,
    HIT_DEV_STAR,
    HIT_DEV_HEADER,
    HIT_APP_MUTE,
    HIT_APP_SLIDER,
    HIT_APP_ROUTE,
    HIT_APP_ROW,
    HIT_APP_CH_L,
    HIT_APP_CH_R,
    HIT_DEV_CH_L,
    HIT_DEV_CH_R,
    HIT_BTN_MIXER,
    HIT_BTN_SETTINGS,
    HIT_BTN_SOUND_CPL,
    HIT_BTN_EXIT,
    HIT_MIXER_BACK,
    build_flyout_scene,
    hit_test,
)
from i18n import (
    s_app_title,
    s_muted,
    s_no_devices,
    s_legacy_menu,
    s_legacy_mixer,
    s_cpl_playback,
    s_cpl_recording,
    s_cpl_sounds,
    s_open_sound_settings,
    s_open_apps_vol,
    s_mixer,
    s_settings,
    s_exit,
    s_set_default_media,
    s_set_default_comm,
    s_route_to,
    s_route_default,
    s_pin_app,
    s_hide_app,
    s_save_rule,
    s_remove_rule,
    s_open_location,
    s_toggle_mute,
    s_toggle_channels,
    s_mute_all,
    s_unmute_all,
    s_reset_routing,
    s_show_hidden,
)


def _utf8_pop_last_char(s: String) -> String:
    var b = s.as_bytes()
    var n = len(b)
    if n == 0:
        return String("")
    var end = n - 1
    while end > 0 and (b[end] & 0xC0) == 0x80:
        end -= 1
    var out = List[UInt8](capacity=end)
    for i in range(end):
        out.append(b[i])
    return String(from_utf8_lossy=out)


def _codepoint_to_utf8(cp: Int32) -> String:
    var c = Int(cp)
    var out = List[UInt8]()
    if c < 0x80:
        out.append(UInt8(c))
    elif c < 0x800:
        out.append(UInt8(0xC0 | (c >> 6)))
        out.append(UInt8(0x80 | (c & 0x3F)))
    elif c < 0x10000:
        out.append(UInt8(0xE0 | (c >> 12)))
        out.append(UInt8(0x80 | ((c >> 6) & 0x3F)))
        out.append(UInt8(0x80 | (c & 0x3F)))
    else:
        out.append(UInt8(0xF0 | (c >> 18)))
        out.append(UInt8(0x80 | ((c >> 12) & 0x3F)))
        out.append(UInt8(0x80 | ((c >> 6) & 0x3F)))
        out.append(UInt8(0x80 | (c & 0x3F)))
    return String(from_utf8_lossy=out)


struct AppController:
    var bridge: AudioBridge
    var cfg: AppConfig
    var cfg_path: String
    var model: AudioStateModel
    var dl: DrawList
    var ui: FlyoutUIState
    var sys_light: Bool
    var sys_ru: Bool
    var accent: UInt32
    var last_tick_ms: Int64
    var last_wheel_ms: Int64
    var applied_rule_keys: List[String]
    var abs_muted_ids: List[String]
    var prev_any_peak: Bool

    def __init__(out self, var bridge: AudioBridge, cfg_path: String) raises:
        self.bridge = bridge^
        self.cfg_path = cfg_path
        self.cfg = load_config(cfg_path)
        self.model = AudioStateModel()
        self.dl = DrawList()
        self.ui = FlyoutUIState()
        self.sys_light = self.bridge.is_system_light_theme()
        self.sys_ru = self.bridge.is_windows_ru()
        self.accent = self.bridge.get_accent_argb()
        self.last_tick_ms = self.bridge.get_tick_ms()
        self.last_wheel_ms = 0
        self.applied_rule_keys = List[String]()
        self.abs_muted_ids = List[String]()
        self.prev_any_peak = False

    def is_dark(self) -> Bool:
        if self.cfg.theme_mode == THEME_DARK:
            return True
        if self.cfg.theme_mode == THEME_LIGHT:
            return False
        return not self.sys_light

    def is_ru(self) -> Bool:
        if self.cfg.lang_mode == LANG_RU:
            return True
        if self.cfg.lang_mode == LANG_EN:
            return False
        return self.sys_ru

    def save_cfg(self):
        save_config(self.cfg_path, self.cfg)

    def register_all_hotkeys(self) raises:
        for i in range(9):
            self.bridge.register_hotkey(Int32(i + 1), self.cfg.hk_vk[i], self.cfg.hk_mods[i])
        self.bridge.set_global_wheel_hook(self.cfg.scroll_global)

    def refresh_audio(mut self, apply_rules: Bool = True) raises:
        _ = self.bridge.audio_refresh()
        var dev_count = self.bridge.get_device_count()
        var prev_peaks = self.model.peaks.copy()
        self.model = AudioStateModel()
        self.model.peaks = prev_peaks^

        var ru = self.is_ru()
        for i in range(dev_count):
            var di = EtmDeviceInfo()
            if self.bridge.get_device_info(i, di) != 0:
                continue
            var sc = self.bridge.get_session_count(i)
            var raw_sessions = List[EtmSessionInfo]()
            for j in range(sc):
                var si = EtmSessionInfo()
                if self.bridge.get_session_info(i, j, si) == 0:
                    raw_sessions.append(si^)
            var dm = self.model.build_device_from_info(i, di, raw_sessions, self.cfg, ru)
            self.model.devices.append(dm^)

        self.model.sort_devices()
        self.model.update_ballistics(0.033)

        if apply_rules:
            self.apply_saved_app_rules()

    def _rule_applied_contains(self, token: String) -> Bool:
        for i in range(len(self.applied_rule_keys)):
            if self.applied_rule_keys[i] == token:
                return True
        return False

    def apply_saved_app_rules(mut self) raises:
        """Auto-apply persisted per-app volume/mute/device rules once per new session."""
        for di in range(len(self.model.devices)):
            for si in range(len(self.model.devices[di].sessions)):
                var rk = self.model.devices[di].sessions[si].rule_key
                var r_idx = self.cfg.find_rule(rk)
                if r_idx < 0:
                    continue
                var token = self.model.devices[di].sessions[si].session_id
                if self._rule_applied_contains(token):
                    continue
                self.applied_rule_keys.append(token)
                var rule = self.cfg.rules[r_idx].copy()
                if rule.has_volume:
                    self.model.devices[di].sessions[si].volume_lin = rule.volume
                    self.model.devices[di].sessions[si].is_muted = rule.muted
                    for k in range(len(self.model.devices[di].sessions[si].all_session_ids)):
                        var sid = self.model.devices[di].sessions[si].all_session_ids[k]
                        _ = self.bridge.set_session_volume(self.model.devices[di].id, sid, rule.volume)
                        _ = self.bridge.set_session_mute(self.model.devices[di].id, sid, rule.muted)
                if rule.device_id.byte_length() > 0 and rule.device_id != self.model.devices[di].id:
                    var flow = self.model.devices[di].flow
                    for pk in range(len(self.model.devices[di].sessions[si].all_pids)):
                        _ = self.bridge.move_pid_to_device(
                            self.model.devices[di].sessions[si].all_pids[pk], flow, rule.device_id
                        )
        if len(self.applied_rule_keys) > 256:
            self.applied_rule_keys.clear()

    def build_diagnostics_text(self) raises -> String:
        var out = String("EarTrumpet Mojo Diagnostic Report\n")
        out += "Windows Build: " + String(self.bridge.get_win_build()) + "\n"
        out += "Working Set: " + String(self.bridge.get_working_set_kb()) + " KB\n"
        out += "Volume Curve: " + String(self.cfg.volume_curve) + "\n"
        out += "Devices: " + String(len(self.model.devices)) + "\n\n"

        for di in range(len(self.model.devices)):
            var d = self.model.devices[di].copy()
            var flow_s = String("CAPTURE") if d.flow == FLOW_CAPTURE else String("RENDER")
            var disp = linear_to_display(d.volume_lin, self.cfg.volume_curve)
            var pct = to_volume_pct(disp)
            out += "[" + flow_s + "] " + d.name
            if d.is_default_media:
                out += " *DEFAULT*"
            if d.is_default_comm:
                out += " *COMM*"
            out += " | " + String(pct) + "% (" + format_db(d.volume_lin, d.is_muted) + ")"
            if d.is_muted:
                out += " [MUTED]"
            out += " | ch=" + String(d.channel_count) + " | sessions=" + String(len(d.sessions)) + "\n"
            out += "  id=" + d.id + "\n"
            for si in range(len(d.sessions)):
                var s = d.sessions[si].copy()
                var sdisp = linear_to_display(s.volume_lin, self.cfg.volume_curve)
                var spct = to_volume_pct(sdisp)
                var act = String("ACTIVE") if s.is_active else String("idle")
                out += "    - " + s.display_name + " (pid=" + String(s.pid) + ", " + act + "): "
                out += String(spct) + "%"
                if s.is_muted:
                    out += " [MUTED]"
                if s.exe_name.byte_length() > 0:
                    out += " exe=" + s.exe_name
                if s.persisted_dev_id.byte_length() > 0:
                    out += " routed=yes"
                out += "\n"
        return out

    def update_tray(self) raises:
        var def_idx = self.model.default_device_index(FLOW_RENDER)
        var ru = self.is_ru()
        if def_idx < 0:
            self.bridge.tray_update(True, 0, False, False, self.cfg.tray_icon_style, self.is_dark(), s_no_devices(ru))
            return
        var d = self.model.devices[def_idx].copy()
        var disp = linear_to_display(d.volume_lin, self.cfg.volume_curve)
        var pct = to_volume_pct(disp)
        var tip = d.name + " · " + String(pct) + "%"
        if d.is_muted:
            tip += " (" + s_muted(ru) + ")"
        # Windows NOTIFYICONDATAW tooltip limit is 128 chars
        self.bridge.tray_update(True, pct, d.is_muted, True, self.cfg.tray_icon_style, self.is_dark(), tip)

    def render_flyout(mut self) raises:
        build_flyout_scene(self.dl, self.model, self.cfg, self.ui, self.is_dark(), self.is_ru(), self.accent)
        self.bridge.flyout_present(
            self.dl.cmds, self.dl.pool, self.dl.width, self.dl.height, self.is_dark(), self.cfg.backdrop_mode
        )

    def push_mixer(self) raises:
        var rows = List[EtmMixerRow]()
        for di in range(len(self.model.devices)):
            var d = self.model.devices[di].copy()
            var dr = EtmMixerRow()
            dr.is_device = 1
            dr.dev_idx = Int32(di)
            dr.sess_idx = -1
            dr.is_muted = Int32(1) if d.is_muted else Int32(0)
            dr.is_default = Int32(1) if d.is_default_media else Int32(0)
            dr.is_active = 1
            dr.flow = d.flow
            dr.display_vol = linear_to_display(d.volume_lin, self.cfg.volume_curve)
            dr.peak_l = d.peak_l
            dr.peak_r = d.peak_r
            dr.hold_l = d.hold_l
            dr.hold_r = d.hold_r
            string_to_c_array(dr.title, d.name)
            rows.append(dr^)

            for si in range(len(d.sessions)):
                var s = d.sessions[si].copy()
                if s.is_hidden and not self.cfg.show_hidden:
                    continue
                var ar = EtmMixerRow()
                ar.is_device = 0
                ar.dev_idx = Int32(di)
                ar.sess_idx = Int32(si)
                ar.is_muted = Int32(1) if s.is_muted else Int32(0)
                ar.is_active = Int32(1) if s.is_active else Int32(0)
                ar.is_pinned = Int32(1) if s.is_pinned else Int32(0)
                ar.is_system_sounds = Int32(1) if s.is_system_sounds else Int32(0)
                ar.flow = d.flow
                ar.pid = s.pid
                ar.display_vol = linear_to_display(s.volume_lin, self.cfg.volume_curve)
                ar.peak_l = s.peak_l
                ar.peak_r = s.peak_r
                ar.hold_l = s.hold_l
                ar.hold_r = s.hold_r
                string_to_c_array(ar.title, s.display_name)
                string_to_c_array(ar.icon_key, s.app_id if s.app_id.byte_length() > 0 else s.exe_name)
                rows.append(ar^)

        self.bridge.mixer_update(rows, self.is_dark(), self.is_ru(), self.cfg.show_peak_meters, self.accent)

    def push_settings(self, show: Bool = False) raises:
        var snap = self.cfg.to_snapshot(self.bridge.get_autostart())
        var rules = List[EtmRuleDisplay]()
        for i in range(len(self.cfg.rules)):
            rules.append(self.cfg.rules[i].to_display())
        if show:
            self.bridge.settings_show_or_focus(snap, rules, self.is_dark(), self.accent)
        else:
            self.bridge.settings_update(snap, rules, self.is_dark(), self.accent)

    def sync_tick_state(self) raises:
        var active = self.bridge.flyout_is_visible() or self.bridge.mixer_is_visible()
        self.bridge.set_tick_active(active)

    def set_device_vol_display(mut self, di: Int, disp_vol: Float32) raises:
        if di < 0 or di >= len(self.model.devices):
            return
        var clamped = clamp01(disp_vol)
        var lin = display_to_linear(clamped, self.cfg.volume_curve)
        self.model.devices[di].volume_lin = lin
        _ = self.bridge.set_device_volume(self.model.devices[di].id, lin)
        var auto_m = should_auto_mute(lin, self.cfg.volume_curve)
        if auto_m != self.model.devices[di].is_muted and (auto_m or self.model.devices[di].is_muted):
            if auto_m or lin > 0.0:
                self.model.devices[di].is_muted = auto_m
                _ = self.bridge.set_device_mute(self.model.devices[di].id, auto_m)
        self.update_tray()

    def set_session_vol_display(mut self, di: Int, si: Int, disp_vol: Float32) raises:
        if di < 0 or di >= len(self.model.devices):
            return
        if si < 0 or si >= len(self.model.devices[di].sessions):
            return
        var clamped = clamp01(disp_vol)
        var lin = display_to_linear(clamped, self.cfg.volume_curve)
        self.model.devices[di].sessions[si].volume_lin = lin
        var auto_m = should_auto_mute(lin, self.cfg.volume_curve)
        for k in range(len(self.model.devices[di].sessions[si].all_session_ids)):
            var sid = self.model.devices[di].sessions[si].all_session_ids[k]
            _ = self.bridge.set_session_volume(self.model.devices[di].id, sid, lin)
            if auto_m:
                _ = self.bridge.set_session_mute(self.model.devices[di].id, sid, True)
            elif self.model.devices[di].sessions[si].is_muted and lin > 0.0:
                _ = self.bridge.set_session_mute(self.model.devices[di].id, sid, False)
        if auto_m:
            self.model.devices[di].sessions[si].is_muted = True
        elif self.model.devices[di].sessions[si].is_muted and lin > 0.0:
            self.model.devices[di].sessions[si].is_muted = False

    def toggle_device_mute(mut self, di: Int) raises:
        if di < 0 or di >= len(self.model.devices):
            return
        var next_m = not self.model.devices[di].is_muted
        self.model.devices[di].is_muted = next_m
        _ = self.bridge.set_device_mute(self.model.devices[di].id, next_m)
        self.update_tray()

    def toggle_session_mute(mut self, di: Int, si: Int) raises:
        if di < 0 or di >= len(self.model.devices):
            return
        if si < 0 or si >= len(self.model.devices[di].sessions):
            return
        var next_m = not self.model.devices[di].sessions[si].is_muted
        self.model.devices[di].sessions[si].is_muted = next_m
        for k in range(len(self.model.devices[di].sessions[si].all_session_ids)):
            _ = self.bridge.set_session_mute(
                self.model.devices[di].id, self.model.devices[di].sessions[si].all_session_ids[k], next_m
            )

    def adjust_default_volume(mut self, flow: Int32, delta_wheel: Int32, shift_held: Bool) raises:
        var def_idx = self.model.default_device_index(flow)
        if def_idx < 0:
            return
        var now_ms = self.bridge.get_tick_ms()
        var step = adaptive_wheel_step(delta_wheel, shift_held, now_ms - self.last_wheel_ms)
        self.last_wheel_ms = now_ms
        var cur = linear_to_display(self.model.devices[def_idx].volume_lin, self.cfg.volume_curve)
        self.set_device_vol_display(def_idx, cur + step)
        if self.bridge.flyout_is_visible():
            self.render_flyout()

    def abs_volume_delta(mut self, delta_pct: Float32) raises:
        for di in range(len(self.model.devices)):
            if self.model.devices[di].flow != FLOW_RENDER:
                continue
            var id = self.model.devices[di].id
            var was_abs = False
            var abs_pos = -1
            for ai in range(len(self.abs_muted_ids)):
                if self.abs_muted_ids[ai] == id:
                    was_abs = True
                    abs_pos = ai
                    break
            if delta_pct > 0 and (not self.model.devices[di].is_muted or was_abs):
                if abs_pos >= 0:
                    _ = self.abs_muted_ids.pop(abs_pos)
                var cur = linear_to_display(self.model.devices[di].volume_lin, self.cfg.volume_curve)
                self.set_device_vol_display(di, cur + delta_pct)
            elif delta_pct < 0 and not self.model.devices[di].is_muted:
                var cur = linear_to_display(self.model.devices[di].volume_lin, self.cfg.volume_curve)
                var next_v = clamp01(cur + delta_pct)
                self.set_device_vol_display(di, next_v)
                if next_v <= 0.001:
                    self.abs_muted_ids.append(id)

    def toggle_flyout(mut self, open_mixer: Bool = False) raises:
        if self.bridge.flyout_is_visible():
            if open_mixer and (not self.ui.mixer_mode):
                self.ui.mixer_mode = True
                self.ui.mixer_scroll_x = 0.0
                self.ui.scroll_y = 0.0
                self.render_flyout()
                return
            self.ui.mixer_mode = False
            self.ui.mixer_scroll_x = 0.0
            self.bridge.flyout_hide()
            self.sync_tick_state()
            return
        self.refresh_audio(False)
        self.ui.drag_kind = 0
        self.ui.scroll_y = 0.0
        self.ui.mixer_scroll_x = 0.0
        self.ui.mixer_mode = open_mixer
        build_flyout_scene(self.dl, self.model, self.cfg, self.ui, self.is_dark(), self.is_ru(), self.accent)
        self.bridge.flyout_show(self.dl.width, self.dl.height, self.is_dark(), self.cfg.backdrop_mode)
        self.bridge.flyout_present(
            self.dl.cmds, self.dl.pool, self.dl.width, self.dl.height, self.is_dark(), self.cfg.backdrop_mode
        )
        self.sync_tick_state()

    def handle_common_menu_cmd(mut self, cmd: Int32) raises:
        if cmd == ETM_MCMD_OPEN_MIXER:
            if not self.bridge.flyout_is_visible():
                self.toggle_flyout(True)
            else:
                self.ui.mixer_mode = True
                self.ui.mixer_scroll_x = 0.0
                self.ui.scroll_y = 0.0
                self.render_flyout()
            self.sync_tick_state()
        elif cmd == ETM_MCMD_OPEN_SETTINGS:
            self.ui.mixer_mode = False
            self.ui.mixer_scroll_x = 0.0
            self.bridge.flyout_hide()
            self.push_settings(True)
            self.sync_tick_state()
        elif cmd == ETM_MCMD_EXIT:
            self.bridge.request_quit()
        elif cmd == ETM_MCMD_LEGACY_MIXER:
            self.bridge.open_legacy_mixer()
        elif cmd == ETM_MCMD_CPL_PLAYBACK:
            self.bridge.open_control_panel("playback")
        elif cmd == ETM_MCMD_CPL_RECORDING:
            self.bridge.open_control_panel("recording")
        elif cmd == ETM_MCMD_CPL_SOUNDS:
            self.bridge.open_control_panel("sounds")
        elif cmd == ETM_MCMD_URI_SOUND:
            self.bridge.open_sound_settings("sound")
        elif cmd == ETM_MCMD_URI_APPS_VOL:
            self.bridge.open_sound_settings("apps-volume")
        elif cmd == ETM_MCMD_RESET_ENDPOINTS:
            _ = self.bridge.reset_all_persisted_endpoints()
            self.refresh_audio(False)
        elif cmd == ETM_MCMD_SHOW_HIDDEN:
            self.cfg.show_hidden = not self.cfg.show_hidden
            self.save_cfg()
        elif cmd == ETM_MCMD_CURVE_LINEAR:
            self.cfg.volume_curve = 0
            self.save_cfg()
        elif cmd == ETM_MCMD_CURVE_LOG:
            self.cfg.volume_curve = 1
            self.save_cfg()
        elif cmd == ETM_MCMD_CURVE_CUBE:
            self.cfg.volume_curve = 2
            self.save_cfg()

    def show_tray_context_menu(mut self, sx: Int32, sy: Int32) raises:
        var ru = self.is_ru()
        var items = List[EtmMenuItem]()
        var play_count = 0
        for di in range(len(self.model.devices)):
            if self.model.devices[di].flow != FLOW_RENDER:
                continue
            play_count += 1
            var fl: Int32 = MENU_CHECKED if self.model.devices[di].is_default_media else Int32(0)
            items.append(make_menu_item(ETM_MCMD_SET_DEFAULT_DEV + Int32(di) * 2, fl, self.model.devices[di].name))
        if play_count == 0:
            items.append(make_menu_item(0, MENU_DISABLED, s_no_devices(ru)))

        items.append(make_menu_sep())
        items.append(make_menu_item(0, MENU_SUBMENU_START, s_legacy_menu(ru)))
        items.append(make_menu_item(ETM_MCMD_LEGACY_MIXER, 0, s_legacy_mixer(ru)))
        items.append(make_menu_item(ETM_MCMD_CPL_PLAYBACK, 0, s_cpl_playback(ru)))
        items.append(make_menu_item(ETM_MCMD_CPL_RECORDING, 0, s_cpl_recording(ru)))
        items.append(make_menu_item(ETM_MCMD_CPL_SOUNDS, 0, s_cpl_sounds(ru)))
        items.append(make_menu_item(ETM_MCMD_URI_SOUND, 0, s_open_sound_settings(ru)))
        items.append(make_menu_item(ETM_MCMD_URI_APPS_VOL, 0, s_open_apps_vol(ru)))
        items.append(make_menu_item(0, MENU_SUBMENU_END, String("")))
        items.append(make_menu_sep())
        items.append(make_menu_item(ETM_MCMD_SHOW_HIDDEN, MENU_CHECKED if self.cfg.show_hidden else Int32(0), s_show_hidden(ru)))
        items.append(make_menu_item(ETM_MCMD_RESET_ENDPOINTS, 0, s_reset_routing(ru)))
        items.append(make_menu_sep())
        items.append(make_menu_item(ETM_MCMD_OPEN_MIXER, 0, s_mixer(ru)))
        items.append(make_menu_item(ETM_MCMD_OPEN_SETTINGS, 0, s_settings(ru)))
        items.append(make_menu_item(ETM_MCMD_EXIT, 0, s_exit(ru)))

        var cmd = self.bridge.tray_show_menu(items, sx, sy, self.is_dark())
        if cmd >= ETM_MCMD_SET_DEFAULT_DEV and cmd < ETM_MCMD_OPEN_MIXER:
            var idx = Int((cmd - ETM_MCMD_SET_DEFAULT_DEV) // 2)
            if idx >= 0 and idx < len(self.model.devices):
                _ = self.bridge.set_default_device(self.model.devices[idx].id, 3)
                self.refresh_audio(False)
                self.update_tray()
        elif cmd > 0:
            self.handle_common_menu_cmd(cmd)

    def show_sound_quick_menu(mut self, dip_x: Int, dip_y: Int) raises:
        var sx, sy = self.bridge.flyout_get_popup_anchor(dip_x, dip_y)
        var ru = self.is_ru()
        var items = List[EtmMenuItem]()
        items.append(make_menu_item(ETM_MCMD_URI_SOUND, 0, s_open_sound_settings(ru)))
        items.append(make_menu_item(ETM_MCMD_URI_APPS_VOL, 0, s_open_apps_vol(ru)))
        items.append(make_menu_sep())
        items.append(make_menu_item(ETM_MCMD_CPL_PLAYBACK, 0, s_cpl_playback(ru)))
        items.append(make_menu_item(ETM_MCMD_CPL_RECORDING, 0, s_cpl_recording(ru)))
        items.append(make_menu_item(ETM_MCMD_CPL_SOUNDS, 0, s_cpl_sounds(ru)))
        items.append(make_menu_item(ETM_MCMD_LEGACY_MIXER, 0, s_legacy_mixer(ru)))
        items.append(make_menu_sep())
        items.append(make_menu_item(ETM_MCMD_MUTE_ALL, 0, s_mute_all(ru)))
        items.append(make_menu_item(ETM_MCMD_UNMUTE_ALL, 0, s_unmute_all(ru)))
        var cmd = self.bridge.tray_show_menu(items, sx, sy, self.is_dark())
        if cmd == ETM_MCMD_MUTE_ALL or cmd == ETM_MCMD_UNMUTE_ALL:
            var mute_v = cmd == ETM_MCMD_MUTE_ALL
            for di in range(len(self.model.devices)):
                if self.model.devices[di].flow == FLOW_RENDER:
                    for si in range(len(self.model.devices[di].sessions)):
                        for k in range(len(self.model.devices[di].sessions[si].all_session_ids)):
                            _ = self.bridge.set_session_mute(
                                self.model.devices[di].id, self.model.devices[di].sessions[si].all_session_ids[k], mute_v
                            )
                        self.model.devices[di].sessions[si].is_muted = mute_v
            self.render_flyout()
        elif cmd > 0:
            self.handle_common_menu_cmd(cmd)

    def show_device_context_menu(mut self, di: Int, dip_x: Int, dip_y: Int) raises:
        if di < 0 or di >= len(self.model.devices):
            return
        var sx, sy = self.bridge.flyout_get_popup_anchor(dip_x, dip_y)
        var ru = self.is_ru()
        var d = self.model.devices[di].copy()
        var dkey = String("dev:") + d.id
        var items = List[EtmMenuItem]()
        items.append(make_menu_item(ETM_MCMD_SET_DEFAULT_DEV, MENU_CHECKED if d.is_default_media else Int32(0), s_set_default_media(ru)))
        items.append(make_menu_item(ETM_MCMD_SET_COMM_DEV, MENU_CHECKED if d.is_default_comm else Int32(0), s_set_default_comm(ru)))
        if d.channel_count >= 2:
            items.append(make_menu_item(ETM_MCMD_TOGGLE_CHANNELS, MENU_CHECKED if self.ui.expanded_ch_key == dkey else Int32(0), s_toggle_channels(ru, self.ui.expanded_ch_key == dkey)))
        items.append(make_menu_sep())
        items.append(make_menu_item(ETM_MCMD_TOGGLE_MUTE_APP, MENU_CHECKED if d.is_muted else Int32(0), s_toggle_mute(ru, d.is_muted)))
        var cmd = self.bridge.tray_show_menu(items, sx, sy, self.is_dark())
        if cmd == ETM_MCMD_SET_DEFAULT_DEV:
            _ = self.bridge.set_default_device(d.id, 1)
            self.refresh_audio(False)
            self.update_tray()
            self.render_flyout()
        elif cmd == ETM_MCMD_SET_COMM_DEV:
            _ = self.bridge.set_default_device(d.id, 2)
            self.refresh_audio(False)
            self.render_flyout()
        elif cmd == ETM_MCMD_TOGGLE_CHANNELS:
            self.ui.expanded_ch_key = String("") if self.ui.expanded_ch_key == dkey else dkey
            self.render_flyout()
        elif cmd == ETM_MCMD_TOGGLE_MUTE_APP:
            self.toggle_device_mute(di)
            self.render_flyout()

    def show_app_menu(mut self, di: Int, si: Int, dip_x: Int, dip_y: Int, route_only: Bool) raises:
        if di < 0 or di >= len(self.model.devices):
            return
        if si < 0 or si >= len(self.model.devices[di].sessions):
            return
        var sx, sy = self.bridge.flyout_get_popup_anchor(dip_x, dip_y)
        var ru = self.is_ru()
        var dev = self.model.devices[di].copy()
        var s = dev.sessions[si].copy()
        var skey = dev.id + "|" + s.group_key
        var items = List[EtmMenuItem]()

        if route_only:
            items.append(make_menu_item(ETM_MCMD_MOVE_APP_DEFAULT, MENU_CHECKED if s.persisted_dev_id.byte_length() == 0 else Int32(0), s_route_default(ru)))
            for tdi in range(len(self.model.devices)):
                if self.model.devices[tdi].flow == dev.flow:
                    var is_cur = self.model.devices[tdi].id == dev.id or self.model.devices[tdi].id == s.persisted_dev_id
                    items.append(make_menu_item(ETM_MCMD_MOVE_APP_DEV + Int32(tdi), MENU_CHECKED if is_cur else Int32(0), self.model.devices[tdi].name))
        else:
            items.append(make_menu_item(ETM_MCMD_TOGGLE_MUTE_APP, MENU_CHECKED if s.is_muted else Int32(0), s_toggle_mute(ru, s.is_muted)))
            if s.channel_count >= 2:
                items.append(make_menu_item(ETM_MCMD_TOGGLE_CHANNELS, MENU_CHECKED if self.ui.expanded_ch_key == skey else Int32(0), s_toggle_channels(ru, self.ui.expanded_ch_key == skey)))
            items.append(make_menu_sep())
            if not s.is_system_sounds and s.pid != 0:
                items.append(make_menu_item(0, MENU_SUBMENU_START, s_route_to(ru)))
                items.append(make_menu_item(ETM_MCMD_MOVE_APP_DEFAULT, MENU_CHECKED if s.persisted_dev_id.byte_length() == 0 else Int32(0), s_route_default(ru)))
                for tdi in range(len(self.model.devices)):
                    if self.model.devices[tdi].flow == dev.flow:
                        var is_cur = self.model.devices[tdi].id == dev.id
                        items.append(make_menu_item(ETM_MCMD_MOVE_APP_DEV + Int32(tdi), MENU_CHECKED if is_cur else Int32(0), self.model.devices[tdi].name))
                items.append(make_menu_item(0, MENU_SUBMENU_END, String("")))
                items.append(make_menu_sep())
            items.append(make_menu_item(ETM_MCMD_PIN_APP, MENU_CHECKED if s.is_pinned else Int32(0), s_pin_app(ru, s.is_pinned)))
            items.append(make_menu_item(ETM_MCMD_HIDE_APP, MENU_CHECKED if s.is_hidden else Int32(0), s_hide_app(ru, s.is_hidden)))
            items.append(make_menu_item(ETM_MCMD_SAVE_RULE, 0, s_save_rule(ru)))
            if s.has_rule:
                items.append(make_menu_item(ETM_MCMD_REMOVE_RULE, 0, s_remove_rule(ru)))
            if s.is_desktop_app and s.pid != 0 and not s.is_system_sounds:
                items.append(make_menu_sep())
                items.append(make_menu_item(ETM_MCMD_OPEN_LOCATION, 0, s_open_location(ru)))

        var cmd = self.bridge.tray_show_menu(items, sx, sy, self.is_dark())
        if cmd == ETM_MCMD_TOGGLE_MUTE_APP:
            self.toggle_session_mute(di, si)
            self.render_flyout()
        elif cmd == ETM_MCMD_TOGGLE_CHANNELS:
            self.ui.expanded_ch_key = String("") if self.ui.expanded_ch_key == skey else skey
            self.render_flyout()
        elif cmd == ETM_MCMD_PIN_APP:
            var ri = self.cfg.ensure_rule(s.rule_key, s.display_name)
            self.cfg.rules[ri].pinned = not self.cfg.rules[ri].pinned
            self.cfg.prune_rule(ri)
            self.save_cfg()
            self.refresh_audio(False)
            self.render_flyout()
        elif cmd == ETM_MCMD_HIDE_APP:
            var ri = self.cfg.ensure_rule(s.rule_key, s.display_name)
            self.cfg.rules[ri].hidden = not self.cfg.rules[ri].hidden
            self.cfg.prune_rule(ri)
            self.save_cfg()
            self.refresh_audio(False)
            self.render_flyout()
        elif cmd == ETM_MCMD_SAVE_RULE:
            var ri = self.cfg.ensure_rule(s.rule_key, s.display_name)
            self.cfg.rules[ri].has_volume = True
            self.cfg.rules[ri].volume = s.volume_lin
            self.cfg.rules[ri].muted = s.is_muted
            if not s.is_system_sounds:
                self.cfg.rules[ri].device_id = dev.id
            self.save_cfg()
            self.refresh_audio(False)
            self.render_flyout()
            if self.bridge.settings_is_visible():
                self.push_settings(False)
        elif cmd == ETM_MCMD_REMOVE_RULE:
            var ri = self.cfg.find_rule(s.rule_key)
            if ri >= 0:
                _ = self.cfg.rules.pop(ri)
                self.save_cfg()
                self.refresh_audio(False)
                self.render_flyout()
                if self.bridge.settings_is_visible():
                    self.push_settings(False)
        elif cmd == ETM_MCMD_OPEN_LOCATION:
            self.bridge.open_app_location(s.pid)
        elif cmd == ETM_MCMD_MOVE_APP_DEFAULT:
            for pk in range(len(s.all_pids)):
                _ = self.bridge.move_pid_to_device(s.all_pids[pk], dev.flow, String(""))
            self.refresh_audio(False)
            self.render_flyout()
        elif cmd >= ETM_MCMD_MOVE_APP_DEV and cmd < ETM_MCMD_MOVE_APP_DEV + 64:
            var tdi = Int(cmd - ETM_MCMD_MOVE_APP_DEV)
            if tdi >= 0 and tdi < len(self.model.devices):
                for pk in range(len(s.all_pids)):
                    _ = self.bridge.move_pid_to_device(s.all_pids[pk], dev.flow, self.model.devices[tdi].id)
                self.refresh_audio(False)
                self.render_flyout()

    def handle_flyout_pointer(mut self, ev: EtmEvent) raises:
        var sub = ev.arg0
        var px = ev.x
        var py = ev.y
        if sub == ETM_PTR_LEAVE:
            self.ui.hover_x = -1.0
            self.ui.hover_y = -1.0
            self.render_flyout()
            return
        self.ui.hover_x = px
        self.ui.hover_y = py

        if sub == ETM_PTR_WHEEL:
            var hi = hit_test(self.dl, px, py)
            var now_ms = self.bridge.get_tick_ms()
            var step = adaptive_wheel_step(ev.arg1, ev.arg2 != 0, now_ms - self.last_wheel_ms)
            self.last_wheel_ms = now_ms
            if hi >= 0:
                var hb = self.dl.hits[hi].copy()
                if hb.kind == HIT_DEV_SLIDER or hb.kind == HIT_DEV_HEADER or hb.kind == HIT_DEV_MUTE:
                    var cur = linear_to_display(self.model.devices[hb.dev_idx].volume_lin, self.cfg.volume_curve)
                    self.set_device_vol_display(hb.dev_idx, cur + step)
                    self.render_flyout()
                    return
                if hb.kind == HIT_APP_SLIDER or hb.kind == HIT_APP_MUTE or hb.kind == HIT_APP_ROW:
                    var cur = linear_to_display(
                        self.model.devices[hb.dev_idx].sessions[hb.sess_idx].volume_lin, self.cfg.volume_curve
                    )
                    self.set_session_vol_display(hb.dev_idx, hb.sess_idx, cur + step)
                    self.render_flyout()
                    return
            # Scroll horizontally in mixer mode, vertically otherwise
            if self.ui.mixer_mode and self.dl.max_scroll_x > 0.5:
                self.ui.mixer_scroll_x -= Float32(ev.arg1) * 0.45
                if self.ui.mixer_scroll_x < 0.0:
                    self.ui.mixer_scroll_x = 0.0
                if self.ui.mixer_scroll_x > self.dl.max_scroll_x:
                    self.ui.mixer_scroll_x = self.dl.max_scroll_x
                self.render_flyout()
                return
            if self.dl.max_scroll > 0.0:
                self.ui.scroll_y -= Float32(ev.arg1) * 0.35
                if self.ui.scroll_y < 0.0:
                    self.ui.scroll_y = 0.0
                if self.ui.scroll_y > self.dl.max_scroll:
                    self.ui.scroll_y = self.dl.max_scroll
                self.render_flyout()
            return

        if sub == ETM_PTR_MOVE:
            if self.ui.drag_kind != 0:
                var nv = clamp01((px - self.ui.drag_slider_x) / self.ui.drag_slider_w)
                var lin = display_to_linear(nv, self.cfg.volume_curve)
                if self.ui.drag_kind == HIT_DEV_SLIDER:
                    self.set_device_vol_display(self.ui.drag_dev_idx, nv)
                elif self.ui.drag_kind == HIT_APP_SLIDER:
                    self.set_session_vol_display(self.ui.drag_dev_idx, self.ui.drag_sess_idx, nv)
                elif self.ui.drag_kind == HIT_DEV_CH_L or self.ui.drag_kind == HIT_DEV_CH_R:
                    var ch = 0 if self.ui.drag_kind == HIT_DEV_CH_L else 1
                    self.model.devices[self.ui.drag_dev_idx].ch_vol[ch] = lin
                    _ = self.bridge.set_device_channel_volume(self.model.devices[self.ui.drag_dev_idx].id, ch, lin)
                elif self.ui.drag_kind == HIT_APP_CH_L or self.ui.drag_kind == HIT_APP_CH_R:
                    var ch = 0 if self.ui.drag_kind == HIT_APP_CH_L else 1
                    self.model.devices[self.ui.drag_dev_idx].sessions[self.ui.drag_sess_idx].ch_vol[ch] = lin
                    _ = self.bridge.set_session_channel_volume(
                        self.model.devices[self.ui.drag_dev_idx].id,
                        self.model.devices[self.ui.drag_dev_idx].sessions[self.ui.drag_sess_idx].session_id,
                        ch,
                        lin,
                    )
            self.render_flyout()
            return

        if sub == ETM_PTR_UP:
            self.ui.drag_kind = 0
            self.render_flyout()
            return

        if sub == ETM_PTR_MIDDLE_UP:
            var hi = hit_test(self.dl, px, py)
            if hi >= 0:
                var hb = self.dl.hits[hi].copy()
                if hb.kind == HIT_DEV_SLIDER or hb.kind == HIT_DEV_HEADER or hb.kind == HIT_DEV_MUTE:
                    self.toggle_device_mute(hb.dev_idx)
                    self.render_flyout()
                elif hb.kind == HIT_APP_SLIDER or hb.kind == HIT_APP_MUTE or hb.kind == HIT_APP_ROW:
                    self.toggle_session_mute(hb.dev_idx, hb.sess_idx)
                    self.render_flyout()
            return

        if sub == ETM_PTR_RIGHT_UP:
            var hi = hit_test(self.dl, px, py)
            if hi >= 0:
                var hb = self.dl.hits[hi].copy()
                if hb.kind == HIT_APP_ROW or hb.kind == HIT_APP_SLIDER or hb.kind == HIT_APP_MUTE or hb.kind == HIT_APP_ROUTE:
                    self.show_app_menu(hb.dev_idx, hb.sess_idx, Int(px), Int(py), False)
                elif hb.kind == HIT_DEV_HEADER or hb.kind == HIT_DEV_SLIDER or hb.kind == HIT_DEV_MUTE:
                    self.show_device_context_menu(hb.dev_idx, Int(px), Int(py))
            return

        if sub == ETM_PTR_DOWN:
            self.ui.search_focused = False
            var hi = hit_test(self.dl, px, py)
            if hi < 0:
                self.render_flyout()
                return
            var hb = self.dl.hits[hi].copy()
            if hb.kind == HIT_TAB_PLAYBACK:
                self.cfg.active_tab = 0
                self.ui.scroll_y = 0.0
                self.ui.mixer_scroll_x = 0.0
                self.save_cfg()
            elif hb.kind == HIT_TAB_RECORDING:
                self.cfg.active_tab = 1
                self.ui.scroll_y = 0.0
                self.ui.mixer_scroll_x = 0.0
                self.save_cfg()
            elif hb.kind == HIT_CURVE_CHIP:
                self.cfg.volume_curve = (self.cfg.volume_curve + 1) % 3
                self.save_cfg()
                self.update_tray()
            elif hb.kind == HIT_EXPAND_BTN:
                self.cfg.is_expanded = not self.cfg.is_expanded
                self.ui.scroll_y = 0.0
                self.save_cfg()
            elif hb.kind == HIT_SEARCH_BOX:
                self.ui.search_focused = True
            elif hb.kind == HIT_SEARCH_CLEAR:
                self.ui.search_text = String("")
                self.ui.scroll_y = 0.0
            elif hb.kind == HIT_DEV_MUTE:
                self.toggle_device_mute(hb.dev_idx)
            elif hb.kind == HIT_DEV_STAR:
                if hb.dev_idx >= 0 and hb.dev_idx < len(self.model.devices):
                    _ = self.bridge.set_default_device(self.model.devices[hb.dev_idx].id, 3)
                    self.refresh_audio(False)
                    self.update_tray()
            elif hb.kind == HIT_DEV_SLIDER:
                var nv = clamp01((px - hb.slider_x) / hb.slider_w)
                self.ui.drag_kind = HIT_DEV_SLIDER
                self.ui.drag_dev_idx = hb.dev_idx
                self.ui.drag_sess_idx = -1
                self.ui.drag_slider_x = hb.slider_x
                self.ui.drag_slider_w = hb.slider_w
                self.set_device_vol_display(hb.dev_idx, nv)
            elif hb.kind == HIT_DEV_CH_L or hb.kind == HIT_DEV_CH_R:
                var nv = clamp01((px - hb.slider_x) / hb.slider_w)
                var lin = display_to_linear(nv, self.cfg.volume_curve)
                var ch = 0 if hb.kind == HIT_DEV_CH_L else 1
                self.ui.drag_kind = hb.kind
                self.ui.drag_dev_idx = hb.dev_idx
                self.ui.drag_slider_x = hb.slider_x
                self.ui.drag_slider_w = hb.slider_w
                self.model.devices[hb.dev_idx].ch_vol[ch] = lin
                _ = self.bridge.set_device_channel_volume(self.model.devices[hb.dev_idx].id, ch, lin)
            elif hb.kind == HIT_APP_MUTE:
                self.toggle_session_mute(hb.dev_idx, hb.sess_idx)
            elif hb.kind == HIT_APP_ROUTE:
                self.show_app_menu(hb.dev_idx, hb.sess_idx, Int(px), Int(py), True)
                return
            elif hb.kind == HIT_APP_SLIDER:
                var nv = clamp01((px - hb.slider_x) / hb.slider_w)
                self.ui.drag_kind = HIT_APP_SLIDER
                self.ui.drag_dev_idx = hb.dev_idx
                self.ui.drag_sess_idx = hb.sess_idx
                self.ui.drag_slider_x = hb.slider_x
                self.ui.drag_slider_w = hb.slider_w
                self.set_session_vol_display(hb.dev_idx, hb.sess_idx, nv)
            elif hb.kind == HIT_APP_CH_L or hb.kind == HIT_APP_CH_R:
                var nv = clamp01((px - hb.slider_x) / hb.slider_w)
                var lin = display_to_linear(nv, self.cfg.volume_curve)
                var ch = 0 if hb.kind == HIT_APP_CH_L else 1
                self.ui.drag_kind = hb.kind
                self.ui.drag_dev_idx = hb.dev_idx
                self.ui.drag_sess_idx = hb.sess_idx
                self.ui.drag_slider_x = hb.slider_x
                self.ui.drag_slider_w = hb.slider_w
                self.model.devices[hb.dev_idx].sessions[hb.sess_idx].ch_vol[ch] = lin
                _ = self.bridge.set_session_channel_volume(
                    self.model.devices[hb.dev_idx].id,
                    self.model.devices[hb.dev_idx].sessions[hb.sess_idx].session_id,
                    ch,
                    lin,
                )
            elif hb.kind == HIT_BTN_MIXER:
                self.ui.mixer_mode = True
                self.ui.mixer_scroll_x = 0.0
                self.ui.scroll_y = 0.0
                self.render_flyout()
                return
            elif hb.kind == HIT_MIXER_BACK:
                self.ui.mixer_mode = False
                self.ui.mixer_scroll_x = 0.0
                self.ui.scroll_y = 0.0
                self.render_flyout()
                return
            elif hb.kind == HIT_BTN_SETTINGS:
                self.handle_common_menu_cmd(ETM_MCMD_OPEN_SETTINGS)
                return
            elif hb.kind == HIT_BTN_SOUND_CPL:
                self.show_sound_quick_menu(Int(px), Int(py))
                return
            elif hb.kind == HIT_BTN_EXIT:
                self.bridge.request_quit()
                return
            self.render_flyout()

    def handle_event(mut self, ev: EtmEvent) raises:
        if ev.kind == ETM_EV_TRAY_LEFT:
            self.toggle_flyout()
        elif ev.kind == ETM_EV_TRAY_RIGHT:
            self.show_tray_context_menu(ev.arg0, ev.arg1)
        elif ev.kind == ETM_EV_TRAY_MIDDLE:
            var def_idx = self.model.default_device_index(FLOW_RENDER)
            if def_idx >= 0:
                self.toggle_device_mute(def_idx)
                if self.bridge.flyout_is_visible():
                    self.render_flyout()
        elif ev.kind == ETM_EV_TRAY_WHEEL:
            if self.cfg.scroll_tray and (not self.cfg.scroll_global or not self.bridge.flyout_is_visible()):
                self.adjust_default_volume(FLOW_RENDER, ev.arg0, ev.arg1 != 0)
        elif ev.kind == ETM_EV_GLOBAL_WHEEL:
            if self.cfg.scroll_global:
                self.adjust_default_volume(FLOW_RENDER, ev.arg0, ev.arg1 != 0)
        elif ev.kind == ETM_EV_AUDIO_DIRTY:
            self.refresh_audio(True)
            self.update_tray()
            if self.bridge.flyout_is_visible():
                self.render_flyout()
            if self.bridge.mixer_is_visible():
                self.push_mixer()
        elif ev.kind == ETM_EV_THEME_CHANGED:
            self.sys_light = ev.arg0 != 0
            self.accent = UInt32(ev.arg1)
            self.update_tray()
            if self.bridge.flyout_is_visible():
                self.render_flyout()
            if self.bridge.mixer_is_visible():
                self.push_mixer()
            if self.bridge.settings_is_visible():
                self.push_settings(False)
        elif ev.kind == ETM_EV_TASKBAR_CREATED:
            self.update_tray()
        elif ev.kind == ETM_EV_HOTKEY:
            var hk = ev.arg0
            if hk == ETM_HK_FLYOUT:
                self.toggle_flyout()
            elif hk == ETM_HK_MIXER:
                self.toggle_flyout(True)
            elif hk == ETM_HK_SETTINGS:
                self.push_settings(True)
            elif hk == ETM_HK_MASTER_MUTE:
                var di = self.model.default_device_index(FLOW_RENDER)
                if di >= 0:
                    self.toggle_device_mute(di)
            elif hk == ETM_HK_MIC_MUTE:
                var mi = self.model.default_device_index(FLOW_CAPTURE)
                if mi >= 0:
                    self.toggle_device_mute(mi)
            elif hk == ETM_HK_VOL_UP:
                self.adjust_default_volume(FLOW_RENDER, 120, False)
            elif hk == ETM_HK_VOL_DOWN:
                self.adjust_default_volume(FLOW_RENDER, -120, False)
            elif hk == ETM_HK_ABS_VOL_UP:
                self.abs_volume_delta(0.02)
            elif hk == ETM_HK_ABS_VOL_DOWN:
                self.abs_volume_delta(-0.02)
        elif ev.kind == ETM_EV_FLYOUT_POINTER:
            self.handle_flyout_pointer(ev)
        elif ev.kind == ETM_EV_FLYOUT_DEACTIVATE:
            self.ui.drag_kind = 0
            self.ui.mixer_mode = False
            self.ui.mixer_scroll_x = 0.0
            self.bridge.flyout_hide()
            self.sync_tick_state()
        elif ev.kind == ETM_EV_FLYOUT_KEY:
            var vk = ev.arg0
            var ctrl = (ev.arg1 & 2) != 0
            if vk == VK_ESCAPE:
                if self.ui.mixer_mode:
                    self.ui.mixer_mode = False
                    self.ui.mixer_scroll_x = 0.0
                    self.ui.scroll_y = 0.0
                    self.render_flyout()
                elif self.ui.search_text.byte_length() > 0:
                    self.ui.search_text = String("")
                    self.ui.search_focused = False
                    self.render_flyout()
                else:
                    self.bridge.flyout_hide()
                    self.sync_tick_state()
            elif ctrl and vk == VK_F:
                self.ui.search_focused = True
                self.render_flyout()
            elif ctrl and vk == VK_M:
                var di = self.model.default_device_index(FLOW_CAPTURE if self.cfg.active_tab == 1 else FLOW_RENDER)
                if di >= 0:
                    self.toggle_device_mute(di)
                    self.render_flyout()
        elif ev.kind == ETM_EV_FLYOUT_CHAR:
            var cp = ev.arg0
            if cp == VK_BACK:
                if self.ui.search_text.byte_length() > 0:
                    self.ui.search_text = _utf8_pop_last_char(self.ui.search_text)
                    self.ui.scroll_y = 0.0
                    self.render_flyout()
            elif cp >= 32:
                self.ui.search_focused = True
                self.ui.search_text += _codepoint_to_utf8(cp)
                self.ui.scroll_y = 0.0
                self.render_flyout()
        elif ev.kind == ETM_EV_TICK:
            var fly_vis = self.bridge.flyout_is_visible()
            var mix_vis = self.bridge.mixer_is_visible()
            if (not fly_vis) and (not mix_vis):
                self.sync_tick_state()
                return
            var now_ms = self.bridge.get_tick_ms()
            var dt = Float32(now_ms - self.last_tick_ms) / 1000.0
            self.last_tick_ms = now_ms
            if self.cfg.show_peak_meters:
                _ = self.bridge.audio_poll_peaks()
                var any_peak = False
                for di in range(len(self.model.devices)):
                    var info = EtmDeviceInfo()
                    if self.bridge.get_device_info(self.model.devices[di].raw_idx, info) == 0:
                        self.model.devices[di].raw_peak_l = info.peak_l
                        self.model.devices[di].raw_peak_r = info.peak_r
                        if info.peak_l > 0.002 or info.peak_r > 0.002:
                            any_peak = True
                        var sc = self.bridge.get_session_count(self.model.devices[di].raw_idx)
                        for si in range(len(self.model.devices[di].sessions)):
                            self.model.devices[di].sessions[si].raw_peak_l = 0.0
                            self.model.devices[di].sessions[si].raw_peak_r = 0.0
                        for sj in range(sc):
                            var sinfo = EtmSessionInfo()
                            if self.bridge.get_session_info(self.model.devices[di].raw_idx, sj, sinfo) == 0:
                                for si in range(len(self.model.devices[di].sessions)):
                                    if self.model.devices[di].sessions[si].pid == sinfo.pid and sinfo.pid != 0:
                                        if sinfo.peak_l > self.model.devices[di].sessions[si].raw_peak_l:
                                            self.model.devices[di].sessions[si].raw_peak_l = sinfo.peak_l
                                        if sinfo.peak_r > self.model.devices[di].sessions[si].raw_peak_r:
                                            self.model.devices[di].sessions[si].raw_peak_r = sinfo.peak_r
                                        if sinfo.peak_l > 0.002 or sinfo.peak_r > 0.002:
                                            any_peak = True
                self.model.update_ballistics(dt)
                for di in range(len(self.model.devices)):
                    if self.model.devices[di].peak_l > 0.002 or self.model.devices[di].hold_l > 0.005:
                        any_peak = True
                    if self.model.devices[di].peak_r > 0.002 or self.model.devices[di].hold_r > 0.005:
                        any_peak = True
                # Skip redrawing completely when audio is completely silent!
                if any_peak or self.prev_any_peak:
                    self.prev_any_peak = any_peak
                    if fly_vis:
                        self.render_flyout()
                    if mix_vis:
                        self.push_mixer()
        elif ev.kind == ETM_EV_MIXER_CLOSE:
            self.sync_tick_state()
        elif ev.kind == ETM_EV_MIXER_ACTION:
            var act = ev.arg0
            var di = Int(ev.arg1)
            var si = Int(ev.arg2)
            if act == 1:
                if si < 0:
                    self.set_device_vol_display(di, ev.f0)
                else:
                    self.set_session_vol_display(di, si, ev.f0)
            elif act == 2:
                if si < 0:
                    self.toggle_device_mute(di)
                else:
                    self.toggle_session_mute(di, si)
            elif act == 3 and di >= 0 and di < len(self.model.devices):
                _ = self.bridge.set_default_device(self.model.devices[di].id, 3)
                self.refresh_audio(False)
                self.update_tray()
            self.push_mixer()
        elif ev.kind == ETM_EV_SETTINGS_CHANGED:
            var sid = ev.arg0
            var val = ev.arg1
            if sid == 1:
                self.cfg.theme_mode = val
            elif sid == 2:
                self.cfg.backdrop_mode = val
            elif sid == 3:
                self.cfg.lang_mode = val
                self.refresh_audio(False)
            elif sid == 4:
                self.cfg.volume_curve = val
            elif sid == 5:
                self.cfg.tray_icon_style = val
            elif sid == 6:
                self.cfg.scroll_tray = val != 0
            elif sid == 7:
                self.cfg.scroll_global = val != 0
                self.bridge.set_global_wheel_hook(self.cfg.scroll_global)
            elif sid == 8:
                self.cfg.show_peak_meters = val != 0
            elif sid == 9:
                self.cfg.show_hidden = val != 0
            elif sid == 10:
                _ = self.bridge.set_autostart(val != 0)
            elif sid == 11:
                self.cfg.readout_mode = val
            self.save_cfg()
            self.update_tray()
            self.push_settings(False)
            if self.bridge.flyout_is_visible():
                self.render_flyout()
            if self.bridge.mixer_is_visible():
                self.push_mixer()
        elif ev.kind == ETM_EV_SETTINGS_HOTKEY:
            var idx = Int(ev.arg0) - 1
            if idx >= 0 and idx < 9:
                self.cfg.hk_vk[idx] = ev.arg1
                self.cfg.hk_mods[idx] = ev.arg2
                self.bridge.register_hotkey(ev.arg0, ev.arg1, ev.arg2)
                self.save_cfg()
                self.push_settings(False)
        elif ev.kind == ETM_EV_RULE_DELETE:
            var ridx = Int(ev.arg0)
            if ridx >= 0 and ridx < len(self.cfg.rules):
                _ = self.cfg.rules.pop(ridx)
                self.save_cfg()
                self.refresh_audio(False)
                self.push_settings(False)
        elif ev.kind == ETM_EV_SETTINGS_ACTION:
            if ev.arg0 == 1:
                var report = self.build_diagnostics_text()
                _ = self.bridge.save_text_dialog("EarTrumpetMojo-diag.txt", report)
            elif ev.arg0 == 2:
                self.bridge.shell_open(self.bridge.get_appdata_dir())
            elif ev.arg0 == 3:
                for i in range(len(self.cfg.rules)):
                    self.cfg.rules[i].hidden = False
                var i = len(self.cfg.rules) - 1
                while i >= 0:
                    self.cfg.prune_rule(i)
                    i -= 1
                self.save_cfg()
                self.refresh_audio(False)
                self.push_settings(False)


def main() raises:
    var bridge = AudioBridge("AudioBridge.dll")
    var argc = bridge.get_arg_count()
    var mode_dump = False
    var smoke_bmp = String("")
    var smoke_expanded = False
    var smoke_mixer = False
    var smoke_tab = Int32(0)
    var smoke_light = False

    var i = 1
    while i < argc:
        var a = bridge.get_arg(i)
        if a == "--dump":
            mode_dump = True
        elif a == "--smoke-ui" and i + 1 < argc:
            i += 1
            smoke_bmp = bridge.get_arg(i)
        elif a == "--expanded":
            smoke_expanded = True
        elif a == "--mixer":
            smoke_mixer = True
        elif a == "--recording":
            smoke_tab = 1
        elif a == "--light":
            smoke_light = True
        i += 1

    var headless = mode_dump or smoke_bmp.byte_length() > 0
    if not headless:
        if not bridge.take_single_instance("Local\\EarTrumpetMojo-8f7a42c1-3d19-4c88-a9f0-e47b1102a5b3"):
            return

    var rc = bridge.init(headless)
    if rc != 0:
        bridge.write_stdout("EarTrumpet Mojo init failed: " + String(rc) + "\n")
        return

    var appdata = bridge.get_appdata_dir()
    var cfg_path = appdata + "\\config.ini"
    var app = AppController(bridge^, cfg_path)
    app.refresh_audio(not headless)

    if mode_dump:
        app.bridge.write_stdout(app.build_diagnostics_text())
        app.bridge.shutdown()
        return

    if smoke_bmp.byte_length() > 0:
        app.cfg.is_expanded = smoke_expanded
        app.cfg.active_tab = smoke_tab
        app.ui.mixer_mode = smoke_mixer
        if smoke_light:
            app.cfg.theme_mode = THEME_LIGHT
        else:
            app.cfg.theme_mode = THEME_DARK
        app.cfg.backdrop_mode = 2  # Solid for crisp BMP verification
        app.render_flyout()
        _ = app.bridge.flyout_save_bmp(smoke_bmp)
        app.bridge.write_stdout(
            "SMOKE_OK w=" + String(app.dl.width) + " h=" + String(app.dl.height)
            + " cmds=" + String(len(app.dl.cmds))
            + " devs=" + String(len(app.model.devices))
            + " mem_kb=" + String(app.bridge.get_working_set_kb()) + "\n"
        )
        app.bridge.shutdown()
        return

    app.register_all_hotkeys()
    app.update_tray()

    var ev = EtmEvent()
    while True:
        var res = app.bridge.poll_event(ev, 250)
        if res < 0 or ev.kind == ETM_EV_QUIT:
            break
        if res > 0:
            app.handle_event(ev)

    app.bridge.shutdown()
