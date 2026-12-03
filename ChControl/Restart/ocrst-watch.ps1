# Версия файла: 26.49.4 от 03.12.2026
# Название файла: ocrst-watch.ps1
# Фоновый наблюдатель: по файлу restart.request запускает ocrst-run.cmd от SYSTEM.
$ErrorActionPreference = "Continue"
$root = "C:\OpenCode\ChControl"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $root "Commands" }
$logDir = Join-Path $root "Logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: строка в общий дневной лог Logs\yyyyMMdd.log с меткой [watch];
# файлы старше 30 дней удаляются при первой записи.
function Write-Log {
    param([string]$Text)
    $line = "{0} [watch] {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Text
    for ($i = 0; $i -lt 3; $i++) {
        $fs = $null
        try {
            $fs = [IO.File]::Open($logFile, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
            $sw = New-Object IO.StreamWriter($fs, (New-Object Text.UTF8Encoding($false)))
            $sw.WriteLine($line)
            $sw.Dispose()
            break
        }
        catch { Start-Sleep -Milliseconds 50 }
        finally { if ($fs) { $fs.Dispose() } }
    }
    if (-not $script:LogCleaned) {
        $script:LogCleaned = $true
        Get-ChildItem $logDir -Filter "*.log" -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
}

$request = Join-Path $root "restart.request"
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
# 26.49.2 (03.12.2026) — логи в ChControl\Logs, restart.request в корне ChControl.
# 26.49.3 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log с меткой [watch].
# 26.49.4 (03.12.2026) — запись лога с FileShare.ReadWrite: файл читается во время работы.
