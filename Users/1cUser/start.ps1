# Версия файла: 26.49.1 от 03.12.2026
# Название файла: start.ps1
# Запуск экземпляра OpenCode 1Cuser на 192.168.1.69:4098.
# Пароль читается из password.txt рядом со скриптом; в репозиторий не попадает.
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:OPENCODE_DB = Join-Path $root "opencode.db"
$env:OPENCODE_CONFIG_DIR = Join-Path $root "config"
$env:OPENCODE_SERVER_PASSWORD = (Get-Content (Join-Path $root "password.txt") -Raw).Trim()
& "C:\Users\gaa80\AppData\Roaming\ai.opencode.desktop\cli\2.4.3-x64\opencode-cli.exe" serve --hostname 192.168.1.69 --port 4098 *> (Join-Path $root "logs\server.log")

# Краткое описание функционала файла:
# Запускает отдельный экземпляр OpenCode для консоли программиста: своя база и конфиг,
# пароль из password.txt, прослушивание только 192.168.1.69:4098, лог в logs\server.log.
