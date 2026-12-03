# Версия файла: 26.49.1 от 03.12.2026
# Название файла: ocrst-watch.ps1
# Фоновый наблюдатель: по файлу restart.request запускает ocrst-run.cmd от SYSTEM.
$ErrorActionPreference = "Continue"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\OpenCode\ChControl" }
$logDir = Join-Path $base "logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + "_watch.log")

# Write-Log: строка в дневной лог наблюдателя.
function Write-Log {
    param([string]$Text)
    try { Add-Content -Path $logFile -Value ("{0} {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Text) -Encoding UTF8 } catch { }
}

$request = Join-Path $base "restart.request"
Write-Log "watcher start"
while ($true) {
    if (Test-Path $request) {
        Remove-Item $request -Force -ErrorAction SilentlyContinue
        Write-Log "restart request"
        Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$base\ocrst-run.cmd`"" -WindowStyle Hidden -Wait
        Write-Log "restart done"
    }
    Start-Sleep -Seconds 2
}

# Краткое описание функционала файла:
# Наблюдатель для ocrst: раз в 2 секунды проверяет restart.request и запускает
# ocrst-run.cmd от SYSTEM. Работает как задача OpenCodeRestartWatcher.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
