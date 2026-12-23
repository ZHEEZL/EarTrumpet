"""Typed Mojo FFI wrapper around native AudioBridge.dll."""

from std.ffi import OwnedDLHandle
from std.memory import Pointer
from types import (
    EtmEvent,
    EtmDeviceInfo,
    EtmSessionInfo,
    EtmDrawCmd,
    EtmMenuItem,
    EtmSettingsSnapshot,
    EtmRuleDisplay,
    EtmMixerRow,
)


def _read_str_fn(lib: OwnedDLHandle, fn_name: String) raises -> String:
    var buf = List[UInt8](length=1024, fill=0)
    var n = lib.get_function[Int32](fn_name)(buf.unsafe_ptr(), Int32(1024))
    if n <= 0:
        return String("")
    var out = List[UInt8](capacity=Int(n))
    for i in range(Int(n)):
        if buf[i] == 0:
            break
        out.append(buf[i])
    return String(from_utf8_lossy=out)


struct AudioBridge(Movable):
    var lib: OwnedDLHandle

    def __init__(out self, dll_path: String = "AudioBridge.dll") raises:
        self.lib = OwnedDLHandle(dll_path)

    def init(self, headless: Bool) raises -> Int32:
        return self.lib.get_function[Int32]("etm_init")(Int32(1) if headless else Int32(0))

    def shutdown(self) raises:
        self.lib.get_function("etm_shutdown")()

    def take_single_instance(self, mutex_name: String) raises -> Bool:
        var s = mutex_name.copy()
        return self.lib.get_function[Int32]("etm_take_single_instance")(s.as_c_string_span().ptr()) != 0

    def poll_event(self, mut ev: EtmEvent, timeout_ms: Int32) raises -> Int32:
        return self.lib.get_function[Int32]("etm_poll_event")(Pointer(to=ev), timeout_ms)

    def request_quit(self) raises:
        self.lib.get_function("etm_request_quit")()

    def set_tick_active(self, active: Bool) raises:
        self.lib.get_function("etm_set_tick_active")(Int32(1) if active else Int32(0))

    def is_system_light_theme(self) raises -> Bool:
        return self.lib.get_function[Int32]("etm_is_system_light_theme")() != 0

    def get_accent_argb(self) raises -> UInt32:
        return self.lib.get_function[UInt32]("etm_get_accent_argb")()

    def is_windows_ru(self) raises -> Bool:
        return self.lib.get_function[Int32]("etm_is_windows_ru")() != 0

    def get_win_build(self) raises -> Int32:
        return self.lib.get_function[Int32]("etm_get_win_build")()

    def get_appdata_dir(self) raises -> String:
        return _read_str_fn(self.lib, "etm_get_appdata_dir")

    def get_exe_dir(self) raises -> String:
        return _read_str_fn(self.lib, "etm_get_exe_dir")

    def get_autostart(self) raises -> Int32:
        return self.lib.get_function[Int32]("etm_get_autostart")()

    def set_autostart(self, enable: Bool) raises -> Int32:
        return self.lib.get_function[Int32]("etm_set_autostart")(Int32(1) if enable else Int32(0))

    def write_stdout(self, text: String) raises:
        var s = text.copy()
        self.lib.get_function("etm_write_stdout")(s.as_c_string_span().ptr())

    def get_arg_count(self) raises -> Int:
        return Int(self.lib.get_function[Int32]("etm_get_arg_count")())

    def get_arg(self, idx: Int) raises -> String:
        var buf = List[UInt8](length=1024, fill=0)
        var n = self.lib.get_function[Int32]("etm_get_arg")(Int32(idx), buf.unsafe_ptr(), Int32(1024))
        if n <= 0:
            return String("")
        var out = List[UInt8](capacity=Int(n))
        for i in range(Int(n)):
            if buf[i] == 0:
                break
            out.append(buf[i])
        return String(from_utf8_lossy=out)

    def get_tick_ms(self) raises -> Int64:
        return self.lib.get_function[Int64]("etm_get_tick_ms")()

    def get_working_set_kb(self) raises -> UInt32:
        return self.lib.get_function[UInt32]("etm_get_working_set_kb")()

    def shell_open(self, target: String) raises:
        var s = target.copy()
        self.lib.get_function("etm_shell_open")(s.as_c_string_span().ptr())

    def open_control_panel(self, page: String) raises:
        var s = page.copy()
        self.lib.get_function("etm_open_control_panel")(s.as_c_string_span().ptr())

    def open_sound_settings(self, page: String) raises:
        var s = page.copy()
        self.lib.get_function("etm_open_sound_settings")(s.as_c_string_span().ptr())

    def open_legacy_mixer(self) raises:
        self.lib.get_function("etm_open_legacy_mixer")()

    def open_app_location(self, pid: UInt32) raises:
        self.lib.get_function("etm_open_app_location")(pid)

    def show_message_box(self, title: String, body: String) raises:
        var t = title.copy()
        var b = body.copy()
        self.lib.get_function("etm_show_message_box")(t.as_c_string_span().ptr(), b.as_c_string_span().ptr())

    def save_text_dialog(self, default_name: String, text: String) raises -> Int32:
        var n = default_name.copy()
        var t = text.copy()
        return self.lib.get_function[Int32]("etm_save_text_dialog")(
            n.as_c_string_span().ptr(), t.as_c_string_span().ptr()
        )

    def audio_refresh(self) raises -> Int32:
        return self.lib.get_function[Int32]("etm_audio_refresh")()

    def audio_poll_peaks(self) raises -> Int32:
        return self.lib.get_function[Int32]("etm_audio_poll_peaks")()

    def get_device_count(self) raises -> Int:
        return Int(self.lib.get_function[Int32]("etm_get_device_count")())

    def get_device_info(self, idx: Int, mut out_dev: EtmDeviceInfo) raises -> Int32:
        return self.lib.get_function[Int32]("etm_get_device_info")(Int32(idx), Pointer(to=out_dev))

    def get_session_count(self, dev_idx: Int) raises -> Int:
        return Int(self.lib.get_function[Int32]("etm_get_session_count")(Int32(dev_idx)))

    def get_session_info(self, dev_idx: Int, sess_idx: Int, mut out_sess: EtmSessionInfo) raises -> Int32:
        return self.lib.get_function[Int32]("etm_get_session_info")(
            Int32(dev_idx), Int32(sess_idx), Pointer(to=out_sess)
        )

    def set_device_volume(self, dev_id: String, linear_vol: Float32) raises -> Int32:
        var d = dev_id.copy()
        return self.lib.get_function[Int32]("etm_set_device_volume")(d.as_c_string_span().ptr(), linear_vol)

    def set_device_mute(self, dev_id: String, muted: Bool) raises -> Int32:
        var d = dev_id.copy()
        return self.lib.get_function[Int32]("etm_set_device_mute")(
            d.as_c_string_span().ptr(), Int32(1) if muted else Int32(0)
        )

    def set_device_channel_volume(self, dev_id: String, ch: Int, linear_vol: Float32) raises -> Int32:
        var d = dev_id.copy()
        return self.lib.get_function[Int32]("etm_set_device_channel_volume")(
            d.as_c_string_span().ptr(), Int32(ch), linear_vol
        )

    def set_default_device(self, dev_id: String, role_mask: Int32) raises -> Int32:
        var d = dev_id.copy()
        return self.lib.get_function[Int32]("etm_set_default_device")(d.as_c_string_span().ptr(), role_mask)

    def set_session_volume(self, dev_id: String, session_id: String, linear_vol: Float32) raises -> Int32:
        var d = dev_id.copy()
        var s = session_id.copy()
        return self.lib.get_function[Int32]("etm_set_session_volume")(
            d.as_c_string_span().ptr(), s.as_c_string_span().ptr(), linear_vol
        )

    def set_session_mute(self, dev_id: String, session_id: String, muted: Bool) raises -> Int32:
        var d = dev_id.copy()
        var s = session_id.copy()
        return self.lib.get_function[Int32]("etm_set_session_mute")(
            d.as_c_string_span().ptr(), s.as_c_string_span().ptr(), Int32(1) if muted else Int32(0)
        )

    def set_session_channel_volume(self, dev_id: String, session_id: String, ch: Int, linear_vol: Float32) raises -> Int32:
        var d = dev_id.copy()
        var s = session_id.copy()
        return self.lib.get_function[Int32]("etm_set_session_channel_volume")(
            d.as_c_string_span().ptr(), s.as_c_string_span().ptr(), Int32(ch), linear_vol
        )

    def move_pid_to_device(self, pid: UInt32, flow: Int32, target_dev_id: String) raises -> Int32:
        var t = target_dev_id.copy()
        return self.lib.get_function[Int32]("etm_move_pid_to_device")(
            pid, flow, t.as_c_string_span().ptr()
        )

    def reset_all_persisted_endpoints(self) raises -> Int32:
        return self.lib.get_function[Int32]("etm_reset_all_persisted_endpoints")()

    def tray_update(
        self,
        visible: Bool,
        vol_pct: Int,
        muted: Bool,
        has_device: Bool,
        style: Int32,
        dark_theme: Bool,
        tooltip: String,
    ) raises:
        var tip = tooltip.copy()
        self.lib.get_function("etm_tray_update")(
            Int32(1) if visible else Int32(0),
            Int32(vol_pct),
            Int32(1) if muted else Int32(0),
            Int32(1) if has_device else Int32(0),
            style,
            Int32(1) if dark_theme else Int32(0),
            tip.as_c_string_span().ptr(),
        )

    def tray_show_menu(
        self, items: List[EtmMenuItem], sx: Int32, sy: Int32, dark_mode: Bool
    ) raises -> Int32:
        return self.lib.get_function[Int32]("etm_tray_show_menu")(
            items.unsafe_ptr(), Int32(len(items)), sx, sy, Int32(1) if dark_mode else Int32(0)
        )

    def register_hotkey(self, hk_id: Int32, vk: Int32, mods: Int32) raises:
        self.lib.get_function("etm_register_hotkey")(hk_id, vk, mods)

    def set_global_wheel_hook(self, enable: Bool) raises:
        self.lib.get_function("etm_set_global_wheel_hook")(Int32(1) if enable else Int32(0))

    def flyout_show(self, w: Int, h: Int, dark_mode: Bool, backdrop_mode: Int32) raises:
        self.lib.get_function("etm_flyout_show")(
            Int32(w), Int32(h), Int32(1) if dark_mode else Int32(0), backdrop_mode
        )

    def flyout_hide(self) raises:
        self.lib.get_function("etm_flyout_hide")()

    def flyout_is_visible(self) raises -> Bool:
        return self.lib.get_function[Int32]("etm_flyout_is_visible")() != 0

    def flyout_present(
        self,
        cmds: List[EtmDrawCmd],
        str_pool: List[UInt8],
        w: Int,
        h: Int,
        dark_mode: Bool,
        backdrop_mode: Int32,
    ) raises:
        self.lib.get_function("etm_flyout_present")(
            cmds.unsafe_ptr(),
            Int32(len(cmds)),
            str_pool.unsafe_ptr(),
            Int32(len(str_pool)),
            Int32(w),
            Int32(h),
            Int32(1) if dark_mode else Int32(0),
            backdrop_mode,
        )

    def flyout_save_bmp(self, path: String) raises -> Int32:
        var p = path.copy()
        return self.lib.get_function[Int32]("etm_flyout_save_bmp")(p.as_c_string_span().ptr())

    def flyout_get_popup_anchor(self, dip_x: Int, dip_y: Int) raises -> Tuple[Int32, Int32]:
        var sx = Int32(0)
        var sy = Int32(0)
        _ = self.lib.get_function[Int32]("etm_flyout_get_popup_anchor")(
            Int32(dip_x), Int32(dip_y), Pointer(to=sx), Pointer(to=sy)
        )
        return (sx, sy)

    def mixer_show_or_toggle(self, dark_mode: Bool, is_ru: Bool) raises:
        self.lib.get_function("etm_mixer_show_or_toggle")(
            Int32(1) if dark_mode else Int32(0), Int32(1) if is_ru else Int32(0)
        )

    def mixer_is_visible(self) raises -> Bool:
        return self.lib.get_function[Int32]("etm_mixer_is_visible")() != 0

    def mixer_update(
        self,
        rows: List[EtmMixerRow],
        dark_mode: Bool,
        is_ru: Bool,
        show_peaks: Bool,
        accent_argb: UInt32,
    ) raises:
        self.lib.get_function("etm_mixer_update")(
            rows.unsafe_ptr(),
            Int32(len(rows)),
            Int32(1) if dark_mode else Int32(0),
            Int32(1) if is_ru else Int32(0),
            Int32(1) if show_peaks else Int32(0),
            accent_argb,
        )

    def settings_show_or_focus(
        self,
        mut snap: EtmSettingsSnapshot,
        rules: List[EtmRuleDisplay],
        dark_mode: Bool,
        accent_argb: UInt32,
    ) raises:
        self.lib.get_function("etm_settings_show_or_focus")(
            Pointer(to=snap),
            rules.unsafe_ptr(),
            Int32(len(rules)),
            Int32(1) if dark_mode else Int32(0),
            accent_argb,
        )

    def settings_update(
        self,
        mut snap: EtmSettingsSnapshot,
        rules: List[EtmRuleDisplay],
        dark_mode: Bool,
        accent_argb: UInt32,
    ) raises:
        self.lib.get_function("etm_settings_update")(
            Pointer(to=snap),
            rules.unsafe_ptr(),
            Int32(len(rules)),
            Int32(1) if dark_mode else Int32(0),
            accent_argb,
        )

    def settings_is_visible(self) raises -> Bool:
        return self.lib.get_function[Int32]("etm_settings_is_visible")() != 0
