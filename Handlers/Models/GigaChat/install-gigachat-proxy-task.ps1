# Версия файла: 26.50.3 от 07.12.2026
# Название файла: install-gigachat-proxy-task.ps1
# Один раз создаёт задачи GigaChatProxy (gpt2giga, основной) и GigaChatWatchdog
# (проверка здоровья и автоматическое включение резервного Node-прокси).
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$dir = "C:\AI_Work\1CLink\Handlers\Models\GigaChat"
$start = Join-Path $dir "start-gigachat-proxy.ps1"
$watchdog = Join-Path $dir "gigachat-watchdog.ps1"
$envFile = Join-Path $dir ".env"
if (-not (Test-Path $envFile)) { Copy-Item (Join-Path $dir ".env.example") $envFile; Write-Host "создан .env из шаблона" }
if (-not (Test-Path $start)) { Write-Host "Не найден $start" -ForegroundColor Red; exit 1 }
New-Item -ItemType Directory -Force -Path (Join-Path $dir "logs") | Out-Null

# Остановить прежние задачи и процессы.
foreach ($t in @("GigaChatProxy", "GigaChatWatchdog")) {
    try { Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue } catch { }
}
Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match 'gigachat-proxy\.js' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='python.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match 'gpt2giga' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 2

$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)

# Основной прокси: gpt2giga при старте машины.
$actionMain = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$start`"" -WorkingDirectory $dir
$triggerMain = New-ScheduledTaskTrigger -AtStartup
Register-ScheduledTask -TaskName "GigaChatProxy" -Action $actionMain -Trigger $triggerMain `
    -Principal $principal -Settings $settings -Force | Out-Null

# Сторож: при старте и далее каждую минуту.
$actionWatch = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$watchdog`"" -WorkingDirectory $dir
$t1 = New-ScheduledTaskTrigger -AtStartup
$t2 = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) `
    -RepetitionInterval (New-TimeSpan -Minutes 1) -RepetitionDuration (New-TimeSpan -Days 3650)
Register-ScheduledTask -TaskName "GigaChatWatchdog" -Action $actionWatch -Trigger @($t1, $t2) `
    -Principal $principal -Settings $settings -Force | Out-Null

Enable-ScheduledTask -TaskName "GigaChatProxy" | Out-Null
Start-ScheduledTask -TaskName "GigaChatProxy"
Start-ScheduledTask -TaskName "GigaChatWatchdog"
Start-Sleep -Seconds 12

try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:4190/health" -UseBasicParsing -TimeoutSec 5
    Write-Host ("GigaChatProxy отвечает, HTTP " + $r.StatusCode) -ForegroundColor Green
} catch {
    Write-Host ("Прокси пока не отвечает: " + $_.Exception.Message) -ForegroundColor Yellow
    & $watchdog
}

Write-Host "Дальше: заполни GIGACHAT_CREDENTIALS в .env и перезапусти задачу GigaChatProxy."
Write-Host "Возврат с резерва на gpt2giga: powershell -File `"$dir\use-gpt2giga.ps1`""

# Краткое описание функционала файла:
# Создаёт задачи GigaChatProxy (gpt2giga, SYSTEM, при старте) и GigaChatWatchdog
# (каждую минуту), запускает их и проверяет /health на 127.0.0.1:4190.
#
# Лог изменений:
# 26.50.1 (07.12.2026) — первая версия (Node-прокси).
# 26.50.2 (07.12.2026) — основной прокси gpt2giga, добавлен сторож и резерв.
# 26.50.3 (07.12.2026) — запуск через start-gigachat-proxy.ps1 (лог в Logs\ГГГГММДД.log).
