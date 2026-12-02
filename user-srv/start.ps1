$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:OPENCODE_DB = Join-Path $root "opencode.db"
$env:OPENCODE_CONFIG_DIR = Join-Path $root "config"
$env:OPENCODE_SERVER_PASSWORD = (Get-Content (Join-Path $root "password.txt") -Raw).Trim()
& "C:\Users\gaa80\AppData\Roaming\ai.opencode.desktop\cli\2.4.3-x64\opencode-cli.exe" serve --hostname 192.168.1.69 --port 4097 *> (Join-Path $root "logs\server.log")
