# Версия файла: 26.49.1 от 03.12.2026
# Название файла: install-ocrst-watcher.ps1
# Один раз создаёт задачу OpenCodeRestartWatcher (SYSTEM, при старте), чтобы ocrst работал без UAC.
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"C:\OpenCode\ChControl\ocrst-watch.cmd`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)

Register-ScheduledTask -TaskName "OpenCodeRestartWatcher" -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName "OpenCodeRestartWatcher"
Write-Host "OpenCodeRestartWatcher создан и запущен. ocrst работает без UAC."

# Краткое описание функционала файла:
# Создаёт задачу OpenCodeRestartWatcher от SYSTEM при старте машины, которая запускает
# ocrst-watch.cmd (наблюдатель restart.request). Нужна один раз.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
