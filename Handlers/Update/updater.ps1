# Версия файла: 26.50.1 от 09.12.2026
# Название файла: updater.ps1
# ocupd (OpenCode update): обновление файлов -> git -> перезапуск серверов.
param([string]$Message = "")

$ErrorActionPreference = "Continue"
$root = "C:\AI_Work\1CLink\Handlers"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $root "Commands" }
$logDir = Join-Path (Split-Path $root) "Logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: строка в общий дневной лог Logs\yyyyMMdd.log с меткой [ocupd];
# файлы старше 30 дней удаляются при первой записи.
function Write-Log {
    param([string]$Text)
    $line = "{0} [ocupd] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Text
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

if (-not $Message) { $Message = "OpenCodeServer update " + (Get-Date).ToString("dd.MM.yyyy HH:mm") }
Write-Log ("старт ocupd: " + $Message)

$openCode = "C:\AI_Work\1CLink"
$server = "\\server\1CLink"
$cliSrc = Join-Path $openCode "Client"
$cliDst = Join-Path $server "CLI"

# 1. Репозиторий C:\AI_Work\1CLink (AI_OpenCodeServer).
Update-Repo -Path $openCode -Msg $Message

# 2. Выкладка клиентских файлов на сервер.
foreach ($file in @("opencode-console.ps1", "console-defaults.ps1", "show-code.ps1", "create-shortcuts.ps1", "notify.ps1")) {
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
$ocrst = Join-Path (Split-Path $base) "Restart\ocrst.cmd"
if (Test-Path $ocrst) {
    Write-Log "запуск ocrst"
    & $ocrst
}
else { Write-Log "ocrst.cmd не найден" }

Write-Log "готово"
Write-Host "ocupd: готово"

# Краткое описание функционала файла:
# Конвейер обновления OpenCode: коммит и push C:\AI_Work\1CLink, копирование клиентских файлов
# в \\server\1CLink\CLI, коммит и push серверного репозитория, запуск ocrst.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — база путей при запуске через scriptblock.
# 26.49.3 (03.12.2026) — логи в Handlers\Logs, копирование notify.ps1 и файлов правил.
# 26.49.4 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log с меткой [ocupd].
# 26.49.5 (03.12.2026) — запись лога с FileShare.ReadWrite: файл читается во время работы.
# 26.49.6 (03.12.2026) — копирование console-defaults.ps1 на сервер.
# 26.49.7 (03.12.2026) — копирование RulesCopier.vbs.
# 26.49.8 (03.12.2026) — файлы правил больше не копируются на сервер 1С.
# 26.49.9 (03.12.2026) — UserManual.md не копируется на сервер 1С.
# 26.49.10 (03.12.2026) — копирование show-code.ps1.
# 26.49.11 (04.12.2026) — файл переименован в updater.ps1; ocupd.cmd вызывает updater.ps1; исправлен перенос строки перед if (Test-Path $ocrst).
# 26.49.12 (04.12.2026) - логи перенесены в C:\AI_Work\1CLink\Logs.
# 26.49.13 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
# 26.49.14 (04.12.2026) - отметка времени в логе и сообщении: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.15 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.16 (04.12.2026) - файл лога: ГГГГММДД.log.
