# Версия файла: 26.50.1 от 09.12.2026
# Название файла: ocrst-run.ps1
# ocrst (OpenCode restart): мягкий сброс всех серверов OpenCode и проверка моделей.
param([switch]$NoElevate)

$ErrorActionPreference = "Continue"
$root = "C:\AI_Work\1CLink\Handlers"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $root "Restart" }
$logDir = Join-Path (Split-Path $root) "Logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: строка в общий дневной лог Logs\yyyyMMdd.log с меткой [OCRst];
# файлы старше 30 дней удаляются при первой записи.
function Write-Log {
    param([string]$Message)
    $line = "{0} [OCRst] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Message
    for ($i = 0; $i -lt 3; $i++) {
        $fs = $null
        try {
            $fs = [IO.File]::Open((Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")), [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
            $sw = New-Object IO.StreamWriter($fs, (New-Object Text.UTF8Encoding($true)))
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

# Test-Admin: проверка прав администратора.
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin) -and -not $NoElevate) {
    Write-Log "требуются права администратора, перезапуск с UAC"
    $self = if ($PSCommandPath) { $PSCommandPath } else { Join-Path $base "ocrst-run.ps1" }
    Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$self`""
    exit
}

Write-Log "старт ocrst"
# Перезагрузка наблюдателя без перезапуска серверов (26.49.13): файл watch.reload
# кладёт LMon; ocrst запускает отдельный cmd, который через 2 с перезапускает
# задачу OpenCodeRestartWatcher и завершает работу, серверы не трогаются.
$reloadFlag = Join-Path $root "watch.reload"
if (Test-Path $reloadFlag) {
    Remove-Item $reloadFlag -Force -ErrorAction SilentlyContinue
    $reloadCmd = Join-Path $root "watch.reload.cmd"
    $lines = @(
        "@echo off",
        "timeout /t 2 >nul",
        "schtasks /end /tn `"OpenCodeRestartWatcher`" >nul 2>nul",
        "timeout /t 1 >nul",
        "schtasks /run /tn `"OpenCodeRestartWatcher`" >nul 2>nul",
        "del `"%~f0`" >nul 2>nul"
    )
    [IO.File]::WriteAllText($reloadCmd, ($lines -join "`r`n") + "`r`n", (New-Object Text.ASCIIEncoding))
    Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$reloadCmd`"" -WindowStyle Hidden | Out-Null
    Write-Log "перезапуск наблюдателя запущен (watch.reload)"
    exit 0
}
$tasks = @("OpenCodeServer4097", "OpenCodeServer4098", "OpenCodeServer4099")

# 1. Останавливаем задачи, чтобы не поднялись во время сброса.
foreach ($task in $tasks) { cmd /c "schtasks /end /tn `"$task`" 2>nul" | Out-Null }
Start-Sleep -Seconds 1

# 2. Убиваем все opencode-cli, кроме GUI-службы (serve --service).
$procs = @(Get-CimInstance Win32_Process -Filter "Name='opencode-cli.exe'" -ErrorAction SilentlyContinue)
foreach ($p in $procs) {
    if ($p.CommandLine -and $p.CommandLine -match "serve --service") { continue }
    Write-Log ("stop pid=" + $p.ProcessId)
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 2

# 3. Запускаем задачи, которые существуют.
foreach ($task in $tasks) {
    cmd /c "schtasks /query /tn `"$task`" >nul 2>nul"
    if ($LASTEXITCODE -eq 0) {
        cmd /c "schtasks /run /tn `"$task`" >nul 2>nul"
        Write-Log ("run " + ($task -replace '^(OpenCodeServer)(\d+)$', '$1 $2'))
    }
}
Start-Sleep -Seconds 8

# 4. Проверяем число доступных моделей на 4097/4098.
$profiles = @(
    @{ Name = "Ganov";     Port = 5097 },
    @{ Name = "1cUser";    Port = 5098 },
    @{ Name = "Confaster"; Port = 5099 }
)
foreach ($pr in $profiles) {
    $pwFile = "C:\AI_Work\1CLink\Users\$($pr.Name)\password.txt"
    if (-not (Test-Path $pwFile)) { continue }
    $pw = (Get-Content $pwFile -Raw).Trim()
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
    $count = 0
    for ($try = 1; $try -le 4; $try++) {
        try {
            $r = Invoke-RestMethod -Uri ("http://127.0.0.1:" + $pr.Port + "/api/model") -Headers @{ Authorization = "Basic $b64" } -TimeoutSec 10
            $count = @($r.data | Where-Object { $_.type -eq "chat" -and $_.enabled }).Count
            if ($count -gt 0) { break }
        }
        catch { }
        Start-Sleep -Seconds 5
    }
    Write-Log ("verify " + $pr.Name + " port=" + $pr.Port + " models=" + $count)
    if ($count -gt 0) { Write-Host ("  " + $pr.Name + ":" + $pr.Port + " — моделей " + $count) }
    else { Write-Host ("  " + $pr.Name + ":" + $pr.Port + " — модели не загрузились") -ForegroundColor Yellow }
}

Write-Host "ocrst: готово"
Write-Log "готово"
Start-Sleep -Seconds 2

# Краткое описание функционала файла:
# ocrst: останавливает задачи OpenCode, убивает все opencode-cli кроме GUI-службы,
# запускает задачи 4097/4098/4099 и проверяет число доступных моделей; пишет лог.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — работа через scriptblock: путь базы, если PSScriptRoot пуст.
# 26.49.3 (03.12.2026) — файл переименован в ocrst-run.ps1, чтобы ocrst разрешался в ocrst.cmd.
# 26.49.4 (03.12.2026) — проверка моделей с повторами, ожидание загрузки серверов.
# 26.49.5 (03.12.2026) — логи в Handlers\Logs; проверка моделей на внутренних портах 5097/5098.
# 26.49.6 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log с меткой [OCRst], хранение 30 дней.
# 26.49.7 (03.12.2026) — проверка моделей также для Confaster (5099).
# 26.49.8 (03.12.2026) — запись лога с FileShare.ReadWrite: файл читается во время работы.
# 26.49.9 (04.12.2026) - логи перенесены в C:\AI_Work\1CLink\Logs.
# 26.49.10 (04.12.2026) - запасной путь базы указывает на Handlers\Restart (запуск через scriptblock).
# 26.49.11 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
# 26.49.12 (04.12.2026) - метка лога [OCRst].
# 26.49.13 (04.12.2026) — перезагрузка наблюдателя по файлу watch.reload без
#   перезапуска серверов (канал команд LMon без UAC).
# 26.49.14 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.15 (04.12.2026) - в логе: "run OpenCodeServer <порт>".
# 26.49.16 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.17 (04.12.2026) - файл лога: ГГГГММДД.log.
