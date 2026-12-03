# Версия файла: 26.49.2 от 03.12.2026
# Название файла: ocupd.ps1
# ocupd (OpenCode update): обновление файлов -> git -> перезапуск серверов.
param([string]$Message = "")

$ErrorActionPreference = "Continue"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { "C:\OpenCode\ChControl" }
$logDir = Join-Path $base "logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + "_ocupd.log")

# Write-Log: строка в дневной лог ocupd.
function Write-Log {
    param([string]$Text)
    try { Add-Content -Path $logFile -Value ("{0} {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Text) -Encoding UTF8 } catch { }
}

# Update-Repo: git add/commit/push, если есть изменения.
function Update-Repo {
    param([string]$Path, [string]$Msg)
    if (-not (Test-Path $Path)) { Write-Log "нет папки: $Path"; return }
    Push-Location $Path
    try {
        git add -A 2>&1 | Out-Null
        $changes = git status --porcelain 2>&1
        if ($changes) {
            git -c user.name="AleksandrGanov" -c user.email="gaa.8008@gmail.com" commit -m $Msg 2>&1 | Out-Null
            git push 2>&1 | Out-Null
            Write-Log ("git commit/push: " + $Path)
        }
        else { Write-Log ("git без изменений: " + $Path) }
    }
    catch { Write-Log ("git ошибка " + $Path + ": " + $_.Exception.Message) }
    finally { Pop-Location }
}

if (-not $Message) { $Message = "OpenCodeServer update " + (Get-Date).ToString("yyyy-MM-dd HH:mm") }
Write-Log ("старт ocupd: " + $Message)

$openCode = "C:\OpenCode"
$server = "\\server\1CLink"
$cliSrc = Join-Path $openCode "Client"
$cliDst = Join-Path $server "CLI"

# 1. Репозиторий C:\OpenCode (AI_OpenCodeServer).
Update-Repo -Path $openCode -Msg $Message

# 2. Выкладка клиентских файлов на сервер.
foreach ($file in @("opencode-console.ps1", "create-shortcuts.ps1", "UserManual.md")) {
    $src = Join-Path $cliSrc $file
    $dst = Join-Path $cliDst $file
    if (Test-Path $src) {
        Copy-Item $src $dst -Force
        Write-Log ("copy " + $src + " -> " + $dst)
    }
    else { Write-Log ("нет файла: " + $src) }
}

# 3. Репозиторий \\server\1CLink (AI_1CLinkServer).
Update-Repo -Path $server -Msg $Message

# 4. Перезапуск серверов через ocrst (задача OpenCodeRestart, без UAC если установлена).
$ocrst = Join-Path $base "ocrst.cmd"
if (Test-Path $ocrst) {
    Write-Log "запуск ocrst"
    & $ocrst
}
else { Write-Log "ocrst.cmd не найден" }

Write-Log "готово"
Write-Host "ocupd: готово"

# Краткое описание функционала файла:
# Конвейер обновления OpenCode: коммит и push C:\OpenCode, копирование клиентских файлов
# в \\server\1CLink\CLI, коммит и push серверного репозитория, запуск ocrst.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — база путей при запуске через scriptblock.
