# Версия файла: 26.49.4 от 04.12.2026
# Название файла: install-ocrst-watcher.ps1
# Один раз создаёт задачу OpenCodeRestartWatcher (SYSTEM, при старте), чтобы ocrst работал без UAC.
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"C:\AI_Work\1CLink\Handlers\Restart\ocrst-watch.cmd`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)

try { Stop-ScheduledTask -TaskName "OpenCodeRestartWatcher" -ErrorAction SilentlyContinue } catch { }
$me = $PID
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $me -and $_.CommandLine -and $_.CommandLine -match 'ocrst-watch\.(ps1|cmd)' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 1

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
# 26.49.2 (03.12.2026) — действие задачи указывает на Handlers\Restart\ocrst-watch.cmd.
# 26.49.3 (03.12.2026) — установщик не останавливает сам себя (фильтр по ocrst-watch.ps1/cmd).
# 26.49.4 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
