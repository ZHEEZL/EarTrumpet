"""Generate high-DPI Inno Setup 6.6+ artwork & setup icon for EarTrumpet Mojo.

Matches the matte anodized graphite + phosphor-green studio-console aesthetic
defined in src/ui_layout.mojo. Renders at 3x supersampling and downsamples
with Lanczos filtering for razor-sharp HiDPI clarity.
"""

from __future__ import annotations

import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = ROOT / "assets"
OUT_DIR = Path(__file__).resolve().parent / "assets"
FONTS_DIR = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"

SCALE = 3  # 3x supersampling


def load_font(candidates: list[str], size: int) -> ImageFont.FreeTypeFont:
    for name in candidates:
        p = FONTS_DIR / name
        if p.exists():
            return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()


def rgba(hex_color: str, alpha: int = 255) -> tuple[int, int, int, int]:
    h = hex_color.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha)


def lerp_color(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(c1[0] + (c2[0] - c1[0]) * t)),
        int(round(c1[1] + (c2[1] - c1[1]) * t)),
        int(round(c1[2] + (c2[2] - c1[2]) * t)),
    )


def load_glyph(icon_path: Path, size: int) -> Image.Image:
    im = Image.open(icon_path).convert("RGBA")
    # Crop tight around non-transparent pixels so centering is optically exact
    bbox = im.getbbox()
    if bbox:
        im = im.crop(bbox)
    w, h = im.size
    ratio = min(size / w, size / h)
    nw, nh = max(1, int(round(w * ratio))), max(1, int(round(h * ratio)))
    return im.resize((nw, nh), Image.Resampling.LANCZOS)


def draw_app_tile(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    radius: int,
    dark: bool,
    with_led: bool = True,
) -> None:
    draw = ImageDraw.Draw(canvas, "RGBA")
    x0, y0, x1, y1 = box
    w = x1 - x0
    h = y1 - y0
    border_w = max(1, round(w * 0.025))

    if dark:
        fill = rgba("#1D1D21")
        border = rgba("#35353D")
        led_col = rgba("#4CC38A")
        led_ring = rgba("#141416")
        icon_file = ASSETS_DIR / "Icon-Dark.ico"
    else:
        fill = rgba("#FFFFFF")
        border = rgba("#D4D4DC")
        led_col = rgba("#16A34A")
        led_ring = rgba("#FFFFFF")
        icon_file = ASSETS_DIR / "Icon-Light.ico"

    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=border, width=border_w)

    glyph_sz = int(round(min(w, h) * 0.56))
    glyph = load_glyph(icon_file, glyph_sz)
    gx = x0 + (w - glyph.width) // 2
    gy = y0 + (h - glyph.height) // 2 - int(round(h * 0.02))
    canvas.alpha_composite(glyph, (gx, gy))

    if with_led:
        r = max(2, int(round(w * 0.082)))
        ring_pad = max(1, int(round(r * 0.45)))
        cx = x1 - int(round(w * 0.20))
        cy = y1 - int(round(h * 0.20))
        draw.ellipse(
            [cx - r - ring_pad, cy - r - ring_pad, cx + r + ring_pad, cy + r + ring_pad],
            fill=led_ring,
        )
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=led_col)


def draw_small_emblem(size: int, dark: bool) -> Image.Image:
    W = size * SCALE
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    pad = int(round(W * 0.08))
    rad = int(round((W - 2 * pad) * 0.24))
    draw_app_tile(im, (pad, pad, W - pad, W - pad), radius=rad, dark=dark, with_led=True)
    return im.resize((size, size), Image.Resampling.LANCZOS)


def generate_setup_ico(out_path: Path) -> None:
    base_sz = 256
    W = base_sz * SCALE
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    pad = int(round(W * 0.06))
    rad = int(round((W - 2 * pad) * 0.24))
    # Always matte graphite squircle with white glyph + green LED so it reads crisply
    # on BOTH light and dark Windows desktops / Explorer / Taskbar.
    draw_app_tile(im, (pad, pad, W - pad, W - pad), radius=rad, dark=True, with_led=True)
    master = im.resize((base_sz, base_sz), Image.Resampling.LANCZOS)
    sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    master.save(out_path, format="ICO", sizes=sizes)


def draw_meter_bar(
    draw: ImageDraw.ImageDraw,
    x0: float,
    y0: float,
    w: float,
    h: float,
    level: float,
    hold: float,
    dark: bool,
) -> None:
    track_col = rgba("#26262A") if dark else rgba("#E4E4E9")
    low_col = rgba("#4CC38A") if dark else rgba("#16A34A")
    high_col = rgba("#D9A036") if dark else rgba("#C28114")
    hold_col = rgba("#D8D8DC") if dark else rgba("#27272A")

    r = h / 2.0
    draw.rounded_rectangle([x0, y0, x0 + w, y0 + h], radius=r, fill=track_col)

    fill_w = max(h, w * max(0.0, min(1.0, level)))
    if level > 0.01:
        split = w * 0.78
        green_w = min(fill_w, split)
        draw.rounded_rectangle([x0, y0, x0 + green_w, y0 + h], radius=r, fill=low_col)
        if fill_w > split:
            draw.rounded_rectangle([x0 + split - r, y0, x0 + fill_w, y0 + h], radius=r, fill=high_col)

    if hold > 0.02:
        hx = x0 + w * max(0.0, min(0.99, hold))
        hw = max(1.5, h * 0.85)
        draw.rectangle([hx - hw / 2, y0 - 0.5, hx + hw / 2, y0 + h + 0.5], fill=hold_col)


def draw_fader_channel(
    draw: ImageDraw.ImageDraw,
    x0: float,
    y0: float,
    w: float,
    label: str,
    val_text: str,
    frac: float,
    peak_l: float,
    peak_r: float,
    hold: float,
    is_master: bool,
    dark: bool,
    f_label: ImageFont.FreeTypeFont,
    f_mono: ImageFont.FreeTypeFont,
    u: float,
) -> float:
    fg = rgba("#EDEDED") if dark else rgba("#171717")
    fg_dim = rgba("#A1A1A6") if dark else rgba("#52525B")
    track = rgba("#2D2D32") if dark else rgba("#E0E0E6")
    detent = rgba("#42424A") if dark else rgba("#C8C8D2")
    fill_col = (
        (rgba("#EDEDED") if is_master else rgba("#B5B5BC"))
        if dark
        else (rgba("#171717") if is_master else rgba("#4B4B52"))
    )
    accent = rgba("#4CC38A") if dark else rgba("#16A34A")
    thumb_ring = rgba("#19191B") if dark else rgba("#FFFFFF")

    # Row header: label left, optional green dot + tabular value right
    draw.text((x0, y0), label, font=f_label, fill=fg if is_master else fg_dim)

    vb = draw.textbbox((0, 0), val_text, font=f_mono)
    vw = vb[2] - vb[0]
    draw.text((x0 + w - vw, y0 + 0.5 * u), val_text, font=f_mono, fill=fg if is_master else fg_dim)

    if is_master:
        dot_r = 2.6 * u
        dx = x0 + w - vw - 8.0 * u
        dy = y0 + 6.5 * u
        draw.ellipse([dx - dot_r, dy - dot_r, dx + dot_r, dy + dot_r], fill=accent)

    # Fader track with 25/50/75% hairline detents
    fy = y0 + 18.5 * u
    th = 3.2 * u
    for pct in (0.25, 0.50, 0.75):
        tx = x0 + w * pct
        draw.line([(tx, fy - 4.2 * u), (tx, fy - 1.2 * u)], fill=detent, width=max(1, int(round(0.9 * u))))

    draw.rounded_rectangle([x0, fy, x0 + w, fy + th], radius=th / 2, fill=track)
    fw = max(th, w * frac)
    draw.rounded_rectangle([x0, fy, x0 + fw, fy + th], radius=th / 2, fill=fill_col)

    # Tactile thumb
    tr = (4.6 if is_master else 3.9) * u
    tcx = x0 + fw
    tcy = fy + th / 2.0
    ring = 1.2 * u
    draw.ellipse([tcx - tr - ring, tcy - tr - ring, tcx + tr + ring, tcy + tr + ring], fill=thumb_ring)
    draw.ellipse([tcx - tr, tcy - tr, tcx + tr, tcy + tr], fill=fill_col)

    # Dual stereo L/R peak meters with peak-hold tick
    my1 = fy + th + 5.2 * u
    mh = 2.1 * u
    draw_meter_bar(draw, x0, my1, w, mh, peak_l, hold, dark)
    draw_meter_bar(draw, x0, my1 + mh + 2.0 * u, w, mh, peak_r, hold * 0.94, dark)

    return my1 + 2 * mh + 9.0 * u


def draw_wizard_sidebar(width: int, height: int, dark: bool) -> Image.Image:
    W = width * SCALE
    H = height * SCALE
    u = W / 240.0  # normalized unit so 240x459 and 416x797 scale identically

    im = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    draw = ImageDraw.Draw(im, "RGBA")

    # Subtle matte vertical tonal ramp (clean anodized graphite / studio paper)
    top_rgb = (22, 22, 25) if dark else (245, 245, 248)
    bot_rgb = (15, 15, 17) if dark else (234, 234, 239)
    for y in range(H):
        c = lerp_color(top_rgb, bot_rgb, y / max(1, H - 1))
        draw.line([(0, y), (W, y)], fill=(c[0], c[1], c[2], 255))

    # Quiet top phosphor-green calibration rule (2.5px accent hairline)
    accent = rgba("#4CC38A") if dark else rgba("#16A34A")
    draw.rectangle([0, 0, W, max(2, int(round(2.5 * u)))], fill=accent)

    # Right vertical separator hairline
    sep_col = rgba("#2A2A2F") if dark else rgba("#D6D6DE")
    draw.line([(W - 1, 0), (W - 1, H)], fill=sep_col, width=max(1, int(round(1.0 * u))))

    # Typography
    f_title = load_font(["seguisb.ttf", "segoeuib.ttf", "segoeui.ttf"], int(round(19.5 * u)))
    f_badge = load_font(["CascadiaMono.ttf", "consolab.ttf"], int(round(9.2 * u)))
    f_sub = load_font(["segoeui.ttf"], int(round(10.5 * u)))
    f_ch = load_font(["seguisb.ttf", "segoeui.ttf"], int(round(10.0 * u)))
    f_mono = load_font(["CascadiaMono.ttf", "consola.ttf"], int(round(9.8 * u)))
    f_scale = load_font(["CascadiaMono.ttf", "consola.ttf"], int(round(7.8 * u)))
    f_spec = load_font(["CascadiaMono.ttf", "consola.ttf"], int(round(8.4 * u)))

    fg = rgba("#EDEDED") if dark else rgba("#171717")
    fg_dim = rgba("#A1A1A6") if dark else rgba("#52525B")
    fg_muted = rgba("#7D7D84") if dark else rgba("#71717A")
    card_bg = rgba("#19191D") if dark else rgba("#FFFFFF")
    card_border = rgba("#2D2D34") if dark else rgba("#DCDCE3")
    divider = rgba("#26262C") if dark else rgba("#EAEAF0")
    pill_bg = rgba("#222227") if dark else rgba("#E7E7EE")
    pill_border = rgba("#33333B") if dark else rgba("#D4D4DC")

    pad_x = 20.0 * u

    # 1. Top Emblem Tile + Wordmark
    tile_sz = int(round(48 * u))
    tx0 = int(round(pad_x))
    ty0 = int(round(26 * u))
    draw_app_tile(im, (tx0, ty0, tx0 + tile_sz, ty0 + tile_sz), radius=int(round(11 * u)), dark=dark, with_led=True)

    y = ty0 + tile_sz + 14.0 * u
    draw.text((pad_x, y), "EarTrumpet", font=f_title, fill=fg)

    # MOJO · x64 pill badge
    y += 26.5 * u
    badge_txt = "MOJO · x64"
    bb = draw.textbbox((0, 0), badge_txt, font=f_badge)
    tw_b = bb[2] - bb[0]
    th_b = bb[3] - bb[1]
    bw = tw_b + 24 * u
    bh = 19.0 * u
    draw.rounded_rectangle(
        [pad_x, y, pad_x + bw, y + bh],
        radius=5 * u,
        fill=pill_bg,
        outline=pill_border,
        width=max(1, int(round(0.9 * u))),
    )
    dr = 2.4 * u
    draw.ellipse([pad_x + 8 * u - dr, y + bh / 2 - dr, pad_x + 8 * u + dr, y + bh / 2 + dr], fill=accent)
    draw.text((pad_x + 15.5 * u, y + (bh - th_b) / 2.0 - bb[1]), badge_txt, font=f_badge, fill=fg_dim)

    y += bh + 10.0 * u
    draw.text((pad_x, y), "Windows Core Audio Mixer", font=f_sub, fill=fg_muted)

    # 2. Center Studio Console Mixer Card
    card_y0 = y + 25.0 * u
    card_x0 = pad_x
    card_x1 = W - pad_x
    inner_x = card_x0 + 14.0 * u
    inner_w = (card_x1 - card_x0) - 28.0 * u

    card_h = 178.0 * u
    card_y1 = card_y0 + card_h
    draw.rounded_rectangle(
        [card_x0, card_y0, card_x1, card_y1],
        radius=11 * u,
        fill=card_bg,
        outline=card_border,
        width=max(1, int(round(1.0 * u))),
    )

    cy = card_y0 + 14.0 * u
    cy = draw_fader_channel(
        draw, inner_x, cy, inner_w,
        label="Master Out", val_text="72",
        frac=0.72, peak_l=0.68, peak_r=0.62, hold=0.82,
        is_master=True, dark=dark, f_label=f_ch, f_mono=f_mono, u=u,
    )
    draw.line([(inner_x, cy), (inner_x + inner_w, cy)], fill=divider, width=max(1, int(round(0.9 * u))))
    cy += 11.0 * u

    cy = draw_fader_channel(
        draw, inner_x, cy, inner_w,
        label="Browser", val_text="86",
        frac=0.86, peak_l=0.82, peak_r=0.76, hold=0.91,
        is_master=False, dark=dark, f_label=f_ch, f_mono=f_mono, u=u,
    )
    draw.line([(inner_x, cy), (inner_x + inner_w, cy)], fill=divider, width=max(1, int(round(0.9 * u))))
    cy += 11.0 * u

    _ = draw_fader_channel(
        draw, inner_x, cy, inner_w,
        label="Microphone", val_text="54",
        frac=0.54, peak_l=0.41, peak_r=0.38, hold=0.56,
        is_master=False, dark=dark, f_label=f_ch, f_mono=f_mono, u=u,
    )

    # 3. Calibrated dB console ruler below card
    rule_y = card_y1 + 16.0 * u
    ticks = 24
    tick_col = rgba("#303038") if dark else rgba("#C9C9D2")
    major_col = rgba("#52525C") if dark else rgba("#9B9BA6")
    rw = card_x1 - card_x0
    for i in range(ticks + 1):
        tx = card_x0 + rw * (i / ticks)
        major = (i % 6 == 0)
        th = (6.5 if major else 3.2) * u
        draw.line(
            [(tx, rule_y), (tx, rule_y + th)],
            fill=major_col if major else tick_col,
            width=max(1, int(round(0.9 * u))),
        )
    scale_labels = [("-∞", 0.0), ("-24", 0.25), ("-12", 0.50), ("-6", 0.75), ("0dB", 1.0)]
    for text, pos in scale_labels:
        tb = draw.textbbox((0, 0), text, font=f_scale)
        tw = tb[2] - tb[0]
        lx = card_x0 + rw * pos - tw * pos
        draw.text((lx, rule_y + 9.0 * u), text, font=f_scale, fill=fg_muted)

    # 4. Bottom technical spec strip
    foot_y = H - 46.0 * u
    draw.line([(pad_x, foot_y - 10.0 * u), (W - pad_x, foot_y - 10.0 * u)], fill=divider, width=max(1, int(round(0.9 * u))))
    draw.text((pad_x, foot_y), "NATIVE x64 · DIRECT2D", font=f_spec, fill=fg_dim)
    draw.text((pad_x, foot_y + 13.5 * u), "ZERO .NET · 0% IDLE CPU", font=f_spec, fill=fg_muted)

    return im.resize((width, height), Image.Resampling.LANCZOS)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # Multi-DPI sidebar images for Inno Setup 6.6+ (150% & 250% DPI)
    for mode, dark in [("dark", True), ("light", False)]:
        for suffix, (w, h) in [("150", (240, 459)), ("250", (416, 797))]:
            img = draw_wizard_sidebar(w, h, dark=dark)
            out = OUT_DIR / f"wizard-{mode}-{suffix}.png"
            img.save(out, format="PNG", optimize=True)
            print(f"Generated {out.relative_to(ROOT)} ({w}x{h})")

        for suffix, sz in [("150", 85), ("250", 147)]:
            sm = draw_small_emblem(sz, dark=dark)
            out = OUT_DIR / f"small-{mode}-{suffix}.png"
            sm.save(out, format="PNG", optimize=True)
            print(f"Generated {out.relative_to(ROOT)} ({sz}x{sz})")

    ico_path = OUT_DIR / "SetupIcon.ico"
    generate_setup_ico(ico_path)
    print(f"Generated {ico_path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
