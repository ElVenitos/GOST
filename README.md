# GOST — генератор отчётов по ГОСТ (Portable)

[![Release](https://img.shields.io/github/v/release/ElVenitos/GOST?label=release)](../../releases)
![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D6)
![.NET](https://img.shields.io/badge/.NET%20Framework-4.8-512BD4)
![Портативно](https://img.shields.io/badge/portable-yes-brightgreen)

**GOST** — портативный генератор лабораторных отчётов по ГОСТ: пишешь в
Markdown — получаешь готовый **DOCX** и **PDF** с титульным листом,
оглавлением и оформлением по ГОСТ. Одно окно с тёмной темой **или** одна
команда в терминале. Установка не требуется: распаковал папку —
работает; папку можно переносить на любой ПК с Windows 10/11.

![Окно программы](docs/screenshot.png)

## Возможности

- **GUI в одно окно**: файл или буфер обмена, перетаскивание .md, кнопки
  «Открыть DOCX/PDF/папку», таймер сборки.
- **Титульный лист** по ГОСТ: вуз, институт, кафедра, дисциплина,
  преподаватель, студент, группа, город, год, эмблема; **профили** заготовок.
- **Оглавление** (3 уровня, заголовок «СОДЕРЖАНИЕ»), нумерованные разделы.
- **Рисунки, таблицы и формулы** по правилам ГОСТ (подписи, `{width=…}`).
- **CLI для скриптов и ИИ-агентов**: `build`, `settings`, `doctor`,
  машинный вывод `--json`, коды выхода 0/1/2.
- **Диагностика** `doctor`: 10 проверок окружения (pandoc, python, Word…).

## Установка

1. Скачай последний релиз: **Releases → `GOST-<версия>-portable.zip`**.
2. Распакуй в любую папку (например `C:\GOST`).
3. Двойной клик по **GOST.exe**.

Ничего ставить не нужно: pandoc и Python встроены в папку.
Для PDF нужен установленный **MS Word** (без него соберётся DOCX).

## Использование

Кратко (полная шпаргалка — `КАК_ПОЛЬЗОВАТЬСЯ.txt` в папке):

1. Напиши отчёт в Markdown: тело без титульника и YAML (`# 1. …`, `## 1.1. …`).
2. Открой GOST.exe, выбери файл (или скопируй текст и «Собрать из буфера
   обмена», или перетащи .md в окно).
3. Заполни спойлер «Настройки титульного листа» (или загрузи профиль).
4. Забери DOCX/PDF из `result_docx\` и `result_pdf\`.

Командная строка:

```
GOST.exe build --input отчёт.md [--no-pdf] [--no-titlepage] [--json]
GOST.exe build --clipboard [--no-pdf] [--json]
GOST.exe settings show | set ключ значение | profiles | use имя | delete имя
GOST.exe doctor
GOST.exe version
```

## Для ИИ-агентов

Есть готовый документ **[`AGENT.md`](AGENT.md)**: что это, как установить,
как собирать отчёты и **готовый промпт**, который можно передать любому
агенту (ChatGPT/Claude/Codex…) — он сам поставит программу и будет
пользоваться ею.

## Сборка из исходников

```
git clone https://github.com/ElVenitos/GOST
cd GOST
powershell -NoProfile -ExecutionPolicy Bypass -File internal\fetch-deps.ps1   # pandoc + python
powershell -NoProfile -ExecutionPolicy Bypass -File src\build_exe.ps1         # GOST.exe
```

## Релизы

`powershell -NoProfile -ExecutionPolicy Bypass -File release.ps1 -Version 1.0.1`
— поднимет версию, соберёт exe, упакует portable-архив, поставит тег и
создаст GitHub-релиз (нужен [`gh`](https://cli.github.com) с авторизацией).

## License

MIT — см. [LICENSE](LICENSE).