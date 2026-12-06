# Версия файла: 26.50.2 от 07.12.2026
# Название файла: start.ps1
# Запуск экземпляра OpenCode Confaster на 127.0.0.1:5099 (внутренний порт за привратником).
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
& "C:\Users\gaa80\AppData\Roaming\ai.opencode.desktop\cli\2.4.5-x64\opencode-cli.exe" serve --hostname 127.0.0.1 --port 5099 *> $logFile

# Краткое описание функционала файла:
# Запускает экземпляр OpenCode для Confaster: своя база и конфиг, пароль из password.txt,
# прослушивание только 127.0.0.1:5099, лог в logs\server_<дата>.log.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: порт 5099 за привратником.
# 26.49.2 (04.12.2026) — путь к opencode-cli 2.4.4 (обновлено наблюдателем).
# 26.49.3 (04.12.2026) — исправлена строка журнала без # (была синтаксическая ошибка).
# 26.50.1 (07.12.2026) — путь к opencode-cli 2.4.5 (обновлено наблюдателем).
# 26.50.2 (07.12.2026) — переменная GIGACHAT_API_KEY для провайдера gigachat.
