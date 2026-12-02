# Версия файла: 26.49.2 от 03.12.2026
# Название файла: create-shortcuts.ps1
# Создаёт ярлыки консоли OpenCode на рабочем столе текущего пользователя.
param(
    [ValidateSet("Ganov", "1cUser", "All")]
    [string]$Profile = "Ganov",
    [string]$CliPath = "H:\1CLink\CLI\opencode-console.ps1"
)

$ErrorActionPreference = "Stop"
$desktop = [Environment]::GetFolderPath("Desktop")
$ws = New-Object -ComObject WScript.Shell

# New-Shortcut: создаёт ярлык powershell.exe с запуском клиента для указанного профиля.
function New-Shortcut {
    param([string]$Name, [string]$Prof)
    $lnkPath = Join-Path $desktop "$Name.lnk"
    $lnk = $ws.CreateShortcut($lnkPath)
    $lnk.TargetPath = "powershell.exe"
    $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$CliPath`" -Profile $Prof"
    $lnk.WorkingDirectory = Split-Path $CliPath
    $lnk.IconLocation = "powershell.exe,0"
    $lnk.WindowStyle = 1
    $lnk.Description = "OpenCode Console ($Prof)"
    $lnk.Save()
    Write-Host ("создан: " + $lnkPath)
}

if ($Profile -eq "All" -or $Profile -eq "Ganov") { New-Shortcut -Name "OpenCode Ganov" -Prof "Ganov" }
if ($Profile -eq "All" -or $Profile -eq "1cUser") { New-Shortcut -Name "OpenCode 1cUser" -Prof "1cUser" }

# Краткое описание функционала файла:
# Создаёт на рабочем столе ярлыки запуска консольного клиента OpenCode для профилей
# Ganov и 1cUser; при первом запуске клиент спросит код и сохранит его через DPAPI.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — путь по умолчанию исправлен на H:\1CLink\CLI.
