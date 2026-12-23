"""Pure Mojo studio-console layout engine, hit-tester, and draw command builder.

Unslopped direction:
- Product: compact Windows taskbar audio mixer for per-device and per-app levels, routing, and stereo peaks.
- Character: calm, exact, tactile.
- World: matte anodized graphite mixing console with hairline scale detents and phosphor-green signal meters.
- Moments: precision fader tracks with 25/50/75% detents and dual stereo signal meters with peak-hold ticks.
- Signature: monospaced tabular fader readouts (Cascadia Mono), hairline detents, and quiet Ctrl+F keycaps.
"""

from types import (
    EtmDrawCmd,
    ETM_CMD_CLEAR,
    ETM_CMD_ROUND_RECT,
    ETM_CMD_TEXT,
    ETM_CMD_APP_ICON,
    ETM_CMD_LINE,
    ETM_CMD_CLIP_PUSH,
    ETM_CMD_CLIP_POP,
    ETM_CMD_GRAD_RECT,
    ETM_CMD_CIRCLE,
    ETM_TXT_CENTER,
    ETM_TXT_RIGHT,
    ETM_TXT_SEMIBOLD,
    ETM_TXT_GLYPH,
    ETM_TXT_ELLIPSIS,
    ETM_TXT_VCENTER,
    ETM_TXT_MONO,
    FLOW_RENDER,
    FLOW_CAPTURE,
    BACKDROP_SOLID,
)
from audio_math import clamp01, linear_to_display, to_volume_pct, format_db
from config import AppConfig
from model import AudioStateModel, ascii_lower_utf8, session_matches_query
from i18n import (
    s_playback,
    s_recording,
    s_search_placeholder,
    s_no_devices,
    s_no_apps,
    s_no_search_matches,
    s_mixer,
    s_back,
    s_settings,
    s_curve_label,
)

# Hit target kinds
comptime HIT_NONE: Int = 0
comptime HIT_TAB_PLAYBACK: Int = 1
comptime HIT_TAB_RECORDING: Int = 2
comptime HIT_CURVE_CHIP: Int = 3
comptime HIT_EXPAND_BTN: Int = 4
comptime HIT_SEARCH_BOX: Int = 5
comptime HIT_DEV_MUTE: Int = 6
comptime HIT_DEV_SLIDER: Int = 7
comptime HIT_DEV_STAR: Int = 8
comptime HIT_DEV_HEADER: Int = 9
comptime HIT_APP_MUTE: Int = 10
comptime HIT_APP_SLIDER: Int = 11
comptime HIT_APP_ROUTE: Int = 12
comptime HIT_APP_ROW: Int = 13
comptime HIT_APP_CH_L: Int = 14
comptime HIT_APP_CH_R: Int = 15
comptime HIT_BTN_MIXER: Int = 16
comptime HIT_BTN_SETTINGS: Int = 17
comptime HIT_BTN_SOUND_CPL: Int = 18
comptime HIT_BTN_EXIT: Int = 19
comptime HIT_SEARCH_CLEAR: Int = 20
comptime HIT_DEV_CH_L: Int = 21
comptime HIT_DEV_CH_R: Int = 22
comptime HIT_MIXER_BACK: Int = 23

comptime FLYOUT_W: Int = 400
comptime MIXER_COL_W: Float32 = 268.0
comptime MIXER_COL_GAP: Float32 = 12.0
comptime MIXER_PAD: Float32 = 16.0
comptime MIXER_MAX_W: Int = 860


@fieldwise_init
struct HitBox(Copyable, Movable):
    var x: Float32
    var y: Float32
    var w: Float32
    var h: Float32
    var kind: Int
    var dev_idx: Int
    var sess_idx: Int
    var slider_x: Float32
    var slider_w: Float32

    def contains(self, px: Float32, py: Float32) -> Bool:
        return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h


struct ThemePalette(Copyable, Movable):
    """Graphite neutral ramp with one restrained phosphor-green signal accent."""

    var bg: UInt32
    var card: UInt32
    var raised: UInt32
    var raised_hover: UInt32
    var hairline: UInt32
    var top_highlight: UInt32
    var fg: UInt32
    var fg_dim: UInt32
    var fg_muted: UInt32
    var track: UInt32
    var detent: UInt32
    var fader_master: UInt32
    var fader_app: UInt32
    var accent: UInt32
    var danger: UInt32
    var peak_low: UInt32
    var peak_high: UInt32
    var peak_hold: UInt32
    var input_bg: UInt32
    var row_hover: UInt32
    var keycap_bg: UInt32

    def __init__(out self, dark: Bool, backdrop_mode: Int32, accent_argb: UInt32):
        _ = accent_argb  # Chrome stays calm graphite; phosphor green carries signal & default state
        if dark:
            var bg_alpha: UInt32 = 0xFF000000 if backdrop_mode == BACKDROP_SOLID else 0xD2000000
            self.bg = bg_alpha | 0x00141415
            self.card = UInt32(0xC819191B) if backdrop_mode != BACKDROP_SOLID else UInt32(0xFF19191B)
            self.raised = UInt32(0xFF232325)
            self.raised_hover = UInt32(0xFF2C2C30)
            self.hairline = UInt32(0x14EDEDED)        # ~8% hairline
            self.top_highlight = UInt32(0x22FFFFFF)   # quiet top-edge bevel on active control
            self.fg = UInt32(0xFFEDEDED)
            self.fg_dim = UInt32(0xFFA1A1A6)
            self.fg_muted = UInt32(0xFF7D7D84)
            self.track = UInt32(0xFF2D2D31)
            self.detent = UInt32(0x24EDEDED)
            self.fader_master = UInt32(0xFFEDEDED)
            self.fader_app = UInt32(0xFFB5B5BC)
            self.accent = UInt32(0xFF4CC38A)
            self.danger = UInt32(0xFFE5484D)
            self.peak_low = UInt32(0xFF4CC38A)
            self.peak_high = UInt32(0xFFD9A036)
            self.peak_hold = UInt32(0xFFEDEDED)
            self.input_bg = UInt32(0xFF101012)
            self.row_hover = UInt32(0xFF212124)
            self.keycap_bg = UInt32(0xFF1F1F22)
        else:
            var bg_alpha: UInt32 = 0xFF000000 if backdrop_mode == BACKDROP_SOLID else 0xDA000000
            self.bg = bg_alpha | 0x00F6F6F7
            self.card = UInt32(0xD8FFFFFF) if backdrop_mode != BACKDROP_SOLID else UInt32(0xFFFFFFFF)
            self.raised = UInt32(0xFFEEEEF0)
            self.raised_hover = UInt32(0xFFE4E4E7)
            self.hairline = UInt32(0x14171717)
            self.top_highlight = UInt32(0x18171717)
            self.fg = UInt32(0xFF171717)
            self.fg_dim = UInt32(0xFF525252)
            self.fg_muted = UInt32(0xFF737373)
            self.track = UInt32(0xFFE1E1E5)
            self.detent = UInt32(0x1F171717)
            self.fader_master = UInt32(0xFF171717)
            self.fader_app = UInt32(0xFF4B4B52)
            self.accent = UInt32(0xFF16A34A)
            self.danger = UInt32(0xFFDC2626)
            self.peak_low = UInt32(0xFF16A34A)
            self.peak_high = UInt32(0xFFB47B14)
            self.peak_hold = UInt32(0xFF171717)
            self.input_bg = UInt32(0xFFFFFFFF)
            self.row_hover = UInt32(0xFFF2F2F4)
            self.keycap_bg = UInt32(0xFFF1F1F3)


struct DrawList(Copyable, Movable):
    var cmds: List[EtmDrawCmd]
    var pool: List[UInt8]
    var hits: List[HitBox]
    var width: Int
    var height: Int
    var max_scroll: Float32
    var max_scroll_x: Float32

    def __init__(out self):
        self.cmds = List[EtmDrawCmd]()
        self.pool = List[UInt8]()
        self.hits = List[HitBox]()
        self.width = FLYOUT_W
        self.height = 360
        self.max_scroll = 0.0
        self.max_scroll_x = 0.0

    def clear(mut self):
        self.cmds.clear()
        self.pool.clear()
        self.hits.clear()

    def push_str(mut self, s: String) -> Tuple[Int32, Int32]:
        var off = Int32(len(self.pool))
        var b = s.as_bytes()
        for i in range(len(b)):
            self.pool.append(b[i])
        return (off, Int32(len(b)))

    def cmd_clear(mut self, color: UInt32):
        self.cmds.append(EtmDrawCmd(ETM_CMD_CLEAR, 0, 0, 0, 0, 0, 0, 0, color, 0, 0, 0, 0, 0))

    def cmd_rr(
        mut self,
        x: Float32,
        y: Float32,
        w: Float32,
        h: Float32,
        r: Float32,
        fill: UInt32,
        stroke: UInt32 = 0,
        stroke_w: Float32 = 0.0,
    ):
        self.cmds.append(EtmDrawCmd(ETM_CMD_ROUND_RECT, 0, x, y, w, h, r, stroke_w, fill, stroke, 0, 0, 0, 0))

    def cmd_grad_rr(
        mut self,
        x: Float32,
        y: Float32,
        w: Float32,
        h: Float32,
        r: Float32,
        c1: UInt32,
        c2: UInt32,
    ):
        self.cmds.append(EtmDrawCmd(ETM_CMD_GRAD_RECT, 0, x, y, w, h, r, 0, c1, c2, 0, 0, 0, 0))

    def cmd_circle(
        mut self,
        cx: Float32,
        cy: Float32,
        r: Float32,
        fill: UInt32,
        stroke: UInt32 = 0,
        stroke_w: Float32 = 0.0,
    ):
        self.cmds.append(EtmDrawCmd(ETM_CMD_CIRCLE, 0, cx, cy, r, 0, 0, stroke_w, fill, stroke, 0, 0, 0, 0))

    def cmd_line(mut self, x1: Float32, y1: Float32, x2: Float32, y2: Float32, color: UInt32, w: Float32 = 1.0):
        self.cmds.append(EtmDrawCmd(ETM_CMD_LINE, 0, x1, y1, x2, y2, 0, w, color, 0, 0, 0, 0, 0))

    def cmd_text(
        mut self,
        text: String,
        x: Float32,
        y: Float32,
        w: Float32,
        h: Float32,
        size: Float32,
        color: UInt32,
        flags: Int32 = 0,
    ):
        var off, ln = self.push_str(text)
        self.cmds.append(EtmDrawCmd(ETM_CMD_TEXT, flags, x, y, w, h, 0, 0, color, 0, size, off, ln, 0))

    def cmd_icon(
        mut self,
        x: Float32,
        y: Float32,
        sz: Float32,
        pid: UInt32,
        is_sys: Bool,
        icon_key: String,
        fallback_color: UInt32,
    ):
        var off, ln = self.push_str(icon_key)
        self.cmds.append(
            EtmDrawCmd(
                ETM_CMD_APP_ICON,
                Int32(1) if is_sys else Int32(0),
                x,
                y,
                sz,
                sz,
                0,
                0,
                fallback_color,
                0,
                0,
                off,
                ln,
                pid,
            )
        )

    def cmd_clip_push(mut self, x: Float32, y: Float32, w: Float32, h: Float32):
        self.cmds.append(EtmDrawCmd(ETM_CMD_CLIP_PUSH, 0, x, y, w, h, 0, 0, 0, 0, 0, 0, 0, 0))

    def cmd_clip_pop(mut self):
        self.cmds.append(EtmDrawCmd(ETM_CMD_CLIP_POP, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    def add_hit(
        mut self,
        x: Float32,
        y: Float32,
        w: Float32,
        h: Float32,
        kind: Int,
        dev_idx: Int = -1,
        sess_idx: Int = -1,
        slider_x: Float32 = 0.0,
        slider_w: Float32 = 0.0,
    ):
        self.hits.append(HitBox(x, y, w, h, kind, dev_idx, sess_idx, slider_x, slider_w))


struct FlyoutUIState(Copyable, Movable):
    var search_text: String
    var search_focused: Bool
    var scroll_y: Float32
    var mixer_mode: Bool
    var mixer_scroll_x: Float32
    var hover_x: Float32
    var hover_y: Float32
    var drag_kind: Int
    var drag_dev_idx: Int
    var drag_sess_idx: Int
    var drag_slider_x: Float32
    var drag_slider_w: Float32
    var expanded_ch_key: String
    var focus_idx: Int

    def __init__(out self):
        self.search_text = String("")
        self.search_focused = False
        self.scroll_y = 0.0
        self.mixer_mode = False
        self.mixer_scroll_x = 0.0
        self.hover_x = -1.0
        self.hover_y = -1.0
        self.drag_kind = HIT_NONE
        self.drag_dev_idx = -1
        self.drag_sess_idx = -1
        self.drag_slider_x = 0.0
        self.drag_slider_w = 100.0
        self.expanded_ch_key = String("")
        self.focus_idx = -1


def _speaker_glyph(flow: Int32, muted: Bool, vol_pct: Int) -> String:
    if muted:
        return String("\uE74F")
    if flow == FLOW_CAPTURE:
        return String("\uE720")
    if vol_pct <= 0:
        return String("\uE992")
    if vol_pct <= 33:
        return String("\uE993")
    if vol_pct <= 66:
        return String("\uE994")
    return String("\uE995")


def _draw_fader(
    mut dl: DrawList,
    pal: ThemePalette,
    sx: Float32,
    sy: Float32,
    sw: Float32,
    display_vol: Float32,
    muted: Bool,
    is_master: Bool,
    hovered: Bool,
    dragging: Bool,
    show_peaks: Bool,
    peak_l: Float32,
    peak_r: Float32,
    hold_l: Float32,
    hold_r: Float32,
):
    """Studio fader track with engraved 25/50/75% detents and calibrated L/R signal meter."""
    var fv = clamp01(display_vol)
    var track_h: Float32 = 4.0
    var fill_c = pal.fg_muted if muted else (pal.fader_master if is_master else pal.fader_app)

    # Engraved 25 / 50 / 75% scale detents just above the track
    dl.cmd_line(sx + sw * 0.25, sy - 3.0, sx + sw * 0.25, sy - 1.0, pal.detent, 1.0)
    dl.cmd_line(sx + sw * 0.50, sy - 4.0, sx + sw * 0.50, sy - 1.0, pal.detent, 1.0)
    dl.cmd_line(sx + sw * 0.75, sy - 3.0, sx + sw * 0.75, sy - 1.0, pal.detent, 1.0)

    # Track & active fill
    dl.cmd_rr(sx, sy, sw, track_h, 2.0, pal.track)
    if fv > 0.002:
        dl.cmd_rr(sx, sy, sw * fv, track_h, 2.0, fill_c)

    # Tactile flat-ring fader cap
    var tx = sx + sw * fv
    var ty = sy + 2.0
    var tr: Float32 = Float32(7.0) if dragging else (Float32(6.0) if hovered else Float32(5.0))
    dl.cmd_circle(tx, ty, tr, pal.fg if (hovered or dragging) else fill_c, pal.card, 1.5)

    # Dual stereo L/R signal meters (phosphor green -> amber near clip, crisp peak-hold tick)
    if show_peaks:
        var my = sy + 8.0
        var mh: Float32 = 2.0
        dl.cmd_rr(sx, my, sw, mh, 1.0, pal.track)
        dl.cmd_rr(sx, my + 4.0, sw, mh, 1.0, pal.track)

        var pl = clamp01(peak_l)
        var pr = clamp01(peak_r)
        if pl > 0.004:
            dl.cmd_grad_rr(sx, my, sw * pl, mh, 1.0, pal.peak_low, pal.danger if pl > 0.90 else (pal.peak_high if pl > 0.70 else pal.peak_low))
        if pr > 0.004:
            dl.cmd_grad_rr(sx, my + 4.0, sw * pr, mh, 1.0, pal.peak_low, pal.danger if pr > 0.90 else (pal.peak_high if pr > 0.70 else pal.peak_low))

        var hl = clamp01(hold_l)
        var hr = clamp01(hold_r)
        if hl > 0.02:
            dl.cmd_rr(sx + sw * hl - 1.0, my, 2.0, mh, 0.5, pal.peak_hold)
        if hr > 0.02:
            dl.cmd_rr(sx + sw * hr - 1.0, my + 4.0, 2.0, mh, 0.5, pal.peak_hold)


def _visible_device_indices(model: AudioStateModel, flow: Int32, expanded: Bool) -> List[Int]:
    var out = List[Int]()
    if not expanded:
        var def_idx = model.default_device_index(flow)
        if def_idx >= 0:
            out.append(def_idx)
        return out^
    for i in range(len(model.devices)):
        if model.devices[i].flow == flow:
            out.append(i)
    return out^


def build_flyout_scene(
    mut dl: DrawList,
    model: AudioStateModel,
    cfg: AppConfig,
    mut ui: FlyoutUIState,
    dark: Bool,
    is_ru: Bool,
    accent_argb: UInt32,
):
    if ui.mixer_mode:
        _build_unified_mixer_scene(dl, model, cfg, ui, dark, is_ru, accent_argb)
        return
    dl.clear()
    dl.width = FLYOUT_W
    dl.max_scroll_x = 0.0
    var pal = ThemePalette(dark, cfg.backdrop_mode, accent_argb)
    var W = Float32(FLYOUT_W)
    var flow = FLOW_CAPTURE if cfg.active_tab == 1 else FLOW_RENDER
    var q_lower = ascii_lower_utf8(ui.search_text)

    var vis_devs = _visible_device_indices(model, flow, cfg.is_expanded)
    var total_flow_devs = model.count_devices(flow)
    var play_cnt = model.count_devices(FLOW_RENDER)
    var rec_cnt = model.count_devices(FLOW_CAPTURE)

    # First pass: exact 4px-grid body height
    var content_h: Float32 = 0.0
    if len(vis_devs) == 0:
        content_h = 96.0
    else:
        for vdi in range(len(vis_devs)):
            var di = vis_devs[vdi]
            var dkey = String("dev:") + model.devices[di].id
            var dev_ch_open = (ui.expanded_ch_key == dkey) and model.devices[di].channel_count >= 2
            content_h += 72.0
            if dev_ch_open:
                content_h += 48.0

            var shown_apps = 0
            for si in range(len(model.devices[di].sessions)):
                if session_matches_query(model.devices[di].sessions[si], q_lower, cfg.show_hidden):
                    shown_apps += 1
                    content_h += 52.0
                    var skey = model.devices[di].id + "|" + model.devices[di].sessions[si].group_key
                    if ui.expanded_ch_key == skey and model.devices[di].sessions[si].channel_count >= 2:
                        content_h += 48.0
            if shown_apps == 0:
                content_h += 40.0
            content_h += 12.0  # gap between device cards

    var header_h: Float32 = 56.0
    var search_h: Float32 = 44.0
    var footer_h: Float32 = 48.0
    var max_body_h: Float32 = 480.0
    var body_h = content_h
    if body_h < 96.0:
        body_h = 96.0
    if body_h > max_body_h:
        body_h = max_body_h

    var total_h = Int(header_h + search_h + body_h + footer_h)
    dl.height = total_h
    dl.max_scroll = content_h - body_h
    if dl.max_scroll < 0.0:
        dl.max_scroll = 0.0
    if ui.scroll_y > dl.max_scroll:
        ui.scroll_y = dl.max_scroll
    if ui.scroll_y < 0.0:
        ui.scroll_y = 0.0

    # Background + quiet outer hairline
    dl.cmd_clear(pal.bg)
    dl.cmd_rr(0.5, 0.5, W - 1.0, Float32(total_h) - 1.0, 12.0, UInt32(0), pal.hairline, 1.0)

    # ===== Header (56px, 4px grid) =====
    var tab_play_w: Float32 = Float32(136.0) if is_ru else Float32(108.0)
    var tab_rec_w: Float32 = Float32(104.0)
    var tabs_x: Float32 = 16.0
    var tabs_y: Float32 = 16.0
    var tabs_h: Float32 = 32.0
    dl.cmd_rr(tabs_x, tabs_y, tab_play_w + tab_rec_w + 8.0, tabs_h, 8.0, pal.input_bg, pal.hairline, 1.0)

    var p_sel = flow == FLOW_RENDER
    var p_lbl = s_playback(is_ru)
    if play_cnt > 1:
        p_lbl += " " + String(play_cnt)
    var p_hov = ui.hover_x >= tabs_x + 4 and ui.hover_x <= tabs_x + tab_play_w + 4 and ui.hover_y >= tabs_y and ui.hover_y <= tabs_y + tabs_h
    if p_sel:
        dl.cmd_rr(tabs_x + 4.0, tabs_y + 4.0, tab_play_w, 24.0, 4.0, pal.raised_hover if dark else pal.card, pal.top_highlight, 1.0)
    elif p_hov:
        dl.cmd_rr(tabs_x + 4.0, tabs_y + 4.0, tab_play_w, 24.0, 4.0, pal.raised)
    dl.cmd_text(p_lbl, tabs_x + 4.0, tabs_y + 4.0, tab_play_w, 24.0, 12.0, pal.fg if p_sel else pal.fg_dim, ETM_TXT_CENTER | ETM_TXT_VCENTER | (ETM_TXT_SEMIBOLD if p_sel else 0))
    dl.add_hit(tabs_x + 4.0, tabs_y, tab_play_w, tabs_h, HIT_TAB_PLAYBACK)

    var r_x = tabs_x + tab_play_w + 4.0
    var r_sel = flow == FLOW_CAPTURE
    var r_lbl = s_recording(is_ru)
    if rec_cnt > 1:
        r_lbl += " " + String(rec_cnt)
    var r_hov = ui.hover_x >= r_x and ui.hover_x <= r_x + tab_rec_w and ui.hover_y >= tabs_y and ui.hover_y <= tabs_y + tabs_h
    if r_sel:
        dl.cmd_rr(r_x, tabs_y + 4.0, tab_rec_w, 24.0, 4.0, pal.raised_hover if dark else pal.card, pal.top_highlight, 1.0)
    elif r_hov:
        dl.cmd_rr(r_x, tabs_y + 4.0, tab_rec_w, 24.0, 4.0, pal.raised)
    dl.cmd_text(r_lbl, r_x, tabs_y + 4.0, tab_rec_w, 24.0, 12.0, pal.fg if r_sel else pal.fg_dim, ETM_TXT_CENTER | ETM_TXT_VCENTER | (ETM_TXT_SEMIBOLD if r_sel else 0))
    dl.add_hit(r_x, tabs_y, tab_rec_w, tabs_h, HIT_TAB_RECORDING)

    # Expand button (32x32, right margin 16)
    var ex_x = W - 48.0
    var ex_hov = ui.hover_x >= ex_x and ui.hover_x <= ex_x + 32.0 and ui.hover_y >= tabs_y and ui.hover_y <= tabs_y + tabs_h
    dl.cmd_rr(ex_x, tabs_y, 32.0, tabs_h, 8.0, pal.raised_hover if ex_hov else pal.raised, pal.hairline, 1.0)
    dl.cmd_text(String("\uE70E") if cfg.is_expanded else String("\uE70D"), ex_x, tabs_y, 32.0, tabs_h, 12.0, pal.fg_dim, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.add_hit(ex_x, tabs_y, 32.0, tabs_h, HIT_EXPAND_BTN)

    # Volume curve chip (48x32, sentence case mono)
    var cv_x = ex_x - 56.0
    var cv_hov = ui.hover_x >= cv_x and ui.hover_x <= cv_x + 48.0 and ui.hover_y >= tabs_y and ui.hover_y <= tabs_y + tabs_h
    dl.cmd_rr(cv_x, tabs_y, 48.0, tabs_h, 8.0, pal.raised_hover if cv_hov else pal.raised, pal.hairline, 1.0)
    dl.cmd_text(s_curve_label(cfg.volume_curve, is_ru), cv_x, tabs_y, 48.0, tabs_h, 11.0, pal.fg_dim, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.add_hit(cv_x, tabs_y, 48.0, tabs_h, HIT_CURVE_CHIP)

    # ===== Search bar (32px tall + 12px gap) =====
    var sb_x: Float32 = 16.0
    var sb_y = header_h
    var sb_w = W - 32.0
    var sb_h: Float32 = 32.0
    dl.cmd_rr(sb_x, sb_y, sb_w, sb_h, 8.0, pal.input_bg, pal.fg_dim if ui.search_focused else pal.hairline, 1.0)
    dl.cmd_text(String("\uE721"), sb_x + 8.0, sb_y, 20.0, sb_h, 12.0, pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    if ui.search_text.byte_length() > 0:
        dl.cmd_text(ui.search_text, sb_x + 32.0, sb_y, sb_w - 64.0, sb_h, 12.0, pal.fg, ETM_TXT_VCENTER | ETM_TXT_ELLIPSIS)
        dl.cmd_text(String("\uE711"), sb_x + sb_w - 28.0, sb_y, 24.0, sb_h, 11.0, pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
        dl.add_hit(sb_x + sb_w - 32.0, sb_y, 32.0, sb_h, HIT_SEARCH_CLEAR)
    else:
        dl.cmd_text(s_search_placeholder(is_ru), sb_x + 32.0, sb_y, sb_w - 92.0, sb_h, 12.0, pal.fg_muted, ETM_TXT_VCENTER)
        # Signature keycap shortcut (4px radius, Cascadia Mono)
        dl.cmd_rr(sb_x + sb_w - 56.0, sb_y + 6.0, 48.0, 20.0, 4.0, pal.keycap_bg, pal.hairline, 1.0)
        dl.cmd_text(String("Ctrl+F"), sb_x + sb_w - 56.0, sb_y + 6.0, 48.0, 20.0, 10.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.add_hit(sb_x, sb_y, sb_w - (Float32(32.0) if ui.search_text.byte_length() > 0 else Float32(0.0)), sb_h, HIT_SEARCH_BOX)

    # ===== Scrollable Device & App Cards =====
    var body_top = header_h + search_h
    dl.cmd_clip_push(0.0, body_top, W, body_h)
    var y = body_top - ui.scroll_y

    if len(vis_devs) == 0:
        dl.cmd_text(String("\uE74F"), 0.0, y + 16.0, W, 28.0, 20.0, pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
        dl.cmd_text(s_no_devices(is_ru), 24.0, y + 48.0, W - 48.0, 24.0, 13.0, pal.fg_dim, ETM_TXT_CENTER | ETM_TXT_VCENTER)
    else:
        for vdi in range(len(vis_devs)):
            var di = vis_devs[vdi]
            var dev = model.devices[di].copy()
            var card_x: Float32 = 16.0
            var card_w = W - 32.0
            var dkey = String("dev:") + dev.id
            var dev_ch_open = (ui.expanded_ch_key == dkey) and dev.channel_count >= 2

            var app_indices = List[Int]()
            var card_h: Float32 = Float32(72.0) + (Float32(48.0) if dev_ch_open else Float32(0.0))
            for si in range(len(dev.sessions)):
                if session_matches_query(dev.sessions[si], q_lower, cfg.show_hidden):
                    app_indices.append(si)
                    card_h += 52.0
                    var skey = dev.id + "|" + dev.sessions[si].group_key
                    if ui.expanded_ch_key == skey and dev.sessions[si].channel_count >= 2:
                        card_h += 48.0
            if len(app_indices) == 0:
                card_h += 40.0

            dl.cmd_rr(card_x, y, card_w, card_h, 12.0, pal.card, pal.hairline, 1.0)

            var d_disp = linear_to_display(dev.volume_lin, cfg.volume_curve)
            var d_pct = to_volume_pct(d_disp)
            var d_drag = ui.drag_kind == HIT_DEV_SLIDER and ui.drag_dev_idx == di
            var sx = card_x + 48.0
            var sw = card_w - 116.0
            var d_hov_slider = ui.hover_x >= sx - 8 and ui.hover_x <= sx + sw + 8 and ui.hover_y >= y + 28 and ui.hover_y <= y + 64 and ui.hover_y >= body_top and ui.hover_y <= body_top + body_h

            # Default status dot + click star button
            var star_x = card_x + card_w - 32.0
            if total_flow_devs > 1:
                if dev.is_default_media:
                    dl.cmd_circle(star_x + 10.0, y + 18.0, 3.5, pal.accent)
                else:
                    dl.cmd_text(String("\uE734"), star_x, y + 8.0, 20.0, 20.0, 12.0, pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                dl.add_hit(star_x - 4.0, y + 4.0, 28.0, 28.0, HIT_DEV_STAR, di, -1)

            # Device title (aligned on x = card_x + 16)
            dl.cmd_text(dev.name, card_x + 16.0, y + 8.0, card_w - (Float32(52.0) if total_flow_devs > 1 else Float32(32.0)), 20.0, 13.0, pal.fg, ETM_TXT_SEMIBOLD | ETM_TXT_ELLIPSIS | ETM_TXT_VCENTER)
            dl.add_hit(card_x + 12.0, y + 4.0, card_w - 48.0, 24.0, HIT_DEV_HEADER, di, -1)

            # Mute button (32x32, icon column card_x + 12)
            var m_hov = ui.hover_x >= card_x + 12 and ui.hover_x <= card_x + 44 and ui.hover_y >= y + 32 and ui.hover_y <= y + 64 and ui.hover_y >= body_top and ui.hover_y <= body_top + body_h
            if m_hov:
                dl.cmd_rr(card_x + 12.0, y + 32.0, 32.0, 32.0, 8.0, pal.raised_hover)
            dl.cmd_text(_speaker_glyph(dev.flow, dev.is_muted, d_pct), card_x + 12.0, y + 32.0, 32.0, 32.0, 16.0, pal.danger if dev.is_muted else pal.fg_dim, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
            dl.add_hit(card_x + 8.0, y + 28.0, 36.0, 36.0, HIT_DEV_MUTE, di, -1)

            # Master precision fader
            _draw_fader(
                dl, pal, sx, y + 42.0, sw, d_disp, dev.is_muted, True, d_hov_slider, d_drag,
                cfg.show_peak_meters, dev.peak_l, dev.peak_r, dev.hold_l, dev.hold_r
            )
            dl.add_hit(sx - 6.0, y + 28.0, sw + 12.0, 36.0, HIT_DEV_SLIDER, di, -1, sx, sw)

            # Monospace tabular readout (0-100 default, or dB per settings)
            var dev_show_db = (cfg.readout_mode == 2) or (cfg.readout_mode == 1 and (d_drag or d_hov_slider))
            var readout = format_db(dev.volume_lin, dev.is_muted) if dev_show_db else String(d_pct)
            dl.cmd_text(readout, card_x + card_w - 64.0, y + 32.0, 52.0, 28.0, Float32(11.0) if dev_show_db else Float32(16.0), pal.danger if dev.is_muted else pal.fg, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)

            var row_y = y + 68.0

            # Optional expanded L/R balance
            if dev_ch_open:
                var csx = card_x + 48.0
                var csw = card_w - 112.0
                dl.cmd_text("L", card_x + 20.0, row_y + 4.0, 20.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                _draw_fader(dl, pal, csx, row_y + 10.0, csw, linear_to_display(dev.ch_vol[0], cfg.volume_curve), dev.is_muted, False, False, ui.drag_kind == HIT_DEV_CH_L and ui.drag_dev_idx == di, False, 0, 0, 0, 0)
                dl.add_hit(csx - 4.0, row_y, csw + 8.0, 24.0, HIT_DEV_CH_L, di, -1, csx, csw)
                dl.cmd_text(String(to_volume_pct(linear_to_display(dev.ch_vol[0], cfg.volume_curve))), card_x + card_w - 52.0, row_y + 4.0, 40.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)

                dl.cmd_text("R", card_x + 20.0, row_y + 28.0, 20.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                _draw_fader(dl, pal, csx, row_y + 34.0, csw, linear_to_display(dev.ch_vol[1], cfg.volume_curve), dev.is_muted, False, False, ui.drag_kind == HIT_DEV_CH_R and ui.drag_dev_idx == di, False, 0, 0, 0, 0)
                dl.add_hit(csx - 4.0, row_y + 24.0, csw + 8.0, 24.0, HIT_DEV_CH_R, di, -1, csx, csw)
                dl.cmd_text(String(to_volume_pct(linear_to_display(dev.ch_vol[1], cfg.volume_curve))), card_x + card_w - 52.0, row_y + 28.0, 40.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)
                row_y += 48.0

            dl.cmd_line(card_x + 12.0, row_y, card_x + card_w - 12.0, row_y, pal.hairline, 1.0)
            row_y += 4.0

            if len(app_indices) == 0:
                var empty_txt = s_no_search_matches(is_ru) if q_lower.byte_length() > 0 else s_no_apps(is_ru)
                dl.cmd_text(empty_txt, card_x + 16.0, row_y + 4.0, card_w - 32.0, 28.0, 12.0, pal.fg_muted, ETM_TXT_CENTER | ETM_TXT_VCENTER)
                row_y += 36.0
            else:
                for ai in range(len(app_indices)):
                    var si = app_indices[ai]
                    var s = dev.sessions[si].copy()
                    var a_disp = linear_to_display(s.volume_lin, cfg.volume_curve)
                    var a_pct = to_volume_pct(a_disp)
                    var a_drag = ui.drag_kind == HIT_APP_SLIDER and ui.drag_dev_idx == di and ui.drag_sess_idx == si
                    var row_hov = ui.hover_x >= card_x + 4 and ui.hover_x <= card_x + card_w - 4 and ui.hover_y >= row_y and ui.hover_y <= row_y + 52 and ui.hover_y >= body_top and ui.hover_y <= body_top + body_h
                    if row_hov:
                        dl.cmd_rr(card_x + 4.0, row_y + 2.0, card_w - 8.0, 48.0, 8.0, pal.row_hover)

                    # App icon (aligned on icon column card_x + 16, 24x24)
                    var ix = card_x + 16.0
                    var iy = row_y + 14.0
                    dl.cmd_icon(ix, iy, 24.0, s.pid, s.is_system_sounds, s.app_id if s.app_id.byte_length() > 0 else s.exe_name, pal.danger if s.is_muted else pal.fg_dim)
                    if s.is_muted:
                        dl.cmd_circle(ix + 21.0, iy + 21.0, 6.0, pal.danger, pal.card, 1.0)
                        dl.cmd_text(String("\uE74F"), ix + 15.0, iy + 15.0, 12.0, 12.0, 7.0, UInt32(0xFFFFFFFF), ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                    dl.add_hit(ix - 4.0, row_y + 4.0, 32.0, 44.0, HIT_APP_MUTE, di, si)

                    # Title + pin glyph in its own slot (no inline Unicode star!)
                    var tx = card_x + 48.0
                    var right_reserve: Float32 = 88.0 if total_flow_devs > 1 else 64.0
                    var label_x = tx
                    if s.is_pinned:
                        dl.cmd_text(String("\uE718"), tx, row_y + 6.0, 14.0, 16.0, 10.0, pal.accent, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                        label_x = tx + 16.0
                    var name_str = s.display_name
                    if s.is_hidden:
                        var suf = String(" · hidden" if not is_ru else " · скрыт")
                        name_str = name_str.copy() + suf
                    dl.cmd_text(name_str, label_x, row_y + 4.0, card_w - (label_x - card_x) - right_reserve, 20.0, 12.0, pal.fg if s.is_active else pal.fg_dim, ETM_TXT_ELLIPSIS | ETM_TXT_VCENTER | (ETM_TXT_SEMIBOLD if s.is_active else 0))

                    # Subtle route button
                    if total_flow_devs > 1:
                        var rtx = card_x + card_w - 84.0
                        var rt_hov = ui.hover_x >= rtx and ui.hover_x <= rtx + 24 and ui.hover_y >= row_y + 4 and ui.hover_y <= row_y + 24 and ui.hover_y >= body_top and ui.hover_y <= body_top + body_h
                        if rt_hov:
                            dl.cmd_rr(rtx, row_y + 4.0, 24.0, 20.0, 4.0, pal.raised_hover)
                        dl.cmd_text(String("\uE8AB"), rtx, row_y + 4.0, 24.0, 20.0, 11.0, pal.accent if s.persisted_dev_id.byte_length() > 0 else pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                        dl.add_hit(rtx, row_y + 2.0, 24.0, 24.0, HIT_APP_ROUTE, di, si)

                    # App precision fader
                    var asx = tx
                    var asw = card_w - 116.0
                    var a_hov_sl = ui.hover_x >= asx - 6 and ui.hover_x <= asx + asw + 6 and ui.hover_y >= row_y + 24 and ui.hover_y <= row_y + 52 and ui.hover_y >= body_top and ui.hover_y <= body_top + body_h
                    _draw_fader(
                        dl, pal, asx, row_y + 30.0, asw, a_disp, s.is_muted, False, a_hov_sl, a_drag,
                        cfg.show_peak_meters, s.peak_l, s.peak_r, s.hold_l, s.hold_r
                    )
                    dl.add_hit(asx - 6.0, row_y + 24.0, asw + 12.0, 28.0, HIT_APP_SLIDER, di, si, asx, asw)
                    dl.add_hit(card_x + 4.0, row_y, card_w - 8.0, 52.0, HIT_APP_ROW, di, si)

                    # Tabular mono readout (0-100 default, or dB per settings)
                    var app_show_db = (cfg.readout_mode == 2) or (cfg.readout_mode == 1 and (a_drag or a_hov_sl))
                    var a_readout = format_db(s.volume_lin, s.is_muted) if app_show_db else String(a_pct)
                    dl.cmd_text(a_readout, card_x + card_w - 64.0, row_y + 20.0, 52.0, 24.0, Float32(11.0) if app_show_db else Float32(12.0), pal.danger if s.is_muted else (pal.fg if (a_drag or a_hov_sl) else pal.fg_dim), ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)

                    row_y += 52.0

                    # Expandable L/R balance
                    var skey = dev.id + "|" + s.group_key
                    if ui.expanded_ch_key == skey and s.channel_count >= 2:
                        var csx = card_x + 48.0
                        var csw = card_w - 112.0
                        dl.cmd_text("L", card_x + 20.0, row_y + 4.0, 20.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                        _draw_fader(dl, pal, csx, row_y + 10.0, csw, linear_to_display(s.ch_vol[0], cfg.volume_curve), s.is_muted, False, False, ui.drag_kind == HIT_APP_CH_L and ui.drag_dev_idx == di and ui.drag_sess_idx == si, False, 0, 0, 0, 0)
                        dl.add_hit(csx - 4.0, row_y, csw + 8.0, 24.0, HIT_APP_CH_L, di, si, csx, csw)
                        dl.cmd_text(String(to_volume_pct(linear_to_display(s.ch_vol[0], cfg.volume_curve))), card_x + card_w - 52.0, row_y + 4.0, 40.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)

                        dl.cmd_text("R", card_x + 20.0, row_y + 28.0, 20.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                        _draw_fader(dl, pal, csx, row_y + 34.0, csw, linear_to_display(s.ch_vol[1], cfg.volume_curve), s.is_muted, False, False, ui.drag_kind == HIT_APP_CH_R and ui.drag_dev_idx == di and ui.drag_sess_idx == si, False, 0, 0, 0, 0)
                        dl.add_hit(csx - 4.0, row_y + 24.0, csw + 8.0, 24.0, HIT_APP_CH_R, di, si, csx, csw)
                        dl.cmd_text(String(to_volume_pct(linear_to_display(s.ch_vol[1], cfg.volume_curve))), card_x + card_w - 52.0, row_y + 28.0, 40.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)
                        row_y += 48.0

            y += card_h + 12.0

    # Quiet thin scrollbar thumb
    if dl.max_scroll > 1.0:
        var sb_track_h = body_h - 8.0
        var thumb_h = sb_track_h * (body_h / content_h)
        if thumb_h < 24.0:
            thumb_h = 24.0
        var thumb_y = body_top + 4.0 + (sb_track_h - thumb_h) * (ui.scroll_y / dl.max_scroll)
        dl.cmd_rr(W - 8.0, thumb_y, 4.0, thumb_h, 2.0, pal.fg_muted)

    dl.cmd_clip_pop()

    # ===== Footer (48px, quiet secondary chrome) =====
    var fy = Float32(total_h) - footer_h
    dl.cmd_line(16.0, fy, W - 16.0, fy, pal.hairline, 1.0)
    _draw_footer_btn(dl, pal, ui, fy, 16.0, 96.0, String("\uE9E9"), s_mixer(is_ru), HIT_BTN_MIXER)
    _draw_footer_btn(dl, pal, ui, fy, 116.0, 112.0, String("\uE713"), s_settings(is_ru), HIT_BTN_SETTINGS)
    _draw_footer_btn(dl, pal, ui, fy, W - 84.0, 32.0, String("\uE7F6"), String(""), HIT_BTN_SOUND_CPL)
    _draw_footer_btn(dl, pal, ui, fy, W - 48.0, 32.0, String("\uE7E8"), String(""), HIT_BTN_EXIT, True)


def _draw_footer_btn(
    mut dl2: DrawList,
    pal: ThemePalette,
    ui: FlyoutUIState,
    fy: Float32,
    x: Float32,
    w: Float32,
    glyph: String,
    label: String,
    hit_kind: Int,
    danger: Bool = False,
):
    var by = fy + 8.0
    var bh: Float32 = 32.0
    var hov = ui.hover_x >= x and ui.hover_x <= x + w and ui.hover_y >= by and ui.hover_y <= by + bh
    if hov:
        dl2.cmd_rr(x, by, w, bh, 8.0, pal.raised_hover)
    var col = pal.danger if (danger and hov) else (pal.fg if hov else pal.fg_dim)
    if label.byte_length() > 0:
        dl2.cmd_text(glyph, x + 8.0, by, 16.0, bh, 13.0, col, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
        dl2.cmd_text(label, x + 32.0, by, w - 36.0, bh, 12.0, col, ETM_TXT_VCENTER)
    else:
        dl2.cmd_text(glyph, x, by, w, bh, 13.0, col, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl2.add_hit(x, by, w, bh, hit_kind)


def _build_unified_mixer_scene(
    mut dl: DrawList,
    model: AudioStateModel,
    cfg: AppConfig,
    mut ui: FlyoutUIState,
    dark: Bool,
    is_ru: Bool,
    accent_argb: UInt32,
):
    """Unified tabbed mixer rendered inside the same Flyout window (compact width!)."""
    dl.clear()
    var pal = ThemePalette(dark, cfg.backdrop_mode, accent_argb)
    var flow = FLOW_CAPTURE if cfg.active_tab == 1 else FLOW_RENDER
    var play_cnt = model.count_devices(FLOW_RENDER)
    var rec_cnt = model.count_devices(FLOW_CAPTURE)

    # Filter columns strictly by active Playback / Recording tab
    var tab_devs = List[Int]()
    for i in range(len(model.devices)):
        if model.devices[i].flow == flow:
            tab_devs.append(i)
    var n_devs = len(tab_devs)

    var total_content_w: Float32 = MIXER_PAD * 2.0
    if n_devs > 0:
        total_content_w += Float32(n_devs) * MIXER_COL_W + Float32(n_devs - 1) * MIXER_COL_GAP
    else:
        total_content_w = Float32(560.0)

    var win_w = Int(total_content_w)
    if win_w < 580:
        win_w = 580
    if win_w > MIXER_MAX_W:
        win_w = MIXER_MAX_W
    var W = Float32(win_w)
    dl.width = win_w

    # Clamp horizontal scroll strictly so user can never fly into empty space
    dl.max_scroll_x = total_content_w - W
    if dl.max_scroll_x < 0.0:
        dl.max_scroll_x = 0.0
    if ui.mixer_scroll_x < 0.0:
        ui.mixer_scroll_x = 0.0
    if ui.mixer_scroll_x > dl.max_scroll_x:
        ui.mixer_scroll_x = dl.max_scroll_x

    # Measure tallest device column in the active tab for balanced adaptive height
    var max_col_h: Float32 = 160.0
    for td in range(n_devs):
        var di = tab_devs[td]
        var ch: Float32 = 80.0
        var shown = 0
        for si in range(len(model.devices[di].sessions)):
            if cfg.show_hidden or (not model.devices[di].sessions[si].is_hidden):
                shown += 1
                ch += 52.0
                var skey = model.devices[di].id + "|" + model.devices[di].sessions[si].group_key
                if ui.expanded_ch_key == skey and model.devices[di].sessions[si].channel_count >= 2:
                    ch += 48.0
        if shown == 0:
            ch += 44.0
        ch += 8.0
        if ch > max_col_h:
            max_col_h = ch

    var header_h: Float32 = 56.0
    var footer_h: Float32 = 24.0 if dl.max_scroll_x > 0.5 else 16.0
    var body_h = max_col_h
    if body_h < 180.0:
        body_h = 180.0
    if body_h > 448.0:
        body_h = 448.0
    var total_h = Int(header_h + body_h + footer_h)
    dl.height = total_h
    dl.max_scroll = max_col_h - body_h
    if dl.max_scroll < 0.0:
        dl.max_scroll = 0.0
    if ui.scroll_y < 0.0:
        ui.scroll_y = 0.0
    if ui.scroll_y > dl.max_scroll:
        ui.scroll_y = dl.max_scroll

    # Background + quiet outer hairline
    dl.cmd_clear(pal.bg)
    dl.cmd_rr(0.5, 0.5, W - 1.0, Float32(total_h) - 1.0, 12.0, UInt32(0), pal.hairline, 1.0)

    # ===== Top bar (56px, exact 4px grid): Back + Playback/Recording tabs + Curve/Settings/Exit =====
    var bx: Float32 = 16.0
    var by: Float32 = 12.0
    var bh: Float32 = 32.0
    var bw: Float32 = 88.0
    var b_hov = ui.hover_x >= bx and ui.hover_x <= bx + bw and ui.hover_y >= by and ui.hover_y <= by + bh
    dl.cmd_rr(bx, by, bw, bh, 8.0, pal.raised_hover if b_hov else pal.raised, pal.hairline, 1.0)
    dl.cmd_text(String("\uE72B"), bx + 8.0, by, 16.0, bh, 12.0, pal.fg, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.cmd_text(s_back(is_ru), bx + 28.0, by, bw - 36.0, bh, 12.0, pal.fg, ETM_TXT_VCENTER | ETM_TXT_SEMIBOLD)
    dl.add_hit(bx, by, bw, bh, HIT_MIXER_BACK)

    # Segmented Playback / Recording tabs
    var tabs_x = bx + bw + 12.0
    var tab_play_w: Float32 = Float32(132.0) if is_ru else Float32(104.0)
    var tab_rec_w: Float32 = Float32(104.0)
    dl.cmd_rr(tabs_x, by, tab_play_w + tab_rec_w + 8.0, bh, 8.0, pal.input_bg, pal.hairline, 1.0)

    var p_sel = flow == FLOW_RENDER
    var p_lbl = s_playback(is_ru)
    if play_cnt > 1:
        p_lbl += " " + String(play_cnt)
    var p_hov = ui.hover_x >= tabs_x + 4 and ui.hover_x <= tabs_x + tab_play_w + 4 and ui.hover_y >= by and ui.hover_y <= by + bh
    if p_sel:
        dl.cmd_rr(tabs_x + 4.0, by + 4.0, tab_play_w, 24.0, 4.0, pal.raised_hover if dark else pal.card, pal.top_highlight, 1.0)
    elif p_hov:
        dl.cmd_rr(tabs_x + 4.0, by + 4.0, tab_play_w, 24.0, 4.0, pal.raised)
    dl.cmd_text(p_lbl, tabs_x + 4.0, by + 4.0, tab_play_w, 24.0, 12.0, pal.fg if p_sel else pal.fg_dim, ETM_TXT_CENTER | ETM_TXT_VCENTER | (ETM_TXT_SEMIBOLD if p_sel else 0))
    dl.add_hit(tabs_x + 4.0, by, tab_play_w, bh, HIT_TAB_PLAYBACK)

    var r_x = tabs_x + tab_play_w + 4.0
    var r_sel = flow == FLOW_CAPTURE
    var r_lbl = s_recording(is_ru)
    if rec_cnt > 1:
        r_lbl += " " + String(rec_cnt)
    var r_hov = ui.hover_x >= r_x and ui.hover_x <= r_x + tab_rec_w and ui.hover_y >= by and ui.hover_y <= by + bh
    if r_sel:
        dl.cmd_rr(r_x, by + 4.0, tab_rec_w, 24.0, 4.0, pal.raised_hover if dark else pal.card, pal.top_highlight, 1.0)
    elif r_hov:
        dl.cmd_rr(r_x, by + 4.0, tab_rec_w, 24.0, 4.0, pal.raised)
    dl.cmd_text(r_lbl, r_x, by + 4.0, tab_rec_w, 24.0, 12.0, pal.fg if r_sel else pal.fg_dim, ETM_TXT_CENTER | ETM_TXT_VCENTER | (ETM_TXT_SEMIBOLD if r_sel else 0))
    dl.add_hit(r_x, by, tab_rec_w, bh, HIT_TAB_RECORDING)

    # Right header controls: curve chip + settings + exit
    var ex_x = W - 48.0
    var ex_hov = ui.hover_x >= ex_x and ui.hover_x <= ex_x + 32.0 and ui.hover_y >= by and ui.hover_y <= by + bh
    if ex_hov:
        dl.cmd_rr(ex_x, by, 32.0, bh, 8.0, pal.raised_hover)
    dl.cmd_text(String("\uE7E8"), ex_x, by, 32.0, bh, 13.0, pal.danger if ex_hov else pal.fg_dim, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.add_hit(ex_x, by, 32.0, bh, HIT_BTN_EXIT)

    var st_x = ex_x - 40.0
    var st_hov = ui.hover_x >= st_x and ui.hover_x <= st_x + 32.0 and ui.hover_y >= by and ui.hover_y <= by + bh
    if st_hov:
        dl.cmd_rr(st_x, by, 32.0, bh, 8.0, pal.raised_hover)
    dl.cmd_text(String("\uE713"), st_x, by, 32.0, bh, 13.0, pal.fg if st_hov else pal.fg_dim, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.add_hit(st_x, by, 32.0, bh, HIT_BTN_SETTINGS)

    var cv_x = st_x - 56.0
    var cv_hov = ui.hover_x >= cv_x and ui.hover_x <= cv_x + 48.0 and ui.hover_y >= by and ui.hover_y <= by + bh
    dl.cmd_rr(cv_x, by, 48.0, bh, 8.0, pal.raised_hover if cv_hov else pal.raised, pal.hairline, 1.0)
    dl.cmd_text(s_curve_label(cfg.volume_curve, is_ru), cv_x, by, 48.0, bh, 11.0, pal.fg_dim, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
    dl.add_hit(cv_x, by, 48.0, bh, HIT_CURVE_CHIP)

    dl.cmd_line(16.0, header_h - 1.0, W - 16.0, header_h - 1.0, pal.hairline, 1.0)

    # ===== Clipped Device Columns (active tab only) =====
    var body_top = header_h + 8.0
    var card_h = body_h - 8.0
    dl.cmd_clip_push(0.0, header_h, W, body_h)

    if n_devs == 0:
        dl.cmd_text(String("\uE74F"), 0.0, body_top + 48.0, W, 28.0, 20.0, pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
        dl.cmd_text(s_no_devices(is_ru), 24.0, body_top + 80.0, W - 48.0, 24.0, 13.0, pal.fg_dim, ETM_TXT_CENTER | ETM_TXT_VCENTER)
    else:
        var col_x = MIXER_PAD - ui.mixer_scroll_x
        if n_devs == 1:
            # Center single device column cleanly inside minimum 580px window
            col_x = (W - MIXER_COL_W) * 0.5
        for td in range(n_devs):
            var di = tab_devs[td]
            var dev = model.devices[di].copy()
            var flow_devs = n_devs
            dl.cmd_rr(col_x, body_top, MIXER_COL_W, card_h, 12.0, pal.card, pal.hairline, 1.0)

            # Role tag (sentence case) + default green dot / clickable star
            var role_lbl = String("Микрофон" if is_ru else "Input") if dev.flow == FLOW_CAPTURE else String("Вывод" if is_ru else "Output")
            dl.cmd_text(role_lbl, col_x + 16.0, body_top + 8.0, 120.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_VCENTER)
            var star_x = col_x + MIXER_COL_W - 28.0
            if flow_devs > 1:
                if dev.is_default_media:
                    dl.cmd_circle(star_x + 8.0, body_top + 16.0, 3.5, pal.accent)
                else:
                    dl.cmd_text(String("\uE734"), star_x - 2.0, body_top + 6.0, 20.0, 20.0, 12.0, pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                dl.add_hit(star_x - 4.0, body_top + 4.0, 28.0, 24.0, HIT_DEV_STAR, di, -1)

            # Device name
            dl.cmd_text(dev.name, col_x + 16.0, body_top + 24.0, MIXER_COL_W - 44.0, 20.0, 12.0, pal.fg, ETM_TXT_SEMIBOLD | ETM_TXT_ELLIPSIS | ETM_TXT_VCENTER)
            dl.add_hit(col_x + 12.0, body_top + 4.0, MIXER_COL_W - 44.0, 40.0, HIT_DEV_HEADER, di, -1)

            # Device master mute + fader + readout
            var d_disp = linear_to_display(dev.volume_lin, cfg.volume_curve)
            var d_pct = to_volume_pct(d_disp)
            var d_drag = ui.drag_kind == HIT_DEV_SLIDER and ui.drag_dev_idx == di
            var sx = col_x + 48.0
            var sw = MIXER_COL_W - 112.0
            var d_hov_sl = ui.hover_x >= sx - 6 and ui.hover_x <= sx + sw + 6 and ui.hover_y >= body_top + 44 and ui.hover_y <= body_top + 76

            var m_hov = ui.hover_x >= col_x + 12 and ui.hover_x <= col_x + 44 and ui.hover_y >= body_top + 44 and ui.hover_y <= body_top + 76
            if m_hov:
                dl.cmd_rr(col_x + 12.0, body_top + 44.0, 32.0, 32.0, 8.0, pal.raised_hover)
            dl.cmd_text(_speaker_glyph(dev.flow, dev.is_muted, d_pct), col_x + 12.0, body_top + 44.0, 32.0, 32.0, 16.0, pal.danger if dev.is_muted else pal.fg_dim, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
            dl.add_hit(col_x + 8.0, body_top + 44.0, 36.0, 32.0, HIT_DEV_MUTE, di, -1)

            _draw_fader(
                dl, pal, sx, body_top + 56.0, sw, d_disp, dev.is_muted, True, d_hov_sl, d_drag,
                cfg.show_peak_meters, dev.peak_l, dev.peak_r, dev.hold_l, dev.hold_r
            )
            dl.add_hit(sx - 6.0, body_top + 44.0, sw + 12.0, 32.0, HIT_DEV_SLIDER, di, -1, sx, sw)

            var dev_show_db = (cfg.readout_mode == 2) or (cfg.readout_mode == 1 and (d_drag or d_hov_sl))
            var d_rd = format_db(dev.volume_lin, dev.is_muted) if dev_show_db else String(d_pct)
            dl.cmd_text(d_rd, col_x + MIXER_COL_W - 60.0, body_top + 44.0, 48.0, 28.0, Float32(11.0) if dev_show_db else Float32(13.0), pal.danger if dev.is_muted else pal.fg, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)

            dl.cmd_line(col_x + 12.0, body_top + 80.0, col_x + MIXER_COL_W - 12.0, body_top + 80.0, pal.hairline, 1.0)

            # Apps inside column
            var row_y = body_top + 84.0 - ui.scroll_y
            var list_bot = body_top + card_h - 4.0
            dl.cmd_clip_push(col_x, body_top + 81.0, MIXER_COL_W, card_h - 85.0)
            var shown_apps = 0
            for si in range(len(dev.sessions)):
                var s = dev.sessions[si].copy()
                if s.is_hidden and not cfg.show_hidden:
                    continue
                shown_apps += 1
                var a_disp = linear_to_display(s.volume_lin, cfg.volume_curve)
                var a_pct = to_volume_pct(a_disp)
                var a_drag = ui.drag_kind == HIT_APP_SLIDER and ui.drag_dev_idx == di and ui.drag_sess_idx == si
                var r_hov = ui.hover_x >= col_x + 4 and ui.hover_x <= col_x + MIXER_COL_W - 4 and ui.hover_y >= row_y and ui.hover_y <= row_y + 52 and ui.hover_y >= body_top + 81 and ui.hover_y <= list_bot
                if r_hov:
                    dl.cmd_rr(col_x + 4.0, row_y + 2.0, MIXER_COL_W - 8.0, 48.0, 8.0, pal.row_hover)

                var ix = col_x + 16.0
                var iy = row_y + 14.0
                dl.cmd_icon(ix, iy, 24.0, s.pid, s.is_system_sounds, s.app_id if s.app_id.byte_length() > 0 else s.exe_name, pal.danger if s.is_muted else pal.fg_dim)
                if s.is_muted:
                    dl.cmd_circle(ix + 21.0, iy + 21.0, 6.0, pal.danger, pal.card, 1.0)
                    dl.cmd_text(String("\uE74F"), ix + 15.0, iy + 15.0, 12.0, 12.0, 7.0, UInt32(0xFFFFFFFF), ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                dl.add_hit(ix - 4.0, row_y + 4.0, 32.0, 44.0, HIT_APP_MUTE, di, si)

                var tx = col_x + 48.0
                var lx = tx
                if s.is_pinned:
                    dl.cmd_text(String("\uE718"), tx, row_y + 6.0, 14.0, 16.0, 10.0, pal.accent, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                    lx = tx + 16.0
                var right_res: Float32 = 84.0 if flow_devs > 1 else 60.0
                dl.cmd_text(s.display_name, lx, row_y + 4.0, MIXER_COL_W - (lx - col_x) - right_res, 20.0, 12.0, pal.fg if s.is_active else pal.fg_dim, ETM_TXT_ELLIPSIS | ETM_TXT_VCENTER | (ETM_TXT_SEMIBOLD if s.is_active else 0))

                if flow_devs > 1:
                    var rtx = col_x + MIXER_COL_W - 80.0
                    var rt_hov = ui.hover_x >= rtx and ui.hover_x <= rtx + 24 and ui.hover_y >= row_y + 4 and ui.hover_y <= row_y + 24
                    if rt_hov:
                        dl.cmd_rr(rtx, row_y + 4.0, 24.0, 20.0, 4.0, pal.raised_hover)
                    dl.cmd_text(String("\uE8AB"), rtx, row_y + 4.0, 24.0, 20.0, 11.0, pal.accent if s.persisted_dev_id.byte_length() > 0 else pal.fg_muted, ETM_TXT_GLYPH | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                    dl.add_hit(rtx, row_y + 2.0, 24.0, 24.0, HIT_APP_ROUTE, di, si)

                var asx = tx
                var asw = MIXER_COL_W - 112.0
                var a_hov_sl = ui.hover_x >= asx - 6 and ui.hover_x <= asx + asw + 6 and ui.hover_y >= row_y + 24 and ui.hover_y <= row_y + 52 and ui.hover_y >= body_top + 81 and ui.hover_y <= list_bot
                _draw_fader(
                    dl, pal, asx, row_y + 30.0, asw, a_disp, s.is_muted, False, a_hov_sl, a_drag,
                    cfg.show_peak_meters, s.peak_l, s.peak_r, s.hold_l, s.hold_r
                )
                dl.add_hit(asx - 6.0, row_y + 24.0, asw + 12.0, 28.0, HIT_APP_SLIDER, di, si, asx, asw)
                dl.add_hit(col_x + 4.0, row_y, MIXER_COL_W - 8.0, 52.0, HIT_APP_ROW, di, si)

                var app_show_db = (cfg.readout_mode == 2) or (cfg.readout_mode == 1 and (a_drag or a_hov_sl))
                var a_rd = format_db(s.volume_lin, s.is_muted) if app_show_db else String(a_pct)
                dl.cmd_text(a_rd, col_x + MIXER_COL_W - 60.0, row_y + 20.0, 48.0, 24.0, Float32(10.5) if app_show_db else Float32(11.0), pal.danger if s.is_muted else (pal.fg if (a_drag or a_hov_sl) else pal.fg_dim), ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)
                row_y += 52.0

                var skey = dev.id + "|" + s.group_key
                if ui.expanded_ch_key == skey and s.channel_count >= 2:
                    var csx = col_x + 48.0
                    var csw = MIXER_COL_W - 108.0
                    dl.cmd_text("L", col_x + 20.0, row_y + 4.0, 20.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                    _draw_fader(dl, pal, csx, row_y + 10.0, csw, linear_to_display(s.ch_vol[0], cfg.volume_curve), s.is_muted, False, False, ui.drag_kind == HIT_APP_CH_L and ui.drag_dev_idx == di and ui.drag_sess_idx == si, False, 0, 0, 0, 0)
                    dl.add_hit(csx - 4.0, row_y, csw + 8.0, 24.0, HIT_APP_CH_L, di, si, csx, csw)
                    dl.cmd_text(String(to_volume_pct(linear_to_display(s.ch_vol[0], cfg.volume_curve))), col_x + MIXER_COL_W - 52.0, row_y + 4.0, 40.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)

                    dl.cmd_text("R", col_x + 20.0, row_y + 28.0, 20.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_CENTER | ETM_TXT_VCENTER)
                    _draw_fader(dl, pal, csx, row_y + 34.0, csw, linear_to_display(s.ch_vol[1], cfg.volume_curve), s.is_muted, False, False, ui.drag_kind == HIT_APP_CH_R and ui.drag_dev_idx == di and ui.drag_sess_idx == si, False, 0, 0, 0, 0)
                    dl.add_hit(csx - 4.0, row_y + 24.0, csw + 8.0, 24.0, HIT_APP_CH_R, di, si, csx, csw)
                    dl.cmd_text(String(to_volume_pct(linear_to_display(s.ch_vol[1], cfg.volume_curve))), col_x + MIXER_COL_W - 52.0, row_y + 28.0, 40.0, 16.0, 11.0, pal.fg_muted, ETM_TXT_MONO | ETM_TXT_RIGHT | ETM_TXT_VCENTER)
                    row_y += 48.0

            if shown_apps == 0:
                dl.cmd_text(s_no_apps(is_ru), col_x + 16.0, body_top + 92.0, MIXER_COL_W - 32.0, 28.0, 12.0, pal.fg_muted, ETM_TXT_CENTER | ETM_TXT_VCENTER)
            dl.cmd_clip_pop()
            col_x += MIXER_COL_W + MIXER_COL_GAP

    dl.cmd_clip_pop()

    # Horizontal scrollbar pill strictly when overflowing
    if dl.max_scroll_x > 0.5:
        var track_w = W - 32.0
        var thumb_w = track_w * (W / total_content_w)
        if thumb_w < 48.0:
            thumb_w = 48.0
        var thumb_x = 16.0 + (track_w - thumb_w) * (ui.mixer_scroll_x / dl.max_scroll_x)
        dl.cmd_rr(thumb_x, Float32(total_h) - 12.0, thumb_w, 4.0, 2.0, pal.fg_muted)


def hit_test(dl: DrawList, px: Float32, py: Float32) -> Int:
    for i in range(len(dl.hits)):
        if dl.hits[i].contains(px, py):
            return i
    return -1
