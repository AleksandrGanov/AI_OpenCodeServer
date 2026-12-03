# Версия файла: 26.49.1 от 03.12.2026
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
if (-not $LogDir) { $LogDir = $TargetDir }
New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$logFile = Join-Path $LogDir "RulesCopier.log"

# Write-Log: тихая запись строки в журнал копирования; при недоступности журнала молчит.
function Write-Log {
    param([string]$Text)
    try { Add-Content -Path $logFile -Value ("{0} {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Text) -Encoding UTF8 } catch { }
}

try {
    if (-not (Test-Path $Source)) { Write-Log ("источник не найден: " + $Source); exit 0 }
    $target = Join-Path $TargetDir "BaseRules.md"
    $srcHash = (Get-FileHash -Path $Source -Algorithm SHA256).Hash
    $dstHash = if (Test-Path $target) { (Get-FileHash -Path $target -Algorithm SHA256).Hash } else { "" }
    if ($srcHash -ne $dstHash) {
        $tmp = $target + ".tmp"
        Copy-Item -Path $Source -Destination $tmp -Force
        Move-Item -Path $tmp -Destination $target -Force
        Write-Log ("скопировано: " + $Source + " -> " + $target + " (" + (Get-Item $target).Length + " байт)")
    }
    if ((Get-Item $logFile).Length -gt 1048576) {
        $tail = Get-Content -Path $logFile -Tail 500
        [IO.File]::WriteAllLines($logFile, $tail, (New-Object Text.UTF8Encoding($true)))
    }
}
catch { Write-Log ("ошибка: " + $_.Exception.Message) }

# Краткое описание функционала файла:
# Раз в 5 минут копирует актуальный BaseRules.md из AIStorage в H:\1CLink\CLI\Rules
# (если диск H: недоступен — в \\server\1CLink\CLI\Rules). Пишет только при изменении
# файла и при ошибках. Консоль читает этот файл при старте и передаёт его модели.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: копирование по хэшу, тихий журнал.
