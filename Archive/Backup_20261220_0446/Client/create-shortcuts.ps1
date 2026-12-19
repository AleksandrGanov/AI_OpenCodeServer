# Версия файла: 26.50.1 от 09.12.2026
# Название файла: create-shortcuts.ps1
# Создаёт ярлыки консоли OpenCode на рабочем столе текущего пользователя.
param(
    [ValidateSet("Ganov", "1cUser", "All")]
    [string]$Profile = "Ganov",
    [string]$CliPath = "H:\1CLink\CLI\opencode-console.ps1",
    [string]$DesktopPath = ""
)

$ErrorActionPreference = "Stop"
$logDir = "H:\1CLink\CLI\Logs"
if (-not (Test-Path "H:\1CLink\CLI")) { $logDir = Join-Path $PSScriptRoot "Logs" }

# Write-Log: пишет строку в общий дневной лог Logs\yyyyMMdd.log.
function Write-Log {
        param([string]$Message, [string]$Level = "INFO")
    if (-not $script:LogCleaned) { $script:LogCleaned = $true; Get-ChildItem $logDir -Filter "*.log" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force -ErrorAction SilentlyContinue }
    try {
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
        $file = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
        $line = "{0} [{1}] [{2}] {3}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), "Client", $Level, $Message
        Add-Content -Path $file -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch { }
}

trap {
    Write-Log ("FATAL: " + $_.Exception.ToString()) "ERROR"
    Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

Write-Log "старт ярлыков: профиль=$Profile; клиент=$CliPath; пользователь=$env:USERNAME"
if (-not (Test-Path $CliPath)) { throw "Не найден клиент: $CliPath" }

# Единые параметры консоли: записываем в реестр до первого запуска, чтобы окно сразу открылось нужным.
$defaults = Join-Path (Split-Path $CliPath) "console-defaults.ps1"
if (Test-Path $defaults) { . $defaults; Set-ConsoleRegistryPrefs; Write-Log "параметры консоли записаны в HKCU\Console" }
else { Write-Log "console-defaults.ps1 не найден" }

$desktop = if ($DesktopPath) { $DesktopPath } else { [Environment]::GetFolderPath("Desktop") }
if (-not (Test-Path $desktop)) { throw "Не найден рабочий стол: $desktop" }
$ws = New-Object -ComObject WScript.Shell

# New-Shortcut: создаёт ярлык powershell.exe с запуском клиента для указанного профиля.
function New-Shortcut {
    param([string]$Name, [string]$Prof)
    $lnkPath = Join-Path $desktop "$Name.lnk"
    $lnk = $ws.CreateShortcut($lnkPath)
    $lnk.TargetPath = "powershell.exe"
    $lnk.Arguments = "-NoExit -NoProfile -ExecutionPolicy Bypass -File `"$CliPath`" -Profile $Prof"
    $lnk.WorkingDirectory = Split-Path $CliPath
    $lnk.IconLocation = "powershell.exe,0"
    $lnk.WindowStyle = 1
    $lnk.Description = "OpenCode Console ($Prof)"
    $lnk.Save()
    Write-Log ("ярлык: " + $lnkPath)
    Write-Host ("создан: " + $lnkPath)
}

if ($Profile -eq "All" -or $Profile -eq "Ganov") { New-Shortcut -Name "OpenCode Ganov" -Prof "Ganov" }
if ($Profile -eq "All" -or $Profile -eq "1cUser") { New-Shortcut -Name "OpenCode 1cUser" -Prof "1cUser" }
Write-Log "готово"

# Краткое описание функционала файла:
# Создаёт на рабочем столе ярлыки запуска консольного клиента OpenCode для профилей
# Ganov и 1cUser; при первом запуске клиент спросит код и сохранит его через DPAPI.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — путь по умолчанию исправлен на H:\1CLink\CLI.
# 26.49.3 (03.12.2026) — логирование в H:\1CLink\CLI\Logs.
# 26.49.4 (03.12.2026) — ярлык запускает PowerShell с -NoExit: окно остаётся после выхода.
# 26.49.5 (03.12.2026) — параметр -DesktopPath для создания ярлыка на чужом рабочем столе.
# 26.49.6 (03.12.2026) — перед созданием ярлыка пишутся единые параметры консоли в HKCU\Console.
# 26.49.7 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.8 (04.12.2026) - лог: ГГГГММДД.log.
