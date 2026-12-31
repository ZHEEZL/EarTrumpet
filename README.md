# EarTrumpet Mojo

Нативная x64 переработка [EarTrumpet](https://github.com/File-New-Project/EarTrumpet) на **Mojo 1.4.0** с тонким C++/COM/Direct2D/DirectWrite мостом (`AudioBridge.dll`, ~137 КБ). Быстрый, лёгкий микшер громкости в трее Windows 10/11 без .NET/WPF и без телеметрии.

<p align="center">
  <img src="docs/flyout-dark.png" alt="Компактный flyout (тёмная тема)" width="390">
  &nbsp;&nbsp;
  <img src="docs/flyout-light.png" alt="Компактный flyout (светлая тема)" width="390">
</p>

<p align="center">
  <img src="docs/flyout-expanded.png" alt="Раскрытый flyout со всеми устройствами (↓)" width="390">
</p>

---

## Что нового по сравнению со старым EarTrumpet 2.3.0.0

| | Старый EarTrumpet (2.3.0.0) | EarTrumpet Mojo (1.2.0) |
| --- | --- | --- |
| Рантайм | x86, .NET Framework 4.6.2, WPF | Нативный x64 Mojo 1.4.0 + Direct2D/DirectWrite |
| Память в фоне (трей) | ~45–80+ МБ | **~21 МБ** Working Set |
| CPU в простое | Периодические пробуждения | **0.0%** (таймер выключен при скрытом окне) |
| GPU (гибридные ноутбуки) | Software WPF | Software Direct2D — **0% пробуждения dGPU** |
| Утечка в пик-метрах | `AllocHGlobal` без `FreeHGlobal` | Исправлено (стековый буфер) |
| Телеметрия | Bugsnag | Отсутствует |
| Микрофоны | Нет во flyout | Вкладка **Микрофон** + отдельный хоткей mute |
| Все устройства | Отдельное окно | Раскрываются прямо во flyout кнопкой **`↓`** |
| Поиск приложений | Нет | Есть (`Ctrl+F`, кириллица + латиница) |
| Индикация уровня | Только `0–100` | Настраивается: `0–100` (по умолч.), `dB (изм.)`, `Всегда dB` |
| Правила приложений | Нет | Закрепить, скрыть, запомнить громкость/mute/устройство |
| Кривые громкости | Linear / Log | `Lin`, `Log` (`5.757`), `Cubic` (`x^2.4`) |

---

## Быстрый старт (готовый релиз)

### Вариант 1 — Установщик Windows (рекомендуется)
1. Скачай `EarTrumpetMojo-v1.2.0-win-x64-Setup.exe` из [Releases](https://github.com/ZHEEZL/EarTrumpet/releases) (и при желании сверь `.sha256`).
2. Запусти установщик — по умолчанию ставится для текущего пользователя (`%LOCALAPPDATA%\Programs\EarTrumpetMojo`) без запроса UAC, умеет мягко обновлять запущенную версию, добавляет ярлыки, автозапуск и стандартное удаление через Windows.

### Вариант 2 — Портативный архив
1. Скачай `EarTrumpetMojo-v1.2.0-win-x64.zip` из [Releases](https://github.com/ZHEEZL/EarTrumpet/releases) (и при желании сверь `.sha256`).
2. Распакуй в любую удобную папку (поддерживаются пробелы и кириллица в пути).
3. Запусти `EarTrumpetMojo.exe`.
4. *(Опционально)* В **Настройках** включи **«Запуск вместе с Windows»** и отключи автозапуск старого EarTrumpet в Диспетчере задач.

> Настройки и правила приложений сохраняются в `%APPDATA%\EarTrumpetMojo\config.ini`.
> Сборка нацелена на универсальный **x86-64 (SSE2)** — работает на процессорах Intel и AMD. На совсем чистой Windows без VC++ библиотек может понадобиться **Microsoft Visual C++ Redistributable 2015–2022 (x64)** (`VCRUNTIME140.dll`, `VCRUNTIME140_1.dll`, `MSVCP140.dll`).

---

## Возможности

- **Единый Flyout без лишнего окна микшера**
  - Вкладки **Воспроизведение** и **Микрофон** прямо в окне.
  - Кнопка **`↓`** раскрывает список всех устройств активной вкладки (и их приложений) в том же компактном окне `400 px`, без дублирующего отдельного микшера.
- **Точные фейдеры и индикация**
  - Насечки шкалы `25 / 50 / 75%`, моноширинные табличные числа (`Cascadia Mono`).
  - Сглаженные стерео пик-метры L/R с peak-hold (0.65 с); перерисовка пропускается при тишине.
  - Три кривые громкости: `Lin`, `Log` (EarTrumpet `CURVE_FACTOR = 5.757`), `Cubic` (`x^2.4`).
  - Выбор индикации в Настройках: `0–100` (по умолчанию), `dB (изм.)` или `Всегда dB`.
- **Управление и автоматизация**
  - Адаптивное колёсико мыши: 2% обычно, 4–5% при быстрой прокрутке, **1% с `Shift`**. Работает над иконкой в трее, над любым фейдером и опционально глобально.
  - ПКМ по приложению: mute/unmute, баланс L/R, перенаправление на другое устройство (`IAudioPolicyConfigFactory`), закрепление сверху, скрытие, сохранение правила (автовосстановление громкости/mute/устройства), переход к файлу.
  - 8 настраиваемых глобальных хоткеев (Flyout, Настройки, mute вывода/микрофона, громкость ±, абсолютная громкость ±).
- **Интерфейс под Windows 10/11**
  - Темы **Авто / Тёмная / Светлая** (матовая графитовая палитра, фосфорно-зелёный индикатор основного устройства и сигнала).
  - Режимы фона **Acrylic / Mica / Сплошной**.
  - Иконка в трее: системные иконки `SndVolSSO.dll` с перекраской под тему, цифровой бейдж `%` или классическая иконка EarTrumpet.
  - Локализация **RU / EN** (автоопределение языка Windows или выбор в Настройках).

---

## Горячие клавиши во Flyout

| Клавиша / действие | Эффект |
| --- | --- |
| `Ctrl+F` *(или просто печатай)* | Поиск приложений |
| `Ctrl+M` | Mute / unmute устройства на активной вкладке |
| `Esc` | Очистить поиск → закрыть flyout |
| Средний клик | Mute / unmute устройства или приложения |
| `Shift` + колёсико | Точная регулировка по `1%` |

---

## Флаги командной строки

```cmd
EarTrumpetMojo.exe --dump
EarTrumpetMojo.exe --smoke-ui out.bmp [--expanded] [--recording] [--light]
```

- `--dump` — диагностический отчёт в stdout (сборка Windows, Working Set RAM, устройства вывода/записи, громкость, dB, активные сессии и PID).
- `--smoke-ui` — рендерит кадр flyout в BMP без показа окна.

---

## Сборка из исходников

Требования:
- Windows 10/11 x64
- Visual Studio C++ Build Tools (x64) и Windows SDK
- Локальный нативный компилятор Mojo 1.4.0 для Windows x64 (пути настраиваются в начале `build.cmd`)

```cmd
build.cmd
powershell -ExecutionPolicy Bypass -File package.ps1 -Version 1.2.0
```

`build.cmd` собирает `dist\AudioBridge.dll`, `dist\EarTrumpetMojo.exe` с `--target-cpu x86-64` (SSE2, совместимо с Intel и AMD), копирует runtime DLL и запускает модульные тесты (`tests\test_core.mojo`, включая проверку размеров всех C-ABI структур).
`package.ps1` упаковывает переносимый архив `release\EarTrumpetMojo-v1.2.0-win-x64.zip` + `.sha256` и автоматически проверяет распаковку и `--dump` из временной папки с пробелами и кириллицей.
`.github/workflows/installer.yml` автоматически собирает Windows-установщик `EarTrumpetMojo-v1.2.0-win-x64-Setup.exe` + `.sha256` через Inno Setup 6 при публикации релиза (или ручном запуске workflow) и прикрепляет его к GitHub Release.

---

## Структура репозитория

```text
src/
  main.mojo         Контроллер, event loop, трей, хоткеи, меню, CLI
  ui_layout.mojo    Layout компактного/раскрытого flyout, hit-test, палитра
  audio_math.mojo   Кривые громкости, dB, баллистика пик-метров, шаг колёсика
  model.mojo        Устройства, группировка сессий, сортировка, поиск (ASCII + кириллица)
  config.mojo       Чтение/сохранение %APPDATA%\EarTrumpetMojo\config.ini и правил
  i18n.mojo         Локализация RU / EN
  bridge.mojo       Типизированная FFI-обёртка над AudioBridge.dll (OwnedDLHandle)
  types.mojo        C-ABI структуры и константы
native/
  bridge_abi.h      Общий C ABI контракт
  audio_core.cpp    Core Audio (COM, callbacks, routing, policy config, стековые пик-метры)
  ui_renderer.cpp   Direct2D/DirectWrite software-рендер, трей, тёмные меню, окно настроек
  AudioBridge.cpp   Жизненный цикл, очередь событий, DPI, автозапуск, системные утилиты
tests/
  test_core.mojo    Модульные тесты ядра и сверка размеров C-ABI структур
assets/             Иконки приложения (Dark / Light)
installer/          Скрипт Inno Setup 6, генератор и HiDPI-графика установщика
.github/workflows/  GitHub Actions workflow сборки и проверки .exe установщика
docs/               Скриншоты для README
build.cmd           Сборка и запуск тестов
package.ps1         Упаковка и проверка портативного релиза
```

---

## Лицензия и благодарности

Распространяется под лицензией [MIT](LICENSE).
Форк основан на оригинальном проекте [EarTrumpet](https://github.com/File-New-Project/EarTrumpet) — старый C#/.NET код сохранён в истории git, а рабочая ветка полностью переведена на Mojo 1.4.0.
