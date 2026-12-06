# Версия файла: 26.50.1 от 07.12.2026
# Название файла: start-gigachat-proxy.ps1
# Запускает gpt2giga, направляя его файловый лог в общий лог текущего дня.
$ErrorActionPreference = "Continue"

$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$logDir = "C:\AI_Work\1CLink\Logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

# gpt2giga пишет свой лог в отдельный файл; подставляем файл текущего дня.
$env:GPT2GIGA_LOG_FILENAME = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$exe = Join-Path $dir ".venv\Scripts\gpt2giga.exe"
& $exe --env-path (Join-Path $dir ".env")

# Краткое описание функционала файла:
# Формирует путь к общему дневному логу Logs\ГГГГММДД.log, передаёт его gpt2giga
# через GPT2GIGA_LOG_FILENAME и запускает прокси с настройками из .env.
#
# Лог изменений:
# 26.50.1 (07.12.2026) — первая версия.
