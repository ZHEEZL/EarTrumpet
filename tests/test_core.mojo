"""Unit tests for EarTrumpet Mojo core logic and C-ABI struct sizes."""

from std.sys import size_of
from std.testing import assert_equal, assert_false, assert_true
from types import (
    EtmEvent,
    EtmDeviceInfo,
    EtmSessionInfo,
    EtmDrawCmd,
    EtmMenuItem,
    EtmSettingsSnapshot,
    EtmRuleDisplay,
    EtmMixerRow,
    CURVE_LINEAR,
    CURVE_EARTRUMPET_LOG,
    CURVE_PERCEPTUAL_CUBE,
    FLOW_RENDER,
    string_to_c_array,
    c_array_to_string,
)
from audio_math import (
    display_to_linear,
    linear_to_display,
    to_volume_pct,
    format_db,
    should_auto_mute,
    adaptive_wheel_step,
    PeakBallistics,
)
from config import AppConfig, AppRule
from model import AudioStateModel, ascii_lower_utf8, contains_ci, session_matches_query
from ui_layout import DrawList, FlyoutUIState, build_flyout_scene, hit_test, HIT_TAB_RECORDING, HIT_TAB_PLAYBACK, HIT_MIXER_BACK


def _approx(a: Float32, b: Float32, eps: Float32 = 0.005) -> Bool:
    var d = a - b
    if d < 0.0:
        d = -d
    return d <= eps


def test_abi_sizes() raises:
    assert_equal(size_of[EtmEvent](), 32)
    assert_equal(size_of[EtmDeviceInfo](), 576)
    assert_equal(size_of[EtmSessionInfo](), 1544)
    assert_equal(size_of[EtmDrawCmd](), 56)
    assert_equal(size_of[EtmMenuItem](), 264)
    assert_equal(size_of[EtmSettingsSnapshot](), 132)
    assert_equal(size_of[EtmRuleDisplay](), 384)
    assert_equal(size_of[EtmMixerRow](), 700)
    print("ABI sizes matched expected C layout.")


def test_volume_curves() raises:
    for curve in [CURVE_LINEAR, CURVE_EARTRUMPET_LOG, CURVE_PERCEPTUAL_CUBE]:
        assert_equal(display_to_linear(0.0, curve), Float32(0.0))
        assert_equal(display_to_linear(1.0, curve), Float32(1.0))
        for i in range(1, 10):
            var v = Float32(i) / 10.0
            var lin = display_to_linear(v, curve)
            var back = linear_to_display(lin, curve)
            assert_true(_approx(back, v, 0.002), "round-trip failed")
    # Log curve maps 50% slider to significantly less than 0.5 linear amplitude
    assert_true(display_to_linear(0.5, CURVE_EARTRUMPET_LOG) < 0.1)
    assert_true(display_to_linear(0.5, CURVE_PERCEPTUAL_CUBE) < 0.25)
    assert_equal(to_volume_pct(0.5), 50)
    assert_equal(format_db(1.0, False), String("0.0 dB"))
    assert_equal(format_db(0.5, False), String("-6.0 dB"))
    assert_equal(format_db(0.5, True), String("-∞ dB"))
    assert_true(should_auto_mute(0.0, CURVE_LINEAR))
    assert_false(should_auto_mute(0.5, CURVE_EARTRUMPET_LOG))
    print("Volume curves & dB formatting passed.")


def test_peak_ballistics() raises:
    var pb = PeakBallistics()
    pb.update(0.8, 0.4, 0.033)
    assert_true(_approx(pb.l, 0.8))
    assert_true(_approx(pb.hold_l, 0.8))
    assert_true(_approx(pb.r, 0.4))
    # Drop input to zero — peak decays smoothly while hold stays latched!
    for _ in range(5):
        pb.update(0.0, 0.0, 0.033)
    assert_true(pb.l > 0.05 and pb.l < 0.8)
    assert_true(_approx(pb.hold_l, 0.8))
    # Wait past hold timer (0.65s) — hold drops smoothly
    for _ in range(25):
        pb.update(0.0, 0.0, 0.033)
    assert_true(pb.hold_l < 0.75)
    print("Peak ballistics passed.")


def test_wheel_acceleration() raises:
    assert_true(_approx(adaptive_wheel_step(120, True, 10), 0.01))
    assert_true(_approx(adaptive_wheel_step(-120, False, 200), -0.02))
    assert_true(_approx(adaptive_wheel_step(120, False, 60), 0.04))
    assert_true(_approx(adaptive_wheel_step(120, False, 20), 0.05))
    print("Adaptive wheel step passed.")


def test_config_roundtrip() raises:
    var cfg = AppConfig()
    cfg.theme_mode = 1
    cfg.backdrop_mode = 2
    cfg.lang_mode = 1
    cfg.volume_curve = CURVE_PERCEPTUAL_CUBE
    cfg.readout_mode = 1
    cfg.scroll_global = True
    cfg.hk_vk[0] = 0x56
    cfg.hk_mods[0] = 3
    cfg.rules.append(AppRule("telegram", "Телеграм", True, False, True, 0.35, False, "dev-123"))

    var text = cfg.serialize()
    var cfg2 = AppConfig()
    cfg2.deserialize(text)
    assert_equal(cfg2.theme_mode, Int32(1))
    assert_equal(cfg2.backdrop_mode, Int32(2))
    assert_equal(cfg2.volume_curve, CURVE_PERCEPTUAL_CUBE)
    assert_equal(cfg2.readout_mode, Int32(1))
    assert_true(cfg2.scroll_global)
    assert_equal(cfg2.hk_vk[0], Int32(0x56))
    assert_equal(cfg2.hk_mods[0], Int32(3))
    assert_equal(len(cfg2.rules), 1)
    assert_equal(cfg2.rules[0].label, String("Телеграм"))
    assert_true(cfg2.rules[0].pinned)
    assert_true(_approx(cfg2.rules[0].volume, 0.35))
    assert_equal(cfg2.rules[0].device_id, String("dev-123"))
    print("Config serialization round-trip passed.")


def test_search_and_grouping() raises:
    assert_equal(ascii_lower_utf8("ПрИвЕт ЁЖ ABC"), String("привет ёж abc"))
    assert_true(contains_ci("Яндекс Музыка", "музык"))
    assert_true(contains_ci("Mozilla Firefox", "fire"))
    assert_false(contains_ci("Discord", "chrome"))

    var cfg = AppConfig()
    cfg.rules.append(AppRule("c:\\apps\\pinned.exe", "Pinned", True, False, False, 1.0, False, ""))
    var dev = EtmDeviceInfo()
    string_to_c_array(dev.id, "dev-1")
    string_to_c_array(dev.name, "Headphones")
    dev.flow = FLOW_RENDER
    dev.is_default_media = 1
    dev.volume = 0.6

    var raw = List[EtmSessionInfo]()
    var s1 = EtmSessionInfo()
    s1.pid = 100
    s1.state = 0
    string_to_c_array(s1.display_name, "Browser")
    string_to_c_array(s1.app_id, "C:\\apps\\browser.exe")
    string_to_c_array(s1.session_id, "s1")
    raw.append(s1^)

    var s2 = EtmSessionInfo()
    s2.pid = 101
    s2.state = 1
    string_to_c_array(s2.display_name, "Browser")
    string_to_c_array(s2.app_id, "C:\\apps\\browser.exe")
    string_to_c_array(s2.session_id, "s2")
    raw.append(s2^)

    var s3 = EtmSessionInfo()
    s3.pid = 200
    s3.state = 0
    string_to_c_array(s3.display_name, "Pinned App")
    string_to_c_array(s3.app_id, "C:\\apps\\pinned.exe")
    string_to_c_array(s3.session_id, "s3")
    raw.append(s3^)

    var s4 = EtmSessionInfo()
    s4.is_system_sounds = 1
    string_to_c_array(s4.session_id, "s4")
    raw.append(s4^)

    var model = AudioStateModel()
    var dm = model.build_device_from_info(0, dev, raw, cfg, True)
    # 2 browser sessions grouped into 1 -> total 3 groups
    assert_equal(len(dm.sessions), 3)
    assert_equal(dm.sessions[0].display_name, String("Pinned App"))
    assert_true(dm.sessions[0].is_pinned)
    assert_equal(dm.sessions[1].display_name, String("Browser"))
    assert_true(dm.sessions[1].is_active)
    assert_equal(len(dm.sessions[1].all_session_ids), 2)
    assert_true(dm.sessions[2].is_system_sounds)
    assert_true(session_matches_query(dm.sessions[1], "brow", False))

    model.devices.append(dm^)
    var dl = DrawList()
    var ui = FlyoutUIState()
    build_flyout_scene(dl, model, cfg, ui, True, True, 0xFF60CDFF)
    assert_true(len(dl.cmds) > 15)
    assert_equal(dl.hits[hit_test(dl, 40, 25)].kind, HIT_TAB_PLAYBACK)
    assert_equal(dl.hits[hit_test(dl, 200, 25)].kind, HIT_TAB_RECORDING)

    # Verify unified mixer mode layout, back button, and horizontal scroll clamping
    ui.mixer_mode = True
    ui.mixer_scroll_x = 99999.0
    build_flyout_scene(dl, model, cfg, ui, True, True, 0xFF60CDFF)
    assert_true(dl.width >= 560)
    assert_true(ui.mixer_scroll_x <= dl.max_scroll_x)
    assert_equal(dl.hits[hit_test(dl, 50, 28)].kind, HIT_MIXER_BACK)
    print("Grouping, sorting, search & layout hit-testing passed.")


def main() raises:
    test_abi_sizes()
    test_volume_curves()
    test_peak_ballistics()
    test_wheel_acceleration()
    test_config_roundtrip()
    test_search_and_grouping()
    print("ALL CORE TESTS PASSED!")
