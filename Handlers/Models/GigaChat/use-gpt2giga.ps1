# Версия файла: 26.50.2 от 09.12.2026
# Название файла: use-gpt2giga.ps1
# Возвращает работу на основной прокси gpt2giga после резервного режима.
$ErrorActionPreference = "Continue"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$dir = "C:\AI_Work\1CLink\Handlers\Models\GigaChat"
$logDir = "C:\AI_Work\1CLink\Logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

# Write-Log: запись в общий лог с меткой [GigaChatWatch].
function Write-Log {
        param([string]$Text)
    if (-not $script:LogCleaned) { $script:LogCleaned = $true; Get-ChildItem $logDir -Filter "*.log" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force -ErrorAction SilentlyContinue }
    $line = "{0} [GigaChatWatch] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Text
    try { Add-Content -Path (Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")) -Value $line -Encoding UTF8 -ErrorAction Stop } catch { }
}

# Get-Health: проверка ответа прокси.
function Get-Health {
    try {
        $r = Invoke-WebRequest -Uri "http://127.0.0.1:4190/health" -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
        if ($r.StatusCode -ne 200) { return $null }
        $fb = $false
        if ($r.Content) { try { $j = $r.Content | ConvertFrom-Json; if ($j.fallback -eq $true) { $fb = $true } } catch { } }
        return [pscustomobject]@{ Fallback = $fb }
    } catch { return $null }
}

# Остановить резервный Node-прокси.
Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match 'gigachat-proxy\.js' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 2

Enable-ScheduledTask -TaskName "GigaChatProxy" | Out-Null
Start-ScheduledTask -TaskName "GigaChatProxy"
Start-Sleep -Seconds 12

$h = Get-Health
if ($h -and -not $h.Fallback) {
    Write-Log "возврат на основной прокси gpt2giga выполнен"
    Write-Host "Основной прокси работает." -ForegroundColor Green
} else {
    Write-Log "основной не поднялся, остаётся резерв"
    Disable-ScheduledTask -TaskName "GigaChatProxy" | Out-Null
    Start-Process -FilePath "C:\Program Files\nodejs\node.exe" -ArgumentList "`"$dir\gigachat-proxy.js`"" -WorkingDirectory $dir -WindowStyle Hidden
    Write-Host "Основной не поднялся, включён резерв. Проверь .env и логи gpt2giga." -ForegroundColor Yellow
}

# Краткое описание функционала файла:
# Останавливает резервный Node-прокси, включает и запускает GigaChatProxy, проверяет
# здоровье; при неудаче возвращает резервный режим.
#
# Лог изменений:
# 26.50.1 (07.12.2026) — первая версия.
