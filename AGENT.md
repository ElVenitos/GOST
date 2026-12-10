# AGENT.md — GOST для ИИ-агентов

Документ для ИИ-агентов (ChatGPT, Claude, Codex, локальные модели…),
которым можно доверить установку и использование программы **GOST** —
портативного генератора отчётов по ГОСТ (Markdown → DOCX + PDF).
Человеку-пользователю всё это не обязательно читать: ему достаточно
[готового промпта](#готовый-промпт-для-агента) ниже.

Репозиторий: `https://github.com/ElVenitos/GOST` (скачивай релизы и бери отсюда).

## 1. Что это

- `GOST.exe` — одно окно: GUI и CLI в одном исполняемом файле
  (.NET Framework 4.8, Win10/11).
- Внутри папки: `internal\bin\pandoc.exe`, `internal\python\` —
  все зависимости встроены, ничего ставить не нужно.
- PDF собирается через MS Word (COM). Нет Word — соберётся DOCX
  и предупреждение в JSON.
- Полная инструкция для людей: `КАК_ПОЛЬЗОВАТЬСЯ.txt`; для разработчика:
  `INSTRUCTION.md`.

## 2. Установка агента

Вариант А (релиз, рекомендуется):

1. Скачай `GOST-<версия>-portable.zip` из последнего релиза
   (`https://github.com/ElVenitos/GOST/releases/latest`).
2. Распакуй в `C:\GOST` (или любое другое место).
3. Проверь: `C:\GOST\GOST.exe version` и `C:\GOST\GOST.exe doctor`
   — все проверки должны быть OK.

Вариант Б (из исходников): `git clone`, затем
`internal\fetch-deps.ps1` (докачает pandoc и python) и
`src\build_exe.ps1` (соберёт GOST.exe).

## 3. CLI (как вызывать)

Программа оконного типа (WinExe): из cmd/powershell её не ждут и
`>` может дать пустой файл. **Всегда перехватывай так:**

```
$p = Start-Process C:\GOST\GOST.exe -ArgumentList 'build','--input','отчет.md','--json' -Wait -PassThru -RedirectStandardOutput out.json
$p.ExitCode        # 0 успех, 1 ошибка сборки, 2 ошибка аргументов/окружения
Get-Content out.json   # {"ok":true,"docx":"…","pdf":"…","warnings":[],"log":"…"}
```

Команды: `build --input <файл>|--clipboard`, `--no-pdf`, `--no-titlepage`,
`--out <папка>`, `--json`; `settings show|set <ключ> <значение>|profiles|
use <имя>|delete <имя>`; `doctor`; `version`.

Лог последнего запуска: `internal\last_run.log` (UTF-8).

## 4. Правила Markdown для отчёта

- Тело без титульного листа, оглавления и YAML-шапки — их добавит программа.
- Заголовки: `# 1. …`, `## 1.1. …`, `### 1.1.1. …` (нумерация вручную).
- Рисунки: `![Рисунок 1. — Заголовок](figures/fig1.png){width=85%}`,
  PNG рядом с .md.
- Таблицы: подпись строкой ПЕРЕД таблицей `: Таблица 1. — Заголовок`,
  затем заголовки и `|:---|:---|`.
- Формулы: `\[ … \]` и `\( … \)`; одиночные `$…$` не использовать.
- Horizontal-линии `---`, `***`, `___` не использовать.
- .md сохраняй в UTF-8.

## 5. Титульный лист

`gost-settings.json` в папке — плоские поля (`titlepage.work_title`,
`discipline`, `teacher`, `student`, `group`, `city`, `year`, `header1..4`,
`institute`, `department`, `emblem`, `enabled`). Меняй через
`GOST.exe settings set <ключ> <значение>`; заготовки — профили
(`settings use <имя>`).

## 6. Готовый промпт для агента

Скопируй этот блок, подставь своё задание — и отправь любому агенту
с доступом к терминалу:

```
Ты — мой ассистент с доступом к PowerShell. Поставь и используй программу
GOST — портативный генератор отчётов по ГОСТ (Markdown → DOCX/PDF).

1. Скачай последний релиз https://github.com/ElVenitos/GOST/releases/latest
   (файл GOST-*-portable.zip), распакуй в C:\GOST.
2. Проверь установку: C:\GOST\GOST.exe version и C:\GOST\GOST.exe doctor
   (все проверки должны быть OK; для PDF нужен MS Word).
3. Прочитай AGENT.md в папке GOST — там правила Markdown и способ вызова.
4. По заданию ниже напиши отчёт в .md (UTF-8), картинки — в figures\.
5. Настрой титульный лист командами GOST.exe settings set под мою работу.
6. Собери отчёт:
   $p = Start-Process C:\GOST\GOST.exe -ArgumentList 'build','--input',
   'отчет.md','--json' -Wait -PassThru -RedirectStandardOutput out.json
   Проверь $p.ExitCode = 0 и "ok": true в out.json.
7. Верни мне пути к DOCX/PDF и краткое резюме; при ошибке — прочитай
   internal\last_run.log и почини сам.

ЗАДАНИЕ: <вставь сюда тему/требования отчёта>
```

## 7. Частые проблемы

| Симптом | Что делать |
|---------|------------|
| Пустой stdout при `>` | это WinExe; перехватывай через `Start-Process -Wait -PassThru -RedirectStandardOutput` |
| `pdf` пуст в JSON | нет MS Word — DOCX собран; оглавление обновится при открытии (Ctrl+A → F9) |
| WARNING о картинках | нет PNG или неверный путь; положи файлы в `figures\` |
| Кириллица в логе «кракозябры» из консоли | читай `internal\last_run.log` файловым инструментом в UTF-8 |
| `doctor` red на python/pandoc | запусти `internal\fetch-deps.ps1` |