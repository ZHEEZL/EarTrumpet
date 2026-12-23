"""Localization strings for Russian and English UI."""


def tr(is_ru: Bool, ru: String, en: String) -> String:
    if is_ru:
        return ru
    return en


def s_app_title() -> String:
    return String("EarTrumpet Mojo")


def s_playback(is_ru: Bool) -> String:
    return tr(is_ru, "Воспроизведение", "Playback")


def s_recording(is_ru: Bool) -> String:
    return tr(is_ru, "Микрофон", "Recording")


def s_search_placeholder(is_ru: Bool) -> String:
    return tr(is_ru, "Поиск", "Search")


def s_no_devices(is_ru: Bool) -> String:
    return tr(is_ru, "Нет активных аудиоустройств", "No active audio devices")


def s_no_apps(is_ru: Bool) -> String:
    return tr(is_ru, "Нет активных приложений", "No audio sessions")


def s_no_search_matches(is_ru: Bool) -> String:
    return tr(is_ru, "Ничего не найдено", "No matching apps")


def s_system_sounds(is_ru: Bool) -> String:
    return tr(is_ru, "Системные звуки", "System Sounds")


def s_muted(is_ru: Bool) -> String:
    return tr(is_ru, "Без звука", "Muted")


def s_default_badge(is_ru: Bool) -> String:
    return tr(is_ru, "По умолч.", "Default")


def s_expand(is_ru: Bool) -> String:
    return tr(is_ru, "Все устройства", "All devices")


def s_collapse(is_ru: Bool) -> String:
    return tr(is_ru, "Свернуть", "Collapse")


def s_mixer(is_ru: Bool) -> String:
    return tr(is_ru, "Микшер", "Mixer")


def s_back(is_ru: Bool) -> String:
    return tr(is_ru, "Назад", "Back")


def s_devices_count(n: Int, is_ru: Bool) -> String:
    if is_ru:
        return String(n) + " устр."
    return String(n) + " dev."


def s_settings(is_ru: Bool) -> String:
    return tr(is_ru, "Настройки", "Settings")


def s_exit(is_ru: Bool) -> String:
    return tr(is_ru, "Выход", "Exit")


def s_legacy_menu(is_ru: Bool) -> String:
    return tr(is_ru, "Звук Windows", "Windows Sound")


def s_legacy_mixer(is_ru: Bool) -> String:
    return tr(is_ru, "Старый микшер (sndvol)", "Legacy Volume Mixer")


def s_cpl_playback(is_ru: Bool) -> String:
    return tr(is_ru, "Устройства воспроизведения", "Playback Devices")


def s_cpl_recording(is_ru: Bool) -> String:
    return tr(is_ru, "Устройства записи", "Recording Devices")


def s_cpl_sounds(is_ru: Bool) -> String:
    return tr(is_ru, "Системные звуки", "Sounds Control Panel")


def s_open_sound_settings(is_ru: Bool) -> String:
    return tr(is_ru, "Параметры звука", "Sound Settings")


def s_open_apps_vol(is_ru: Bool) -> String:
    return tr(is_ru, "Параметры приложений", "App Volume Preferences")


def s_set_default_media(is_ru: Bool) -> String:
    return tr(is_ru, "Сделать основным (мультимедиа)", "Set Default (Multimedia)")


def s_set_default_comm(is_ru: Bool) -> String:
    return tr(is_ru, "Сделать основным (связь)", "Set Default (Communications)")


def s_route_to(is_ru: Bool) -> String:
    return tr(is_ru, "Перенаправить на устройство", "Route to device")


def s_route_default(is_ru: Bool) -> String:
    return tr(is_ru, "По умолчанию (система)", "System Default")


def s_pin_app(is_ru: Bool, pinned: Bool) -> String:
    if pinned:
        return tr(is_ru, "Открепить сверху", "Unpin from top")
    return tr(is_ru, "Закрепить сверху", "Pin to top")


def s_hide_app(is_ru: Bool, hidden: Bool) -> String:
    if hidden:
        return tr(is_ru, "Показать снова", "Unhide app")
    return tr(is_ru, "Скрыть приложение", "Hide app")


def s_save_rule(is_ru: Bool) -> String:
    return tr(is_ru, "Запомнить громкость и устройство", "Save volume & device rule")


def s_remove_rule(is_ru: Bool) -> String:
    return tr(is_ru, "Удалить сохранённое правило", "Remove saved rule")


def s_open_location(is_ru: Bool) -> String:
    return tr(is_ru, "Открыть папку файла", "Open file location")


def s_toggle_mute(is_ru: Bool, muted: Bool) -> String:
    if muted:
        return tr(is_ru, "Включить звук", "Unmute")
    return tr(is_ru, "Выключить звук", "Mute")


def s_toggle_channels(is_ru: Bool, open: Bool) -> String:
    if open:
        return tr(is_ru, "Скрыть баланс L/R", "Hide L/R balance")
    return tr(is_ru, "Баланс каналов L/R", "L/R channel balance")


def s_mute_all(is_ru: Bool) -> String:
    return tr(is_ru, "Заглушить все приложения", "Mute all apps")


def s_unmute_all(is_ru: Bool) -> String:
    return tr(is_ru, "Включить все приложения", "Unmute all apps")


def s_reset_routing(is_ru: Bool) -> String:
    return tr(is_ru, "Сбросить привязку устройств", "Reset app device routing")


def s_show_hidden(is_ru: Bool) -> String:
    return tr(is_ru, "Показывать скрытые", "Show hidden apps")


def s_curve_label(curve: Int32, is_ru: Bool) -> String:
    if curve == 1:
        return String("Log")
    if curve == 2:
        return String("Cubic")
    return String("Lin")
