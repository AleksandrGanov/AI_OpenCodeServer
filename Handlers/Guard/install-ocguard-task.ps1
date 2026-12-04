# Версия файла: 26.49.5 от 04.12.2026
# Название файла: install-ocguard-task.ps1
# Один раз создаёт задачу OCGguard: привратник консоли при старте машины (SYSTEM).
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"C:\AI_Work\1CLink\Handlers\Guard\OCGuard-start.cmd`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)

try { Stop-ScheduledTask -TaskName "OCGuard" -ErrorAction SilentlyContinue } catch { }
foreach ($port in @(4097, 4098, 4099)) {
    $pidFile = Join-Path $PSScriptRoot ("guard_" + $port + ".pid")
    if (Test-Path $pidFile) {
        $gpid = [int](Get-Content $pidFile -Raw).Trim()
        Stop-Process -Id $gpid -Force -ErrorAction SilentlyContinue
        Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    }
}
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match "OCGuard.ps1" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 2

Register-ScheduledTask -TaskName "OCGuard" -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName "OCGuard"
Write-Host "Задача OCGguard создана и запущена (порты 4097/4098/4099)."

# Краткое описание функционала файла:
# Создаёт задачу OCGguard от SYSTEM при старте машины, которая запускает
# OCGuard-start.cmd (привратники на 4197/4198/4199). Запускается один раз.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — OCGuard перенесён в Handlers\Guard.
# 26.49.3 (03.12.2026) — остановка прежних привратников по PID-файлам; порты 4097/4098/4099.
# 26.49.4 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
# 26.49.5 (04.12.2026) - путь задачи Handlers\Guard.
