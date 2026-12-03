# Версия файла: 26.49.2 от 04.12.2026
# Название файла: install-shim-task.ps1
# Создаёт задачу ConfasterShim (SYSTEM, при старте), слушает 4099.
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$script = "C:\AI_Work\1CLink\Handlers\Shim\Shim.ps1"
if (-not (Test-Path $script)) { Write-Host "Не найден $script" -ForegroundColor Red; exit 1 }

try { Stop-ScheduledTask -TaskName "ConfasterShim" -ErrorAction SilentlyContinue } catch { }
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match "Shim\.ps1" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 1

$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)

Register-ScheduledTask -TaskName "ConfasterShim" -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName "ConfasterShim"
Write-Host "Задача ConfasterShim создана и запущена (порт 4099)."

# Краткое описание функционала файла:
# Создаёт задачу ConfasterShim от SYSTEM при старте машины: запускает Shim.ps1
# (OpenAI-совместимый шим для Confaster на порту 4099).
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
