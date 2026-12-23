"""Pure Mojo audio model: devices, session grouping, sorting, search, peak ballistics."""

from types import (
    EtmDeviceInfo,
    EtmSessionInfo,
    FLOW_RENDER,
    FLOW_CAPTURE,
    c_array_to_string,
)
from audio_math import PeakBallistics, clamp01, linear_to_display
from config import AppConfig
from i18n import s_system_sounds


def ascii_lower_utf8(s: String) -> String:
    """Lowercase ASCII + UTF-8 Cyrillic (А-Я -> а-я, Ё -> ё) for fast search & sorting."""
    var b = s.as_bytes()
    var n = len(b)
    var out = List[UInt8](capacity=n)
    var i = 0
    while i < n:
        var c = b[i]
        if c >= 65 and c <= 90:
            out.append(c + 32)
            i += 1
        elif c == 0xD0 and i + 1 < n:
            var c2 = b[i + 1]
            if c2 >= 0x90 and c2 <= 0x9F:  # А..П -> а..п
                out.append(0xD0)
                out.append(c2 + 0x20)
            elif c2 >= 0xA0 and c2 <= 0xAF:  # Р..Я -> р..я
                out.append(0xD1)
                out.append(c2 - 0x20)
            elif c2 == 0x81:  # Ё -> ё
                out.append(0xD1)
                out.append(0x91)
            else:
                out.append(c)
                out.append(c2)
            i += 2
        else:
            out.append(c)
            i += 1
    return String(from_utf8_lossy=out)


def contains_ci(haystack: String, needle_lower: String) -> Bool:
    if needle_lower.byte_length() == 0:
        return True
    var h = ascii_lower_utf8(haystack)
    return h.find(needle_lower) is not None


struct SessionModel(Copyable, Movable):
    var dev_idx: Int
    var dev_id: String
    var session_id: String
    var all_session_ids: List[String]
    var all_pids: List[UInt32]
    var pid: UInt32
    var group_key: String
    var rule_key: String
    var display_name: String
    var exe_name: String
    var app_id: String
    var persisted_dev_id: String
    var is_active: Bool
    var is_muted: Bool
    var is_system_sounds: Bool
    var is_desktop_app: Bool
    var is_pinned: Bool
    var is_hidden: Bool
    var has_rule: Bool
    var volume_lin: Float32
    var channel_count: Int
    var ch_vol: Array[Float32, 8]
    var raw_peak_l: Float32
    var raw_peak_r: Float32
    var peak_l: Float32
    var peak_r: Float32
    var hold_l: Float32
    var hold_r: Float32

    def __init__(out self):
        self.dev_idx = 0
        self.dev_id = String("")
        self.session_id = String("")
        self.all_session_ids = List[String]()
        self.all_pids = List[UInt32]()
        self.pid = 0
        self.group_key = String("")
        self.rule_key = String("")
        self.display_name = String("")
        self.exe_name = String("")
        self.app_id = String("")
        self.persisted_dev_id = String("")
        self.is_active = False
        self.is_muted = False
        self.is_system_sounds = False
        self.is_desktop_app = True
        self.is_pinned = False
        self.is_hidden = False
        self.has_rule = False
        self.volume_lin = 1.0
        self.channel_count = 0
        self.ch_vol = Array[Float32, 8](fill=1.0)
        self.raw_peak_l = 0.0
        self.raw_peak_r = 0.0
        self.peak_l = 0.0
        self.peak_r = 0.0
        self.hold_l = 0.0
        self.hold_r = 0.0


struct DeviceModel(Copyable, Movable):
    var raw_idx: Int
    var id: String
    var name: String
    var flow: Int32
    var is_default_media: Bool
    var is_default_comm: Bool
    var is_muted: Bool
    var volume_lin: Float32
    var channel_count: Int
    var ch_vol: Array[Float32, 8]
    var raw_peak_l: Float32
    var raw_peak_r: Float32
    var peak_l: Float32
    var peak_r: Float32
    var hold_l: Float32
    var hold_r: Float32
    var sessions: List[SessionModel]

    def __init__(out self):
        self.raw_idx = 0
        self.id = String("")
        self.name = String("")
        self.flow = FLOW_RENDER
        self.is_default_media = False
        self.is_default_comm = False
        self.is_muted = False
        self.volume_lin = 1.0
        self.channel_count = 0
        self.ch_vol = Array[Float32, 8](fill=1.0)
        self.raw_peak_l = 0.0
        self.raw_peak_r = 0.0
        self.peak_l = 0.0
        self.peak_r = 0.0
        self.hold_l = 0.0
        self.hold_r = 0.0
        self.sessions = List[SessionModel]()


struct PeakEntry(Copyable, Movable):
    var key: String
    var bal: PeakBallistics

    def __init__(out self, key: String):
        self.key = key
        self.bal = PeakBallistics()


struct AudioStateModel(Copyable, Movable):
    var devices: List[DeviceModel]
    var peaks: List[PeakEntry]

    def __init__(out self):
        self.devices = List[DeviceModel]()
        self.peaks = List[PeakEntry]()

    def _find_or_add_peak(mut self, key: String) -> Int:
        for i in range(len(self.peaks)):
            if self.peaks[i].key == key:
                return i
        self.peaks.append(PeakEntry(key))
        return len(self.peaks) - 1

    def build_device_from_info(
        mut self,
        raw_idx: Int,
        info: EtmDeviceInfo,
        raw_sessions: List[EtmSessionInfo],
        cfg: AppConfig,
        is_ru: Bool,
    ) -> DeviceModel:
        var dev = DeviceModel()
        dev.raw_idx = raw_idx
        dev.id = c_array_to_string(info.id)
        dev.name = c_array_to_string(info.name)
        dev.flow = info.flow
        dev.is_default_media = info.is_default_media != 0
        dev.is_default_comm = info.is_default_comm != 0
        dev.is_muted = info.is_muted != 0
        dev.volume_lin = clamp01(info.volume)
        dev.channel_count = Int(info.channel_count)
        dev.ch_vol = info.ch_vol.copy()
        dev.raw_peak_l = clamp01(info.peak_l)
        dev.raw_peak_r = clamp01(info.peak_r)

        # Group sessions by app_id (fallback: grouping GUID or exe_name), matching EarTrumpet!
        for i in range(len(raw_sessions)):
            var rs = raw_sessions[i].copy()
            var is_sys = rs.is_system_sounds != 0
            var app_id = c_array_to_string(rs.app_id)
            var exe_name = c_array_to_string(rs.exe_name)
            var disp_name = c_array_to_string(rs.display_name)
            var grp = c_array_to_string(rs.grouping)
            var sid = c_array_to_string(rs.session_id)
            var persisted = c_array_to_string(rs.persisted_dev_id)

            if is_sys:
                disp_name = s_system_sounds(is_ru)
            elif disp_name.byte_length() == 0:
                disp_name = exe_name if exe_name.byte_length() > 0 else String("Audio Session")

            var rule_key = String("__system_sounds__")
            if not is_sys:
                if app_id.byte_length() > 0:
                    rule_key = ascii_lower_utf8(app_id)
                elif exe_name.byte_length() > 0:
                    rule_key = ascii_lower_utf8(exe_name)
                else:
                    rule_key = String("pid:") + String(rs.pid)

            var group_key = rule_key
            if not is_sys and grp.byte_length() > 0 and app_id.byte_length() == 0:
                group_key = grp

            # Merge into existing group on the same device
            var existing = -1
            for g in range(len(dev.sessions)):
                if dev.sessions[g].group_key == group_key:
                    existing = g
                    break

            if existing >= 0:
                dev.sessions[existing].all_session_ids.append(sid)
                var has_pid = False
                for pi in range(len(dev.sessions[existing].all_pids)):
                    if dev.sessions[existing].all_pids[pi] == rs.pid:
                        has_pid = True
                        break
                if not has_pid and rs.pid != 0:
                    dev.sessions[existing].all_pids.append(rs.pid)
                if rs.state == 1:
                    dev.sessions[existing].is_active = True
                if rs.peak_l > dev.sessions[existing].raw_peak_l:
                    dev.sessions[existing].raw_peak_l = clamp01(rs.peak_l)
                if rs.peak_r > dev.sessions[existing].raw_peak_r:
                    dev.sessions[existing].raw_peak_r = clamp01(rs.peak_r)
                if dev.sessions[existing].display_name.byte_length() == 0 and disp_name.byte_length() > 0:
                    dev.sessions[existing].display_name = disp_name
            else:
                var sm = SessionModel()
                sm.dev_idx = raw_idx
                sm.dev_id = dev.id
                sm.session_id = sid
                sm.all_session_ids.append(sid)
                sm.pid = rs.pid
                if rs.pid != 0:
                    sm.all_pids.append(rs.pid)
                sm.group_key = group_key
                sm.rule_key = rule_key
                sm.display_name = disp_name
                sm.exe_name = exe_name
                sm.app_id = app_id
                sm.persisted_dev_id = persisted
                sm.is_active = rs.state == 1
                sm.is_muted = rs.is_muted != 0
                sm.is_system_sounds = is_sys
                sm.is_desktop_app = rs.is_desktop_app != 0
                sm.volume_lin = clamp01(rs.volume)
                sm.channel_count = Int(rs.channel_count)
                sm.ch_vol = rs.ch_vol.copy()
                sm.raw_peak_l = clamp01(rs.peak_l)
                sm.raw_peak_r = clamp01(rs.peak_r)

                var r_idx = cfg.find_rule(rule_key)
                if r_idx >= 0:
                    sm.has_rule = True
                    sm.is_pinned = cfg.rules[r_idx].pinned
                    sm.is_hidden = cfg.rules[r_idx].hidden
                dev.sessions.append(sm^)

        # Sort sessions: pinned first -> active first -> system sounds last -> alphabetical
        self.sort_sessions(dev.sessions)
        return dev^

    def sort_sessions(self, mut sessions: List[SessionModel]):
        var n = len(sessions)
        for i in range(1, n):
            var key = sessions[i].copy()
            var j = i - 1
            while j >= 0 and _session_less(key, sessions[j]):
                sessions[j + 1] = sessions[j].copy()
                j -= 1
            sessions[j + 1] = key^

    def sort_devices(mut self):
        var n = len(self.devices)
        for i in range(1, n):
            var key = self.devices[i].copy()
            var j = i - 1
            while j >= 0 and _device_less(key, self.devices[j]):
                self.devices[j + 1] = self.devices[j].copy()
                j -= 1
            self.devices[j + 1] = key^

    def update_ballistics(mut self, dt_sec: Float32):
        for di in range(len(self.devices)):
            var dk = String("dev:") + self.devices[di].id
            var pi = self._find_or_add_peak(dk)
            var dl = Float32(0.0) if self.devices[di].is_muted else self.devices[di].raw_peak_l
            var dr = Float32(0.0) if self.devices[di].is_muted else self.devices[di].raw_peak_r
            self.peaks[pi].bal.update(dl, dr, dt_sec)
            self.devices[di].peak_l = self.peaks[pi].bal.l
            self.devices[di].peak_r = self.peaks[pi].bal.r
            self.devices[di].hold_l = self.peaks[pi].bal.hold_l
            self.devices[di].hold_r = self.peaks[pi].bal.hold_r

            for si in range(len(self.devices[di].sessions)):
                var sk = self.devices[di].id + "|" + self.devices[di].sessions[si].group_key
                var spi = self._find_or_add_peak(sk)
                var sl = Float32(0.0) if self.devices[di].sessions[si].is_muted else self.devices[di].sessions[si].raw_peak_l
                var sr = Float32(0.0) if self.devices[di].sessions[si].is_muted else self.devices[di].sessions[si].raw_peak_r
                self.peaks[spi].bal.update(sl, sr, dt_sec)
                self.devices[di].sessions[si].peak_l = self.peaks[spi].bal.l
                self.devices[di].sessions[si].peak_r = self.peaks[spi].bal.r
                self.devices[di].sessions[si].hold_l = self.peaks[spi].bal.hold_l
                self.devices[di].sessions[si].hold_r = self.peaks[spi].bal.hold_r

        # Keep peak map bounded
        if len(self.peaks) > 256:
            self.peaks.clear()

    def default_device_index(self, flow: Int32) -> Int:
        var first_match = -1
        for i in range(len(self.devices)):
            if self.devices[i].flow == flow:
                if first_match < 0:
                    first_match = i
                if self.devices[i].is_default_media:
                    return i
        return first_match

    def count_devices(self, flow: Int32) -> Int:
        var c = 0
        for i in range(len(self.devices)):
            if self.devices[i].flow == flow:
                c += 1
        return c


def _device_less(a: DeviceModel, b: DeviceModel) -> Bool:
    if a.flow != b.flow:
        return a.flow < b.flow
    if a.is_default_media != b.is_default_media:
        return a.is_default_media
    return ascii_lower_utf8(a.name) < ascii_lower_utf8(b.name)


def _session_less(a: SessionModel, b: SessionModel) -> Bool:
    if a.is_pinned != b.is_pinned:
        return a.is_pinned
    if a.is_system_sounds != b.is_system_sounds:
        return not a.is_system_sounds
    if a.is_active != b.is_active:
        return a.is_active
    return ascii_lower_utf8(a.display_name) < ascii_lower_utf8(b.display_name)


def session_matches_query(s: SessionModel, query_lower: String, show_hidden: Bool) -> Bool:
    if s.is_hidden and not show_hidden:
        return False
    if query_lower.byte_length() == 0:
        return True
    if contains_ci(s.display_name, query_lower):
        return True
    if contains_ci(s.exe_name, query_lower):
        return True
    return False
