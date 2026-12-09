# Версия 26.50.1 от 09.12.2026
# Название файла: opencode-admin.ps1
# Выполняет команду управления сервером OpenCode от имени SYSTEM (задача
# OpenCodeRestartWatcher): start / stop / restart. UAC не используется.
# События пишутся в общий лог 1СLink C:\AI_Work\1CLink\Logs\<ГГГГММДД>.log
# с меткой [LMon].

param([Parameter(Mandatory = $true)][string]$Action)

$ErrorActionPreference = "Continue"
$LogDir = "C:\AI_Work\1CLink\Logs"
$Tasks = @("OpenCodeServer4097", "OpenCodeServer4098", "OpenCodeServer4099")
$Ports = @(5097, 5098, 5099)

New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$LogFile = Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")

# Пишет строку в общий суточный лог 1СLink с меткой [LMon].
function Write-Log {
        param([string]$Message)
    if (-not $script:LogCleaned) { $script:LogCleaned = $true; Get-ChildItem $LogDir -Filter "*.log" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force -ErrorAction SilentlyContinue }
    $line = "{0} [LMon] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Message
    try {
        $fs = [IO.File]::Open((Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")), [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
        $sw = New-Object IO.StreamWriter($fs, (New-Object Text.UTF8Encoding($true)))
        $sw.WriteLine($line)
        $sw.Dispose()
    } catch { }
}

# Проверяет, существует ли задача планировщика.
function Test-Task([string]$Name) {
    cmd /c "schtasks /query /tn `"$Name`" >nul 2>nul"
    return ($LASTEXITCODE -eq 0)
}

# Запускает задачи OpenCode, которые существуют.
function Start-Servers {
    foreach ($task in $Tasks) {
        if (Test-Task $task) {
            cmd /c "schtasks /run /tn `"$task`" >nul 2>nul"
            Write-Log ("запуск " + ($task -replace '^(OpenCodeServer)(\d+)$', '$1 $2'))
        }
    }
}

# Останавливает задачи и все opencode-cli, кроме GUI-службы (serve --service).
function Stop-Servers {
    foreach ($task in $Tasks) {
        if (Test-Task $task) {
            cmd /c "schtasks /end /tn `"$task`" >nul 2>nul"
            Write-Log ("остановка " + ($task -replace '^(OpenCodeServer)(\d+)$', '$1 $2'))
        }
    }
    $procs = @(Get-CimInstance Win32_Process -Filter "Name='opencode-cli.exe'" -ErrorAction SilentlyContinue)
    foreach ($p in $procs) {
        if ($p.CommandLine -and $p.CommandLine -match "serve --service") { continue }
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
        Write-Log ("остановлен процесс pid=" + $p.ProcessId)
    }
}

# Считает открытые локальные порты сервера (0..3).
function Get-OpenPorts {
    $opened = 0
    foreach ($port in $Ports) {
        $client = New-Object Net.Sockets.TcpClient
        try {
            $client.Connect("127.0.0.1", $port)
            $opened++
        } catch { }
        finally { $client.Dispose() }
    }
    return $opened
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Log ("ОШИБКА: нет прав администратора для действия " + $Action)
    exit 1
}

Write-Log ("команда: " + $Action)
switch ($Action.ToLower()) {
    "start"   { Start-Servers }
    "stop"    { Stop-Servers }
    "restart" { Stop-Servers; Start-Sleep -Seconds 2; Start-Servers }
    default {
        Write-Log ("ОШИБКА: неизвестное действие " + $Action)
        exit 2
    }
}
Start-Sleep -Seconds 3
$opened = Get-OpenPorts
Write-Log ("состояние после " + $Action + ": открыто портов " + $opened + " из " + $Ports.Count)
if ($opened -eq $Ports.Count) { exit 0 } else { exit 1 }

# Краткое описание функционала файла:
# Управление сервером OpenCode от имени SYSTEM: запуск, остановка и перезапуск
# задач OpenCodeServer4097/4098/4099, завершение процессов opencode-cli (кроме
# serve --service), запись событий в общий лог 1СLink с меткой [LMon].

# Лог изменений:
# 26.49.1 (04.12.2026) — первая версия: start/stop/restart без UAC (SYSTEM).
# 26.49.2 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.2 (04.12.2026) — метка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.3 (04.12.2026) - в логе перед номером порта пробел: OpenCodeServer 4097.
# 26.49.4 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.5 (04.12.2026) - файл лога: ГГГГММДД.log.
