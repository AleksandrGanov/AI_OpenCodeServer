# Версия файла: 26.49.4 от 03.12.2026
# Название файла: ocrst-run.ps1
# ocrst (OpenCode restart): мягкий сброс всех серверов OpenCode и проверка моделей.
param([switch]$NoElevate)

$ErrorActionPreference = "Continue"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\OpenCode\ChControl" }
$logDir = Join-Path $base "logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + "_ocrst.log")

# Write-Log: строка в дневной лог ocrst.
function Write-Log {
    param([string]$Message)
    try { Add-Content -Path $logFile -Value ("{0} {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Message) -Encoding UTF8 } catch { }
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
        Write-Log ("run " + $task)
    }
}
Start-Sleep -Seconds 8

# 4. Проверяем число доступных моделей на 4097/4098.
$profiles = @(
    @{ Name = "Ganov";  Port = 4097 },
    @{ Name = "1cUser"; Port = 4098 }
)
foreach ($pr in $profiles) {
    $pwFile = "C:\OpenCode\Users\$($pr.Name)\password.txt"
    if (-not (Test-Path $pwFile)) { continue }
    $pw = (Get-Content $pwFile -Raw).Trim()
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
    $count = 0
    for ($try = 1; $try -le 4; $try++) {
        try {
            $r = Invoke-RestMethod -Uri ("http://192.168.1.69:" + $pr.Port + "/api/model") -Headers @{ Authorization = "Basic $b64" } -TimeoutSec 10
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
