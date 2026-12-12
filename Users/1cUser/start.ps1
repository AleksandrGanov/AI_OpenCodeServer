# Версия файла: 26.50.2 от 07.12.2026
# Название файла: start.ps1
# Запуск экземпляра OpenCode 1Cuser на 127.0.0.1:5098 (внутренний порт за привратником).
# Пароль читается из password.txt рядом со скриптом; в репозиторий не попадает.
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location "C:\"
$env:OPENCODE_DB = Join-Path $root "opencode.db"
$env:OPENCODE_CONFIG_DIR = Join-Path $root "config"
$env:OPENCODE_SERVER_PASSWORD = (Get-Content (Join-Path $root "password.txt") -Raw).Trim()
$logDir = Join-Path $root "logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ("server_" + (Get-Date).ToString("yyyyMMdd_HHmmss") + ".log")
Get-ChildItem $logDir -Filter "server_*.log" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -Skip 10 |
    Remove-Item -Force -ErrorAction SilentlyContinue
$env:GIGACHAT_API_KEY = "1clink-local"
& "C:\Users\gaa80\AppData\Roaming\ai.opencode.desktop\cli\2.5.1-x64\opencode-cli.exe" serve --hostname 127.0.0.1 --port 5098 *> $logFile

# Краткое описание функционала файла:
# Запускает отдельный экземпляр OpenCode для консоли программиста: своя база и конфиг,
# пароль из password.txt, прослушивание только 127.0.0.1:5098, лог в logs\server_<дата>.log.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — внутренний порт 5098 за привратником.
# 26.49.3 (03.12.2026) — отдельный файл лога на запуск (не блокируется прежним процессом).
# 26.50.1 (07.12.2026) — путь к opencode-cli 2.4.5 (обновлено наблюдателем).
# 26.50.2 (07.12.2026) — переменная GIGACHAT_API_KEY для провайдера gigachat.
