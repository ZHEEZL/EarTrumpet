"""Pure Mojo settings and per-app rule persistence (config.ini)."""

from std.os import makedirs
from std.os.path import exists, dirname
from types import (
    CURVE_EARTRUMPET_LOG,
    THEME_AUTO,
    BACKDROP_ACRYLIC,
    LANG_AUTO,
    EtmSettingsSnapshot,
    EtmRuleDisplay,
    string_to_c_array,
)


def _strip_cr(s: String) -> String:
    var b = s.as_bytes()
    var end = len(b)
    while end > 0 and (b[end - 1] == 13 or b[end - 1] == 10 or b[end - 1] == 32 or b[end - 1] == 9):
        end -= 1
    var start = 0
    while start < end and (b[start] == 32 or b[start] == 9):
        start += 1
    if start >= end:
        return String("")
    var out = List[UInt8](capacity=end - start)
    for i in range(start, end):
        out.append(b[i])
    return String(from_utf8_lossy=out)


def _parse_int(s: String, fallback: Int32) -> Int32:
    var t = _strip_cr(s)
    if t.byte_length() == 0:
        return fallback
    try:
        return Int32(Int(t))
    except:
        return fallback


def _parse_float(s: String, fallback: Float32) -> Float32:
    var t = _strip_cr(s)
    if t.byte_length() == 0:
        return fallback
    try:
        return Float32(Float64(t))
    except:
        return fallback


def _escape_val(s: String) -> String:
    var bytes = s.as_bytes()
    var buf = List[UInt8](capacity=len(bytes))
    for i in range(len(bytes)):
        var c = bytes[i]
        if c == 10 or c == 13 or c == 124:  # replace \n, \r, | safely
            buf.append(95)  # '_'
        else:
            buf.append(c)
    return String(from_utf8_lossy=buf)


def _split_char(s: String, sep_byte: UInt8) -> List[String]:
    var parts = List[String]()
    var bytes = s.as_bytes()
    var start = 0
    for i in range(len(bytes)):
        if bytes[i] == sep_byte:
            var chunk = List[UInt8](capacity=i - start)
            for j in range(start, i):
                chunk.append(bytes[j])
            parts.append(String(from_utf8_lossy=chunk))
            start = i + 1
    var tail = List[UInt8](capacity=len(bytes) - start)
    for j in range(start, len(bytes)):
        tail.append(bytes[j])
    parts.append(String(from_utf8_lossy=tail))
    return parts^


struct AppRule(Copyable, Movable):
    """Per-app persisted rule: pin, hide, preferred volume/mute, preferred device."""

    var key: String       # app_id or lowercased exe_name
    var label: String
    var pinned: Bool
    var hidden: Bool
    var has_volume: Bool
    var volume: Float32   # linear [0..1]
    var muted: Bool
    var device_id: String # empty = no forced routing

    def __init__(out self):
        self.key = String("")
        self.label = String("")
        self.pinned = False
        self.hidden = False
        self.has_volume = False
        self.volume = 1.0
        self.muted = False
        self.device_id = String("")

    def __init__(
        out self,
        key: String,
        label: String,
        pinned: Bool = False,
        hidden: Bool = False,
        has_volume: Bool = False,
        volume: Float32 = 1.0,
        muted: Bool = False,
        device_id: String = "",
    ):
        self.key = key
        self.label = label
        self.pinned = pinned
        self.hidden = hidden
        self.has_volume = has_volume
        self.volume = volume
        self.muted = muted
        self.device_id = device_id

    def is_empty(self) -> Bool:
        return (not self.pinned) and (not self.hidden) and (not self.has_volume) and self.device_id.byte_length() == 0

    def to_display(self) -> EtmRuleDisplay:
        var d = EtmRuleDisplay()
        string_to_c_array(d.label, self.label if self.label.byte_length() > 0 else self.key)
        var det = String("")
        if self.pinned:
            det += "pin · "
        if self.hidden:
            det += "hidden · "
        if self.has_volume:
            var pct = Int(self.volume * 100.0 + 0.5)
            det += String(pct) + "%"
            if self.muted:
                det += " mute"
            det += " · "
        if self.device_id.byte_length() > 0:
            det += "routed"
        # Trim trailing " · "
        var b = det.as_bytes()
        var n = len(b)
        if n >= 4 and b[n - 1] == 32 and b[n - 2] == 0xB7:
            var trimmed = List[UInt8](capacity=n - 4)
            for i in range(n - 4):
                trimmed.append(b[i])
            det = String(from_utf8_lossy=trimmed)
        string_to_c_array(d.detail, det)
        return d^


struct AppConfig(Copyable, Movable):
    var theme_mode: Int32
    var backdrop_mode: Int32
    var lang_mode: Int32
    var volume_curve: Int32
    var readout_mode: Int32
    var tray_icon_style: Int32
    var scroll_tray: Bool
    var scroll_global: Bool
    var show_peak_meters: Bool
    var show_hidden: Bool
    var is_expanded: Bool
    var active_tab: Int32
    var hk_vk: Array[Int32, 8]
    var hk_mods: Array[Int32, 8]
    var rules: List[AppRule]

    def __init__(out self):
        self.theme_mode = THEME_AUTO
        self.backdrop_mode = BACKDROP_ACRYLIC
        self.lang_mode = LANG_AUTO
        self.volume_curve = CURVE_EARTRUMPET_LOG
        self.readout_mode = 0
        self.tray_icon_style = 0
        self.scroll_tray = True
        self.scroll_global = False
        self.show_peak_meters = True
        self.show_hidden = False
        self.is_expanded = False
        self.active_tab = 0
        self.hk_vk = Array[Int32, 8](fill=0)
        self.hk_mods = Array[Int32, 8](fill=0)
        self.rules = List[AppRule]()

    def find_rule(self, key: String) -> Int:
        for i in range(len(self.rules)):
            if self.rules[i].key == key:
                return i
        return -1

    def ensure_rule(mut self, key: String, label: String) -> Int:
        var idx = self.find_rule(key)
        if idx >= 0:
            if label.byte_length() > 0:
                self.rules[idx].label = label
            return idx
        self.rules.append(AppRule(key, label))
        return len(self.rules) - 1

    def prune_rule(mut self, idx: Int):
        if idx >= 0 and idx < len(self.rules):
            if self.rules[idx].is_empty():
                _ = self.rules.pop(idx)

    def is_pinned(self, key: String) -> Bool:
        var idx = self.find_rule(key)
        return idx >= 0 and self.rules[idx].pinned

    def is_hidden(self, key: String) -> Bool:
        var idx = self.find_rule(key)
        return idx >= 0 and self.rules[idx].hidden

    def to_snapshot(self, autostart: Int32) -> EtmSettingsSnapshot:
        var s = EtmSettingsSnapshot()
        s.theme_mode = self.theme_mode
        s.backdrop_mode = self.backdrop_mode
        s.lang_mode = self.lang_mode
        s.volume_curve = self.volume_curve
        s.tray_icon_style = self.tray_icon_style
        s.scroll_tray = Int32(1) if self.scroll_tray else Int32(0)
        s.scroll_global = Int32(1) if self.scroll_global else Int32(0)
        s.show_peak_meters = Int32(1) if self.show_peak_meters else Int32(0)
        s.show_hidden = Int32(1) if self.show_hidden else Int32(0)
        s.is_expanded = Int32(1) if self.is_expanded else Int32(0)
        s.autostart = autostart
        s.active_tab = self.active_tab
        s.hk_vk = self.hk_vk.copy()
        s.hk_mods = self.hk_mods.copy()
        s.rule_count = Int32(len(self.rules))
        s.readout_mode = self.readout_mode
        return s^

    def serialize(self) -> String:
        var out = String("# EarTrumpet Mojo Configuration\n")
        out += "theme_mode=" + String(self.theme_mode) + "\n"
        out += "backdrop_mode=" + String(self.backdrop_mode) + "\n"
        out += "lang_mode=" + String(self.lang_mode) + "\n"
        out += "volume_curve=" + String(self.volume_curve) + "\n"
        out += "readout_mode=" + String(self.readout_mode) + "\n"
        out += "tray_icon_style=" + String(self.tray_icon_style) + "\n"
        out += "scroll_tray=" + String(1 if self.scroll_tray else 0) + "\n"
        out += "scroll_global=" + String(1 if self.scroll_global else 0) + "\n"
        out += "show_peak_meters=" + String(1 if self.show_peak_meters else 0) + "\n"
        out += "show_hidden=" + String(1 if self.show_hidden else 0) + "\n"
        out += "is_expanded=" + String(1 if self.is_expanded else 0) + "\n"
        out += "active_tab=" + String(self.active_tab) + "\n"
        for i in range(8):
            out += "hk_" + String(i) + "=" + String(self.hk_vk[i]) + "," + String(self.hk_mods[i]) + "\n"
        for i in range(len(self.rules)):
            var r = self.rules[i].copy()
            out += "rule="
            out += _escape_val(r.key) + "|"
            out += _escape_val(r.label) + "|"
            out += String(1 if r.pinned else 0) + "|"
            out += String(1 if r.hidden else 0) + "|"
            out += String(1 if r.has_volume else 0) + "|"
            out += String(Float64(r.volume)) + "|"
            out += String(1 if r.muted else 0) + "|"
            out += _escape_val(r.device_id) + "\n"
        return out

    def deserialize(mut self, content: String):
        var lines = _split_char(content, 10)  # '\n'
        self.rules.clear()
        for i in range(len(lines)):
            var line = _strip_cr(lines[i])
            if line.byte_length() == 0:
                continue
            var b = line.as_bytes()
            if b[0] == 35:  # '#'
                continue
            var eq_pos = -1
            for j in range(len(b)):
                if b[j] == 61:  # '='
                    eq_pos = j
                    break
            if eq_pos <= 0:
                continue
            var kb = List[UInt8](capacity=eq_pos)
            for j in range(eq_pos):
                kb.append(b[j])
            var vb = List[UInt8](capacity=len(b) - eq_pos - 1)
            for j in range(eq_pos + 1, len(b)):
                vb.append(b[j])
            var k = _strip_cr(String(from_utf8_lossy=kb))
            var v = _strip_cr(String(from_utf8_lossy=vb))

            if k == "theme_mode":
                self.theme_mode = _parse_int(v, THEME_AUTO)
            elif k == "backdrop_mode":
                self.backdrop_mode = _parse_int(v, BACKDROP_ACRYLIC)
            elif k == "lang_mode":
                self.lang_mode = _parse_int(v, LANG_AUTO)
            elif k == "volume_curve":
                self.volume_curve = _parse_int(v, CURVE_EARTRUMPET_LOG)
            elif k == "readout_mode":
                var rm = _parse_int(v, 0)
                if rm < 0 or rm > 2:
                    rm = 0
                self.readout_mode = rm
            elif k == "tray_icon_style":
                self.tray_icon_style = _parse_int(v, 0)
            elif k == "scroll_tray":
                self.scroll_tray = _parse_int(v, 1) != 0
            elif k == "scroll_global":
                self.scroll_global = _parse_int(v, 0) != 0
            elif k == "show_peak_meters":
                self.show_peak_meters = _parse_int(v, 1) != 0
            elif k == "show_hidden":
                self.show_hidden = _parse_int(v, 0) != 0
            elif k == "is_expanded":
                self.is_expanded = _parse_int(v, 0) != 0
            elif k == "active_tab":
                self.active_tab = _parse_int(v, 0)
            elif k == "rule":
                var f = _split_char(v, 124)  # '|'
                if len(f) >= 8:
                    var rule = AppRule(
                        f[0],
                        f[1],
                        _parse_int(f[2], 0) != 0,
                        _parse_int(f[3], 0) != 0,
                        _parse_int(f[4], 0) != 0,
                        _parse_float(f[5], 1.0),
                        _parse_int(f[6], 0) != 0,
                        f[7],
                    )
                    if not rule.is_empty():
                        self.rules.append(rule^)
            else:
                for hi in range(8):
                    if k == ("hk_" + String(hi)):
                        var pair = _split_char(v, 44)  # ','
                        if len(pair) >= 2:
                            self.hk_vk[hi] = _parse_int(pair[0], 0)
                            self.hk_mods[hi] = _parse_int(pair[1], 0)


def load_config(path: String) -> AppConfig:
    var cfg = AppConfig()
    if not exists(path):
        return cfg^
    try:
        var f = open(path, "r")
        var text = f.read()
        f^.close()
        cfg.deserialize(text)
    except:
        pass
    return cfg^


def save_config(path: String, cfg: AppConfig):
    try:
        var par = dirname(path)
        if par.byte_length() > 0 and not exists(par):
            makedirs(par, exist_ok=True)
        var f = open(path, "w")
        f.write(cfg.serialize())
        f^.close()
    except:
        pass
