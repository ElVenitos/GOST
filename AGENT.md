# AGENT.md — GOST для ИИ-агентов

Краткая инструкция для ИИ-агентов по установке и использованию **GOST** — портативного генератора отчётов по ГОСТ (`Markdown -> DOCX + PDF`).
Репозиторий: `https://github.com/ElVenitos/GOST`

## 1. Устройство и зависимости

- `GOST.exe` — единый файл (GUI + CLI, `.NET Framework 4.8`, Windows 10/11, `WinExe`).
- Все основные инструменты встроены: `internal\bin\pandoc.exe`, `internal\python\`, шаблоны `internal\gost-template.docx`, `internal\gost.openxml`, `internal\gost-clean.lua`.
- Для генерации **PDF** используется установленный MS Word (через COM, таймаут 120 с). Если Word отсутствует — соберётся только DOCX, а в JSON вернётся предупреждение.

## 2. Установка и проверка

1. Скачай `GOST-*-portable.zip` из `https://github.com/ElVenitos/GOST/releases/latest` и распакуй (например, в `C:\GOST`).
2. Проверь установку (см. раздел 3 про перехват вывода `WinExe`):
   - `C:\GOST\GOST.exe version`
   - `C:\GOST\GOST.exe doctor --json` — все проверки кроме `ms word (PDF)` (если Word не установлен) должны быть `ok`.

## 3. Вызов CLI (важно для WinExe)

`GOST.exe` собран как `WinExe`, поэтому при обычном запуске из PowerShell/cmd процесс может не блокировать шелл, а `>` дать пустой файл.

**Способ 1 (предпочтительный для сборки):** флаг `--result <файл.json>` — результат кладётся прямо в файл, перехватывать stdout не нужно:

```powershell
C:\GOST\GOST.exe build --input report.md --no-pdf --result C:\tmp\res.json
Get-Content C:\tmp\res.json -Encoding UTF8   # тот же JSON, что и --json
```

**Способ 2 (универсальный):** перехват через `Start-Process`:

```powershell
$p = Start-Process C:\GOST\GOST.exe -ArgumentList 'build','--input','report.md','--json' -Wait -PassThru -RedirectStandardOutput out.json
$p.ExitCode            # 0 — успех, 1 — ошибка сборки, 2 — ошибка аргументов/окружения
Get-Content out.json -Encoding UTF8
```

Формат `--json`:
```json
{"ok": true, "docx": "...\\otchet_....docx", "pdf": "...\\otchet_....pdf", "pdf_requested": true, "warnings": [], "log": "...\\internal\\last_run.log"}
```

Основные команды:
- `build --input <файл.md>` / `build --clipboard` (флаги: `--no-pdf`, `--no-titlepage`, `--out <папка>`, `--json`, `--result <файл.json>`, `--profile <имя>`, `--style gost|alt`)
- `check <файл.md> [--json]` — быстрый линтер перед сборкой (кодировка, картинки, одиночные `$...$`, таблицы, незакрытые блоки кода). Коды: 0 — чисто, 1 — найдены проблемы, 2 — ошибка аргументов
- `--profile <имя>` в `build` — собрать с полями профиля, **не меняя** `gost-settings.json` (замена связке `settings use` + `build`)
- `settings show`
- `settings set <ключ> <значение>` (например: `settings set titlepage.work_title "Лабораторная работа №3"`)
- `settings profiles` / `settings use <имя>` / `settings delete <имя>`
- `doctor [--json]`
- `version`

Лог последнего запуска всегда пишется в `internal\last_run.log` (UTF-8 без BOM).

## 4. Правила Markdown для отчёта

- Сохраняй `.md` в **UTF-8**.
- Пиши только тело документа: без титульного листа, оглавления и YAML-шапки (`--- ... ---`).
- Заголовки нумеруй вручную: `# 1. ...`, `## 1.1. ...`, `### 1.1.1. ...` (в оглавление попадают 3 уровня).
- Рисунки: `![Рисунок 1. — Подпись](images/fig1.png){width=85%}`, изображения клади рядом с `.md`.
- Таблицы: только pipe-таблицы; подпись строкой **перед** таблицей в формате `: Таблица 1. — Заголовок`, далее строка заголовков и `|:---|:---|`.
- Формулы: блочные `\[ ... \]`, строчные `\( ... \)` (одиночные `$...$` не использовать).
- Горизонтальные разделители `---`, `***`, `___` не использовать (фильтр их удалит).

## 5. Титульный лист (`gost-settings.json`)

Ключи:
- `toc_title` — заголовок оглавления (по умолчанию `"СОДЕРЖАНИЕ"`).
- `titlepage.enabled` (`true`/`false`) — вставлять ли титульник.
- `titlepage.work_title`, `titlepage.discipline`, `titlepage.teacher`, `titlepage.student`, `titlepage.group`, `titlepage.institute`, `titlepage.department`, `titlepage.header1`..`header4`, `titlepage.city`, `titlepage.year`, `titlepage.emblem`.

## 6. Частые проблемы

| Симптом | Причина и решение |
|---------|-------------------|
| Пустой stdout при `>` | `GOST.exe` — `WinExe`. Используй `Start-Process -Wait -PassThru -RedirectStandardOutput` |
| `pdf` пуст в JSON | Нет MS Word или таймаут COM. DOCX при этом готов; при открытии в Word нажми `Ctrl+A` → `F9` для обновления оглавления |
| `WARNING` про картинки | Не найден PNG или неверный путь относительно `.md` / `internal\` |
| Кракозябры в консоли | Читай `internal\last_run.log` напрямую в UTF-8 |
| `doctor` падает на `pandoc`/`python` | Запусти `internal\fetch-deps.ps1` |
