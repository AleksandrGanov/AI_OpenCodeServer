# Версия файла: 26.50.3 от 09.12.2026
# Название файла: gigachat-watchdog.ps1
# Сторожевой скрипт: проверяет /health на 127.0.0.1:4190. Пока gpt2giga отвечает —
# ничего не делает. Если основной прокси не отвечает, пытается его перезапустить,
# а при неудаче включает резервный Node-прокси на том же порту и отключает задачу
# GigaChatProxy, чтобы они не конфликтовали за порт.
param(
    [string]$Dir = "C:\AI_Work\1CLink\Handlers\Models\GigaChat",
    [string]$Url = "http://127.0.0.1:4190/health",
    [string]$LogDir = "C:\AI_Work\1CLink\Logs"
)

$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

# Write-Log: строка в общий дневной лог с меткой [GigaChatWatch] (правило 31).
function Write-Log {
        param([string]$Text)
    if (-not $script:LogCleaned) { $script:LogCleaned = $true; Get-ChildItem $LogDir -Filter "*.log" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force -ErrorAction SilentlyContinue }
    $line = "{0} [GigaChatWatch] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Text
    $file = Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")
    try { Add-Content -Path $file -Value $line -Encoding UTF8 -ErrorAction Stop } catch { }
}

# Get-Health: возвращает $null, если порт не отвечает; иначе объект с признаком резерва.
function Get-Health {
    try {
        $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
        if ($r.StatusCode -ne 200) { return $null }
        $fb = $false
        if ($r.Content) { try { $j = $r.Content | ConvertFrom-Json; if ($j.fallback -eq $true) { $fb = $true } } catch { } }
        return [pscustomobject]@{ Fallback = $fb }
    } catch { return $null }
}

# Get-FallbackProcess: процесс Node с нашим резервным прокси.
function Get-FallbackProcess {
    Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match 'gigachat-proxy\.js' }
}

# Stop-Primary: останавливает задачу и python-процессы gpt2giga, чтобы освободить порт.
function Stop-Primary {
    try { Stop-ScheduledTask -TaskName "GigaChatProxy" -ErrorAction SilentlyContinue } catch { }
    Get-CimInstance Win32_Process -Filter "Name='python.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match 'gpt2giga' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2
}

# Start-Fallback: запускает Node-прокси от текущего пользователя (задача идёт от SYSTEM).
function Start-Fallback {
    $node = "C:\Program Files\nodejs\node.exe"
    if (-not (Test-Path $node)) { $node = (Get-Command node.exe -ErrorAction SilentlyContinue).Source }
    Start-Process -FilePath $node -ArgumentList "`"$Dir\gigachat-proxy.js`"" -WorkingDirectory $Dir -WindowStyle Hidden
    Start-Sleep -Seconds 3
}

$health = Get-Health
$fallback = Get-FallbackProcess

if ($health -and -not $health.Fallback) {
    if ($fallback) { $fallback | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Write-Log "основной отвечает, резерв остановлен" }
    $task = Get-ScheduledTask -TaskName "GigaChatProxy" -ErrorAction SilentlyContinue
    if ($task -and $task.State -eq "Disabled") { Enable-ScheduledTask -TaskName "GigaChatProxy" | Out-Null }
    if ($task -and $task.State -ne "Running") { Start-ScheduledTask -TaskName "GigaChatProxy" }
    exit 0
}

if ($health -and $health.Fallback) {
    exit 0
}

Write-Log "основной прокси не отвечает"
if ($fallback) { exit 0 }

$task = Get-ScheduledTask -TaskName "GigaChatProxy" -ErrorAction SilentlyContinue
if ($task -and $task.State -ne "Disabled") {
    try { Start-ScheduledTask -TaskName "GigaChatProxy" } catch { }
    Start-Sleep -Seconds 10
    $health = Get-Health
    if ($health -and -not $health.Fallback) { Write-Log "основной восстановлен"; exit 0 }
}

Write-Log "переключаюсь на резервный прокси"
Stop-Primary
try { Disable-ScheduledTask -TaskName "GigaChatProxy" -ErrorAction SilentlyContinue | Out-Null } catch { }
Start-Fallback
$health = Get-Health
if ($health -and $health.Fallback) { Write-Log "резервный прокси запущен" }
else { Write-Log "резервный прокси не запустился" }

# Краткое описание функционала файла:
# Проверяет здоровье основного прокси gpt2giga; при отказе пытается перезапустить его,
# при повторной неудаче отключает задачу и поднимает резервный Node-прокси на 4190.
#
# Лог изменений:
# 26.50.1 (07.12.2026) — первая версия.
# 26.50.2 (07.12.2026) — при смене суток перезапуск gpt2giga для нового файла лога.
