# Инструкция для ИИ-агентов (разработка): GOST — генератор отчётов по ГОСТ

Портативный генератор лабораторных отчётов: `Markdown → DOCX + PDF`.
Один `GOST.exe` (C# WPF, .NET Framework 4.8, `x64`) — GUI на двойной клик и CLI для агентов.
Движок: `internal\build_gost.ps1` + `add_titlepage.py` + `export_word_pdf.ps1`.
Папку можно переносить на любой ПК с Win10/11 целиком — всё встроено
(`internal\bin\pandoc.exe`, `internal\python\`, шаблон, эмблема).

## GOST.exe — два режима

**Без аргументов** → GUI (тёмная тема, одна страница, тип WinExe — при
запуске из проводника консольное окно не мигает). Порядок блоков:
«Источник отчёта» (кнопки «Собрать из буфера обмена» и «Выбрать файл…»,
зона перетаскивания; выбор файла и дроп запускают сборку автоматически) →
«Результат» (появляется после сборки: пути, кнопки «Открыть DOCX»/
«Открыть PDF»/«Открыть папку») → «Параметры сборки» (галки «Также собрать PDF» и «Вставлять титульный лист» —
состояние обеих галок сохраняется в `gost-settings.json`: ключ `pdf` и
`titlepage.enabled`; селектор «Стиль оформления» — ключ `style`, `gost`|`alt`) → спойлер «Настройки титульного листа»
(поля + профили: «Загрузить», «Сохранить в профиль», «Удалить», «Применить к сборке»).
Подвал — «GOST · v<версия>» (версия берётся из AssemblyVersion).

**С аргументами** → CLI (вывод в родительскую консоль, блок не отсоединяется):

```
GOST.exe build --input <путь.md> [--no-pdf] [--no-titlepage] [--out <папка>] [--json]
GOST.exe build --clipboard [--no-pdf] [--no-titlepage] [--out <папка>] [--json]
GOST.exe build ... [--result <файл.json>] [--profile <имя>] [--style gost|alt]
GOST.exe check <файл.md> [--json]             # быстрый линтер перед сборкой
GOST.exe settings show
GOST.exe settings set <ключ> <значение>        # напр. titlepage.work_title "Лаб. №4"
GOST.exe settings profiles                     # список профилей
GOST.exe settings use <имя>                    # применить профиль к gost-settings.json
GOST.exe settings delete <имя>                 # удалить профиль
GOST.exe doctor                                # 10 проверок окружения
GOST.exe version
GOST.exe help
```

> **WinExe и перехват вывода.** exe оконного типа: ОС не создаёт консоль при
> запуске из Explorer (поэтому нет мигания при старте), но из
> cmd/powershell процесс не ждут: `$LASTEXITCODE` не выставляется, а
> перенаправление `>` может дать пустой файл (гонка наследования хендлов).
> Агенту перехватывай вывод явно:
> `Start-Process GOST.exe -ArgumentList 'build','--input','отчет.md','--json'
> -Wait -PassThru -RedirectStandardOutput out.json` — код выхода в
> `$p.ExitCode`, stdout в файле.

### Коды выхода CLI

| код | смысл |
|-----|-------|
| 0   | DOCX собран (PDF — если запрошен и Word есть) |
| 1   | ошибка сборки (pandoc/титульник/Word) |
| 2   | ошибка аргументов или окружения |

У `check` свои коды: 0 — замечаний нет, 1 — найдены ошибки/предупреждения,
2 — ошибка аргументов (нет файла и т.п.). `--result <файл.json>` в `build`
пишет тот же JSON, что и `--json`, прямо в файл — для агентов это основной
способ получить результат, без перехвата stdout WinExe.

### --json (машиночитаемый результат, печатается в stdout)

```json
{"ok": true, "docx": "...\\otchet_....docx", "pdf": "...\\otchet_....pdf",
 "pdf_requested": true, "warnings": [], "log": "...\\internal\\last_run.log"}
```

`ok=false` ⇒ код 1. `pdf` пуст при `--no-pdf` или отсутствии Word (тогда DOCX
всё равно собран, код 0; оглавление в DOCX помечено dirty — обновится при
открытии в Word или вручную Ctrl+A → F9).

## Файлы папки

- `GOST.exe` — оболочка (GUI + CLI).
- `gost-settings.json` — плоские настройки титульного листа (блок `titlepage`:
  `enabled`, `work_title`, `discipline`, `teacher`, `student`, `group`, `city`,
  `year`, `header1..header4`, `institute`, `department`, `emblem`) + `toc_title`.
  `toc_title` всегда «СОДЕРЖАНИЕ»: заголовок оглавления фиксирован, в GUI не
  настраивается; ключ должен присутствовать в json (движок без него падает,
  GUI дописывает его сам при «Применить к сборке»).
  GUI и `settings set` пишут именно сюда; агенты всегда видят плоский json.
- `gost-profiles.json` — профили титульного листа (`active` + массив профилей).
  GUI материализует профиль в плоские поля; `settings use` — то же из CLI.
- `internal\build_gost.ps1` — движок. Параметры: `-InputFile`, `-FromClipboard`,
  `-NoPdf`, `-NoTitlepage`, `-Style <gost|alt>`, `-ResultJson <путь>` (пишет тот же JSON, что и `--json`),
  `-SettingsFile <путь>` (копия настроек для `--profile`; без него — обычный
  `gost-settings.json`).
- `internal\gost-template-alt.docx`, `internal\alt-post.py` — альтернативный стиль:
  образец для pandoc (узкие поля, цветные заголовки с новой страницы, журналные
  таблицы, нумерация справа внизу без номера на титуле) и пост-обработка таблиц
  (cantSplit, повтор шапки, зебра, вертикальное центрирование). Лапки „…" → "…"
  делает `gost-clean.lua` при `GOST_STYLE=alt`.
- `internal\last_run.log` — лог последнего запуска (UTF-8 без BOM).
- `result_docx\`, `result_pdf\` — выходы; имя `otchet_ГГГГ-ММ-ДД_ЧЧ-ММ-СС`.
- `src\` — исходники GUI: `GOST.csproj`, `App.xaml(.cs)`, `MainWindow.xaml(.cs)`,
  `Core.cs`, `build_exe.ps1` (сборка), `make_icon.ps1` (иконка).
- `test_report.md` — пример отчёта для Smoke-теста; `images\` — его картинки.
- `tests\smoke.ps1` — приёмочный smoke-тест (UTF-8 с BOM): version, doctor,
  сборки с титульником/без, `--result`, `--profile`, settings с откатом, линтер.
  Запуск: `powershell -NoProfile -ExecutionPolicy Bypass -File tests\smoke.ps1`.
  Вызывается из `release.ps1` перед паковкой; гоняется в CI на каждый push/PR.
- `.github\workflows\ci.yml` — CI (windows-latest): fetch-deps → build_exe → smoke.

Пересборка exe: `powershell -NoProfile -ExecutionPolicy Bypass -File src\build_exe.ps1`
(системный MSBuild v4.0.30319; `OutputType=WinExe`, `PlatformTarget=x64`; предупреждение
`MSB3644` безвредно).

## Правила Markdown (как в C:\GOST)

Отчёт начинается сразу с тела. `#` — разделы («# 1. ...»), `##` — подразделы,
`###` — пункты. Оглавление — 3 уровня, заголовок всегда «СОДЕРЖАНИЕ».

- **Рисунки.** PNG рядом с md (напр. `images/`); подпись в alt-тексте по ГОСТ:
  `![Рисунок 1. — Заголовок](images/fig1.png){width=85%}`. Ненайденный PNG не
  роняет сборку (WARNING).
- **Таблицы.** Только pipe-таблицы; подпись строкой ПЕРЕД таблицей с двоеточия:
  `: Таблица 1. — Заголовок`. Первая строка — заголовки, сразу разделитель
  `|:---|:---|`. Лишних строк над заголовком быть не должно.
- **Формулы.** `\[ ... \]` и `\( ... \)`; одинарные `$...$` — не математика.
- **Запрещено:** `---`/`***`/`___`, YAML-шапка, титульник в md.

## Подводные камни

- Кириллица — только файловыми инструментами в UTF-8; в CLI-однострочники не
  передавать. `build_gost.ps1` держать чистым ASCII (русские строки в json).
- Logs читать из файла, не из stdout консоли (cp866).
- `--out` копирует готовые файлы в указанную папку; если папка совпадает с
  `result_docx`, копирование пропускается (без предупреждения).
- PDF через Word COM с таймаутом 120 с; без Word — DOCX + предупреждение.
- `internal\input.md` — устаревший пример, не ориентир.

## Чек-лист агента перед сдачей

- [ ] md без YAML/титульника, заголовки пронумерованы вручную.
- [ ] `gost-settings.json` (или профиль) обновлён под работу.
- [ ] PNG на месте, подписи «Рисунок N. — ...» + `{width=85%}`.
- [ ] Таблицы: подпись `: Таблица N. — ...`, одна строка-разделитель.
- [ ] Сборка без WARNING о картинках; коды выхода 0/1/2 соблюдены.
## Репозиторий и релизы

- GitHub: https://github.com/ElVenitos/GOST (ветка `main`), релизы — на странице Releases.
- Релиз: `powershell -NoProfile -ExecutionPolicy Bypass -File release.ps1 -Version X.Y.Z` — поднимает версию в AssemblyInfo,
  собирает exe, гоняет `tests\smoke.ps1` (упав — прерывает релиз), пакует `dist\GOST-<версия>-portable.zip`,
  ставит тег и создаёт GitHub-релиз через gh. Все внешние команды (`git`, `gh`, `robocopy`) проверяются по `$LASTEXITCODE`.
- CI: `.github\workflows\ci.yml` — на каждый push/PR: fetch-deps → сборка exe → `tests\smoke.ps1`.
- Сборка из исходников: `internal\fetch-deps.ps1` (докачает pandoc/python) + `src\build_exe.ps1`.
- Документация: `README.md` (витрина репо и краткое использование), `AGENT.md` (для ИИ-агентов),
  этот файл (для агентов-разработчиков).
