# GOST — генератор отчётов по ГОСТ (Portable)

[![Release](https://img.shields.io/github/v/release/ElVenitos/GOST?label=release)](../../releases)
![CI](https://github.com/ElVenitos/GOST/actions/workflows/ci.yml/badge.svg)
![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D6)
![.NET](https://img.shields.io/badge/.NET%20Framework-4.8-512BD4)
![Портативно](https://img.shields.io/badge/portable-yes-brightgreen)

**GOST** — портативный генератор отчётов по ГОСТ: пишешь в Markdown — получаешь готовый **DOCX** и **PDF** с титульным листом, оглавлением и оформлением по ГОСТ. Работает через одно окно (GUI) или из терминала (CLI). Установка не требуется: распаковал папку и пользуешься.

![Окно программы](docs/screenshot.png)

## Возможности

- **GUI в одно окно**: сборка из файла, перетаскиванием `.md` или из буфера обмена; кнопки «Открыть DOCX / PDF / папку».
- **Титульный лист по ГОСТ**: все поля реквизитов, эмблема, **профили** заготовок (загрузка, сохранение, удаление) и автосохранение галки титульника.
- **Оформление по ГОСТ**: оглавление (3 уровня, «СОДЕРЖАНИЕ»), нумерованные разделы, подписи к рисункам и таблицам, формулы.
- **CLI для скриптов и ИИ-агентов**: `build`, `check` (быстрый линтер Markdown), `settings`, `doctor`, вывод `--json` и флаг `--result <файл.json>`, коды выхода `0 / 1 / 2`.
- **Диагностика (`doctor`)**: проверка встроенных `pandoc`, `python`, шаблонов и MS Word.

## Быстрый старт

1. Скачай последний архив **`GOST-<версия>-portable.zip`** из [Releases](../../releases/latest).
2. Распакуй в любую папку (например, `C:\GOST`).
3. Запусти **GOST.exe**.

Ничего дополнительно ставить не нужно (`pandoc` и `python` уже внутри). Для экспорта в **PDF** нужен установленный **MS Word** (без него соберётся только DOCX).

## Для ИИ-агентов

Если пользуешься ИИ-агентом с доступом к терминалу (Codex, Claude Code, Antigravity и т.п.), просто отправь ему этот промпт — он сам скачает программу, проверит её работу и запомнит для будущих отчётов:

```text
Установи мне утилиту GOST для генерации отчётов по ГОСТ из Markdown:
1. Скачай последний portable-архив (GOST-*-portable.zip) с https://github.com/ElVenitos/GOST/releases/latest и распакуй в C:\GOST.
2. Проверь работу командами (перехватывая вывод через Start-Process -Wait -PassThru -RedirectStandardOutput, т.к. это WinExe):
   - C:\GOST\GOST.exe version
   - C:\GOST\GOST.exe doctor --json
   Убедись, что окружение в порядке.
3. Прочитай C:\GOST\AGENT.md и запомни, что утилита GOST установлена в C:\GOST — используй её, когда я буду просить сделать отчёт или документ по ГОСТ.
```

Подробная памятка для агентов — в [`AGENT.md`](AGENT.md).

## Использование (кратко)

1. Напиши отчёт в Markdown (UTF-8): сразу тело без титульника и YAML (`# 1. ...`, `## 1.1. ...`).
2. Открой `GOST.exe`, выбери `.md`-файл (или перетащи его в окно / нажми «Собрать из буфера обмена»).
3. При необходимости заполни «Настройки титульного листа» или выбери профиль.
4. Готовые файлы появятся в `result_docx\` и `result_pdf\`.

Полная пользовательская инструкция — в [`КАК_ПОЛЬЗОВАТЬСЯ.txt`](КАК_ПОЛЬЗОВАТЬСЯ.txt).

Командная строка:

```powershell
GOST.exe build --input отчёт.md [--no-pdf] [--no-titlepage] [--out папка] [--json]
GOST.exe build --input отчёт.md [--result результат.json] [--profile имя]
GOST.exe check отчёт.md [--json]                # линтер перед сборкой
GOST.exe settings show | set <ключ> <значение> | profiles | use <имя> | delete <имя>
GOST.exe doctor [--json]
GOST.exe version
```

## Сборка из исходников и релиз

```powershell
git clone https://github.com/ElVenitos/GOST.git
cd GOST
powershell -NoProfile -ExecutionPolicy Bypass -File internal\fetch-deps.ps1   # pandoc + python
powershell -NoProfile -ExecutionPolicy Bypass -File src\build_exe.ps1         # GOST.exe
powershell -NoProfile -ExecutionPolicy Bypass -File tests\smoke.ps1           # приёмочный тест
```

Выпуск новой версии на GitHub (нужен [`gh`](https://cli.github.com)):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File release.ps1 -Version 1.0.1
```

## Лицензия

MIT — см. [LICENSE](LICENSE).
