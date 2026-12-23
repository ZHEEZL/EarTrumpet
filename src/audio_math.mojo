"""Pure Mojo audio math: volume curves, dB formatting, peak ballistics, scroll acceleration."""

from std.math import exp, log, log10
from types import CURVE_LINEAR, CURVE_EARTRUMPET_LOG, CURVE_PERCEPTUAL_CUBE


def _round_int(x: Float64) -> Int:
    """Baseline SSE2-safe rounding (avoids unresolved roundeven on Windows UCRT without SSE4.1)."""
    if x >= 0.0:
        return Int(x + 0.5)
    return -Int(-x + 0.5)

# Matches EarTrumpet's CURVE_FACTOR = 5.757f for logarithmic mode
comptime EARTRUMPET_CURVE_FACTOR: Float64 = 5.757


def clamp01(v: Float32) -> Float32:
    if v < 0.0:
        return 0.0
    if v > 1.0:
        return 1.0
    return v


def clamp01_f64(v: Float64) -> Float64:
    if v < 0.0:
        return 0.0
    if v > 1.0:
        return 1.0
    return v


def display_to_linear(display_vol: Float32, curve: Int32) -> Float32:
    """Convert UI slider position [0..1] to Windows Core Audio linear scalar [0..1]."""
    var v = clamp01_f64(Float64(display_vol))
    if v <= 0.0:
        return 0.0
    if v >= 1.0:
        return 1.0
    if curve == CURVE_EARTRUMPET_LOG:
        var out = exp(EARTRUMPET_CURVE_FACTOR * v) / exp(EARTRUMPET_CURVE_FACTOR)
        return Float32(clamp01_f64(out))
    if curve == CURVE_PERCEPTUAL_CUBE:
        # Smooth perceptual x^2.4 curve (feels super natural on headphones & speakers!)
        return Float32(clamp01_f64(v ** 2.4))
    return Float32(v)


def linear_to_display(linear_vol: Float32, curve: Int32) -> Float32:
    """Convert Windows Core Audio linear scalar [0..1] to UI slider position [0..1]."""
    var v = clamp01_f64(Float64(linear_vol))
    if v <= 0.0:
        return 0.0
    if v >= 1.0:
        return 1.0
    if curve == CURVE_EARTRUMPET_LOG:
        var out = log(v * exp(EARTRUMPET_CURVE_FACTOR)) / EARTRUMPET_CURVE_FACTOR
        return Float32(clamp01_f64(out))
    if curve == CURVE_PERCEPTUAL_CUBE:
        return Float32(clamp01_f64(v ** (1.0 / 2.4)))
    return Float32(v)


def to_volume_pct(display_vol: Float32) -> Int:
    """Convert [0..1] display volume to rounded integer percentage [0..100]."""
    var v = clamp01_f64(Float64(display_vol))
    var pct = _round_int(v * 100.0)
    if pct < 0:
        return 0
    if pct > 100:
        return 100
    return pct


def linear_to_db(linear_vol: Float32) -> Float32:
    """Convert linear scalar amplitude to decibels (0 dB at 1.0, -inf below 0.0001)."""
    if linear_vol <= 0.0001:
        return -96.0
    return Float32(20.0 * log10(Float64(linear_vol)))


def format_db(linear_vol: Float32, is_muted: Bool) -> String:
    """Format a compact decibel readout such as '-6.0 dB' or '-∞ dB'."""
    if is_muted or linear_vol <= 0.0005:
        return String("-∞ dB")
    var db = Float64(linear_to_db(linear_vol))
    if db >= -0.05:
        return String("0.0 dB")
    var tenths = _round_int(db * 10.0)
    var neg = tenths < 0
    if neg:
        tenths = -tenths
    var whole = tenths // 10
    var frac = tenths % 10
    if neg:
        return String("-") + String(whole) + "." + String(frac) + " dB"
    return String(whole) + "." + String(frac) + " dB"


def should_auto_mute(linear_vol: Float32, curve: Int32) -> Bool:
    """Check whether setting this linear scalar should sync mute=true."""
    if curve == CURVE_EARTRUMPET_LOG:
        var floor_lin = display_to_linear(0.01, curve)
        return linear_vol <= floor_lin * 0.5
    return to_volume_pct(linear_to_display(linear_vol, curve)) == 0


def adaptive_wheel_step(wheel_delta: Int32, shift_held: Bool, elapsed_ms: Int64) -> Float32:
    """Compute smart adaptive volume delta in display [0..1] units.

    - Shift held: fine precision 1% step
    - Slow / single notch: 2% step (same familiar feel as EarTrumpet)
    - Rapid flick (<90ms between notches): 4% step
    - Very rapid flick (<45ms): 5% step
    """
    var sign = Float32(1.0) if wheel_delta > 0 else Float32(-1.0)
    var notches = Int(abs(Int(wheel_delta))) // 120
    if notches < 1:
        notches = 1
    var step_pct = Float32(2.0)
    if shift_held:
        step_pct = 1.0
    elif elapsed_ms >= 0 and elapsed_ms < 45:
        step_pct = 5.0
    elif elapsed_ms >= 0 and elapsed_ms < 90:
        step_pct = 4.0
    return sign * Float32(notches) * (step_pct / 100.0)


@fieldwise_init
struct PeakBallistics(Copyable, Movable):
    """Smooth stereo peak meter with instant attack, exponential decay, and peak-hold."""

    var l: Float32
    var r: Float32
    var hold_l: Float32
    var hold_r: Float32
    var hold_timer_l: Float32
    var hold_timer_r: Float32

    def __init__(out self):
        self.l = 0.0
        self.r = 0.0
        self.hold_l = 0.0
        self.hold_r = 0.0
        self.hold_timer_l = 0.0
        self.hold_timer_r = 0.0

    def update(mut self, raw_l: Float32, raw_r: Float32, dt_sec: Float32):
        var dt = dt_sec
        if dt <= 0.0:
            dt = 0.033
        if dt > 0.2:
            dt = 0.2
        var target_l = clamp01(raw_l)
        var target_r = clamp01(raw_r)

        # Fast exponential release (~160 ms half-life feel)
        var release = Float32(exp(-Float64(dt) * 8.5))
        if target_l >= self.l:
            self.l = target_l
        else:
            self.l = self.l * release
            if self.l < 0.002:
                self.l = 0.0

        if target_r >= self.r:
            self.r = target_r
        else:
            self.r = self.r * release
            if self.r < 0.002:
                self.r = 0.0

        # Peak hold marker holds for 0.65s then smoothly drops
        if target_l >= self.hold_l:
            self.hold_l = target_l
            self.hold_timer_l = 0.65
        else:
            if self.hold_timer_l > 0.0:
                self.hold_timer_l -= dt
            else:
                self.hold_l -= dt * 0.65
                if self.hold_l < self.l:
                    self.hold_l = self.l

        if target_r >= self.hold_r:
            self.hold_r = target_r
            self.hold_timer_r = 0.65
        else:
            if self.hold_timer_r > 0.0:
                self.hold_timer_r -= dt
            else:
                self.hold_r -= dt * 0.65
                if self.hold_r < self.r:
                    self.hold_r = self.r
