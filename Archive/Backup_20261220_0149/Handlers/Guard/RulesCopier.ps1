# Версия файла: 26.50.1 от 09.12.2026
# Название файла: RulesCopier.ps1
# Копирует BaseRules.md в Rules\ рядом с консолью. Запускается задачей каждые 5 минут, молча.
param(
    [string]$Source = "D:\Downloads\YandexDisk\Книги, Материалы\AIStorage\BaseRules.md",
    [string]$TargetDir = "",
    [string]$LogDir = ""
)

$ErrorActionPreference = "SilentlyContinue"
if (-not $TargetDir) {
    if (Test-Path "H:\1CLink\CLI") { $TargetDir = "H:\1CLink\CLI\Rules" }
    else { $TargetDir = "\\server\1CLink\CLI\Rules" }
}
if (-not $LogDir) {
    if (Test-Path "H:\1CLink\CLI") { $LogDir = "H:\1CLink\CLI\Logs" }
    else { $LogDir = "\\server\1CLink\CLI\Logs" }
}
New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$logFile = Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: тихая запись строки в общий дневной лог с меткой [rulescopier];
# файлы старше 30 дней удаляются при первой записи.
function Write-Log {
    param([string]$Text)
    $line = "{0} [rulescopier] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Text
    for ($i = 0; $i -lt 3; $i++) {
        $fs = $null
        try {
            $fs = [IO.File]::Open((Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")), [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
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
        Get-ChildItem $LogDir -Filter "*.log" -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
}

try {
    if (-not (Test-Path $Source)) { Write-Log ("источник не найден: " + $Source); exit 0 }
    $target = Join-Path $TargetDir "BaseRules.md"
    $hashFile = Join-Path $TargetDir "rules.hash"
    $reloadFile = Join-Path $TargetDir "rules.reload"
    $srcHash = (Get-FileHash -Path $Source -Algorithm SHA256).Hash
    $storedHash = if (Test-Path $hashFile) { (Get-Content $hashFile -Raw).Trim() } else { "" }
    if ($srcHash -eq $storedHash -and (Test-Path $target)) { exit 0 }
    $tmp = $target + ".tmp"
    Copy-Item -Path $Source -Destination $tmp -Force
    Move-Item -Path $tmp -Destination $target -Force
    [IO.File]::WriteAllText($hashFile, $srcHash, (New-Object Text.UTF8Encoding($false)))
    [IO.File]::WriteAllText($reloadFile, (Get-Date).ToString("s"), (New-Object Text.UTF8Encoding($false)))
    Write-Log ("скопировано: " + $Source + " -> " + $target + " (" + (Get-Item $target).Length + " байт); команда обновления правил")
}
catch { Write-Log ("ошибка: " + $_.Exception.Message) }

# Краткое описание функционала файла:
# Раз в 5 минут копирует актуальный BaseRules.md из AIStorage в H:\1CLink\CLI\Rules
# (если диск H: недоступен — в \\server\1CLink\CLI\Rules). Пишет только при изменении
# файла и при ошибках. Консоль читает этот файл при старте и передаёт его модели.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: копирование по хэшу, тихий журнал.
# 26.49.2 (03.12.2026) — общий дневной лог H:\1CLink\CLI\Logs\yyyyMMdd.log с меткой [rulescopier].
# 26.49.3 (03.12.2026) — запись лога с FileShare.ReadWrite: файл читается во время работы.
# 26.49.4 (03.12.2026) — хэш источника в rules.hash; при изменении копия и маркер rules.reload.
# 26.49.5 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.6 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.7 (04.12.2026) - файл лога: ГГГГММДД.log.
