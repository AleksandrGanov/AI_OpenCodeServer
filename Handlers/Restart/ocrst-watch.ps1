# Версия файла: 26.50.1 от 09.12.2026
# Название файла: ocrst-watch.ps1
# Фоновый наблюдатель: по файлу restart.request запускает ocrst-run.cmd от SYSTEM.
$ErrorActionPreference = "Continue"
$root = "C:\AI_Work\1CLink\Handlers"
$base = if ($PSScriptRoot) { $PSScriptRoot } else { Join-Path $root "Commands" }
$logDir = Join-Path (Split-Path $root) "Logs"
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: строка в общий дневной лог Logs\yyyyMMdd.log с меткой [watch];
# файлы старше 30 дней удаляются при первой записи.
function Write-Log {
    param([string]$Text)
    $line = "{0} [Watch] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Text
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

# Get-AppBinary: находит самый новый бинарник opencode-cli в папке приложения.
function Get-AppBinary {
    $cliRoot = "C:\Users\gaa80\AppData\Roaming\ai.opencode.desktop\cli"
    if (-not (Test-Path $cliRoot)) { $cliRoot = Join-Path $env:APPDATA "ai.opencode.desktop\cli" }
    if (-not (Test-Path $cliRoot)) { return $null }
    $best = $null
    $bestVer = $null
    foreach ($d in Get-ChildItem $cliRoot -Directory -ErrorAction SilentlyContinue) {
        if ($d.Name -notmatch '^(\d+\.\d+\.\d+)') { continue }
        $v = $null
        try { $v = [version]$Matches[1] } catch { continue }
        $exe = Join-Path $d.FullName "opencode-cli.exe"
        if (-not (Test-Path $exe)) { continue }
        if (-not $bestVer -or $v -gt $bestVer) { $bestVer = $v; $best = [pscustomobject]@{ Version = $v; Dir = $d.FullName; Exe = $exe } }
    }
    return $best
}

# Update-StartScripts: обновляет путь к opencode-cli.exe в start.ps1 всех профилей.
function Update-StartScripts {
    param([string]$ExePath)
    $leaf = Split-Path (Split-Path $ExePath -Parent) -Leaf
    $changed = 0
    foreach ($f in @(Get-ChildItem "C:\AI_Work\1CLink\Users\*\start.ps1" -ErrorAction SilentlyContinue)) {
        $t = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
        $new = [regex]::Replace($t, 'cli\\[^\\]+\\opencode-cli\.exe', ('cli\' + $leaf + '\opencode-cli.exe'))
        if ($new -ne $t) {
            [IO.File]::WriteAllText($f.FullName, $new, (New-Object Text.UTF8Encoding($true)))
            Write-Log ("путь обновлён: " + $f.FullName)
            $changed++
        }
    }
    return $changed
}

# Update-ModelAllowlist: оставляет в конфигах только разрешённые модели (flash, glm-5.3).
function Update-ModelAllowlist {
    $allow = @("deepseek-v4.1-flash", "glm-5.3")
    $map = @{ 5097 = "Ganov"; 5098 = "1cUser"; 5099 = "Confaster" }
    $changed = 0
    foreach ($port in $map.Keys) {
        $n = $map[$port]
        $f = "C:\AI_Work\1CLink\Users\$n\config\opencode.json"
        if (-not (Test-Path $f)) { continue }
        try {
            $j = Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json
            $oldKeys = @($j.providers.'opencode-go'.models.PSObject.Properties.Name)
            $pw = (Get-Content "C:\AI_Work\1CLink\Users\$n\password.txt" -Raw).Trim()
            $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
            $r = Invoke-RestMethod -Uri "http://127.0.0.1:$port/api/model" -Headers @{ Authorization = "Basic $b64" } -TimeoutSec 20
            $apiIds = @($r.data | Where-Object { $_.providerID -eq 'opencode-go' -and $_.type -eq 'chat' } | ForEach-Object { $_.modelID })
            $ids = @($oldKeys + $apiIds | Sort-Object -Unique)
            $models = [ordered]@{}
            foreach ($id in $ids) { $models[$id] = [ordered]@{ disabled = ($allow -notcontains $id) } }
            $j.providers.'opencode-go'.models = $models
            [IO.File]::WriteAllText($f, ($j | ConvertTo-Json -Depth 100), (New-Object Text.UTF8Encoding($false)))
            $changed++
        } catch { Write-Log ("allowlist: ошибка " + $n + ": " + $_.Exception.Message) }
    }
    return $changed
}
# Test-AppVersion: при повышении версии приложения обновляет пути start.ps1 и перезапускает серверы.
function Test-AppVersion {
    $app = Get-AppBinary
    if (-not $app) { return }
    $stateFile = Join-Path $root "VerControl\AppVersion.txt"
    $prev = ""
    if (Test-Path $stateFile) { $prev = (Get-Content $stateFile -Raw).Trim() }
    $cur = $app.Version.ToString()
    $changed = Update-StartScripts -ExePath $app.Exe
    if ($changed -gt 0 -or ($prev -and ([version]$cur -gt [version]$prev))) {
        Write-Log ("обновление приложения: " + $(if ($prev) { $prev } else { "нет" }) + " -> " + $cur + "; файлов: " + $changed)
        [IO.File]::WriteAllText($stateFile, $cur, (New-Object Text.UTF8Encoding($false)))
        Write-Log "перезапуск серверов после обновления"
        Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$root\Restart\ocrst-run.cmd`"" -WindowStyle Hidden -Wait
        Write-Log "перезапуск завершён"
        $al = Update-ModelAllowlist
        if ($al -gt 0) {
            Write-Log ("allowlist обновлён: " + $al + " профилей; перезапуск")
            Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$root\Restart\ocrst-run.cmd`"" -WindowStyle Hidden -Wait
            Write-Log "перезапуск после allowlist завершён"
        }
    }
    elseif ($prev -ne $cur) {
        [IO.File]::WriteAllText($stateFile, $cur, (New-Object Text.UTF8Encoding($false)))
        Write-Log ("версия приложения: " + $cur)
    }
}
$request = Join-Path $root "restart.request"
# Канал команд LMon без UAC (26.49.12): LMon кладёт действие в opencode.command,
# наблюдатель выполняет его от SYSTEM и пишет результат в opencode.result;
# opencode.watch — признак, что наблюдатель жив (обновляется каждый цикл).
$opencodeCmd = Join-Path $root "opencode.command"
$opencodeRes = Join-Path $root "opencode.result"
$opencodeHb = Join-Path $root "opencode.watch"
$opencodeAdmin = Join-Path $root "Restart\opencode-admin.ps1"
Test-AppVersion
$lastCheck = Get-Date
Write-Log "watcher start"
while ($true) {
    # Признак жизни наблюдателя для кнопок LMon (UAC не нужен).
    try {
        [IO.File]::WriteAllText($opencodeHb, (Get-Date).ToString("o"), (New-Object Text.UTF8Encoding($false)))
    } catch { }
    # Команда LMon: start / stop / restart сервера OpenCode (от SYSTEM).
    if (Test-Path $opencodeCmd) {
        $action = ((Get-Content $opencodeCmd -Raw -ErrorAction SilentlyContinue) -as [string]).Trim()
        Remove-Item $opencodeCmd -Force -ErrorAction SilentlyContinue
        Write-Log ("opencode command: " + $action)
        try {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $opencodeAdmin $action | Out-Null
            $opened = 0
            foreach ($port in @(5097, 5098, 5099)) {
                $c = New-Object Net.Sockets.TcpClient
                try { $c.Connect("127.0.0.1", $port); $opened++ } catch { } finally { $c.Dispose() }
            }
            [IO.File]::WriteAllText($opencodeRes, ($action + "|" + (Get-Date).ToString("o") + "|" + $opened + "/3"), (New-Object Text.UTF8Encoding($false)))
            Write-Log ("opencode command done: " + $action + " ports=" + $opened)
        } catch {
            [IO.File]::WriteAllText($opencodeRes, ($action + "|error|0/3"), (New-Object Text.UTF8Encoding($false)))
            Write-Log ("opencode command error: " + $_.Exception.Message)
        }
    }
    if (((Get-Date) - $lastCheck).TotalSeconds -ge 300) {
        Test-AppVersion
        $lastCheck = Get-Date
    }
    if (Test-Path $request) {
        Remove-Item $request -Force -ErrorAction SilentlyContinue
        Write-Log "restart request"
        Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$root\Restart\ocrst-run.cmd`"" -WindowStyle Hidden -Wait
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
# 26.49.2 (03.12.2026) — логи в Handlers\Logs, restart.request в корне ChControl.
# 26.49.3 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log с меткой [watch].
# 26.49.4 (03.12.2026) — запись лога с FileShare.ReadWrite: файл читается во время работы.
# 26.49.8 (04.12.2026) - логи перенесены в C:\AI_Work\1CLink\Logs.
# 26.49.9 (04.12.2026) - restart.request запускает ocrst-run.cmd по явному пути (без пустого $PSScriptRoot).
# 26.49.10 (04.12.2026) - AppVersion.txt читается из Handlers\VerControl.
# 26.49.11 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
# 26.49.12 (04.12.2026) — канал команд LMon без UAC: opencode.command,
#   opencode.result, opencode.watch (start/stop/restart сервера OpenCode).
# 26.49.13 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.14 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.15 (04.12.2026) - файл лога: ГГГГММДД.log.
