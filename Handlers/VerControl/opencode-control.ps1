# Версия файла: 26.49.8 от 04.12.2026
# Название файла: opencode-control.ps1
# Управление экземплярами OpenCode: статус, старт, стоп, перезапуск, установка задач, миграция папок.
param(
    [ValidateSet("status", "start", "stop", "restart", "install", "migrate")]
    [string]$Action = "status",
    [ValidateSet("Ganov", "1cUser", "Confaster", "All")]
    [string]$Profile = "All"
)

$ErrorActionPreference = "Continue"
$root = "C:\AI_Work\1CLink"
$users = Join-Path $root "Users"

$profiles = @(
    @{ Name = "Ganov";     Task = "OpenCodeServer4097"; Port = 5097; Old = (Join-Path $root "user-srv") },
    @{ Name = "1cUser";    Task = "OpenCodeServer4098"; Port = 5098; Old = (Join-Path $root "1Cuser") },
    @{ Name = "Confaster"; Task = "OpenCodeServer4099"; Port = 5099; Old = $null }
)

# Get-Selected: возвращает выбранные профили (все или один).
function Get-Selected {
    if ($Profile -eq "All") { return $profiles }
    return @($profiles | Where-Object { $_.Name -eq $Profile })
}

# Test-Admin: проверяет права администратора; без них задачи SYSTEM менять нельзя.
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Get-PortProcess: возвращает PID процесса, слушающего порт, или $null.
function Get-PortProcess {
    param([int]$Port)
    $c = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.OwningProcess }
    return $null
}

# Get-ProfilePath: путь экземпляра внутри C:\AI_Work\1CLink\Users.
function Get-ProfilePath {
    param($P)
    return (Join-Path $users $P.Name)
}

# Test-Port: проверяет доступность TCP-порта подключением; видит и процессы SYSTEM,
# которые Get-NetTCPConnection без прав администратора не показывает.
function Test-Port {
    param([int]$Port)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne(1000, $false)) { return $false }
        $client.EndConnect($iar)
        return $true
    }
    catch { return $false }
    finally { $client.Close() }
}

# Show-Status: состояние задач и портов по выбранным профилям.
function Show-Status {
    $rows = foreach ($p in Get-Selected) {
        $path = Get-ProfilePath $p
        $pidPort = Get-PortProcess $p.Port
        $task = (cmd /c "schtasks /query /tn `"$($p.Task)`" /fo LIST 2>nul" | Out-String)
        $taskState = if ($task -match "Running|Работает") { "Running" }
                     elseif ($task -match "Отказано в доступе|Access is denied") { "нет доступа" }
                     elseif ($task) { "Ready" } else { "нет" }
        [pscustomobject]@{
            Profile = $p.Name
            Port = $p.Port
            Listen = (Test-Port $p.Port)
            Pid = $pidPort
            Task = $p.Task
            TaskState = $taskState
            Path = $path
            StartScript = (Test-Path (Join-Path $path "start.ps1"))
        }
    }
    $rows | Format-Table -AutoSize
}

# Start-Profile: запускает задачу планировщика профиля.
function Start-Profile {
    param($P)
    if (-not (Test-Path (Join-Path (Get-ProfilePath $P) "start.ps1"))) {
        Write-Host ("$($P.Name): нет start.ps1 — пропуск") -ForegroundColor Yellow
        return
    }
    cmd /c "schtasks /run /tn `"$($P.Task)`" 2>nul" | Out-Null
    Start-Sleep -Seconds 3
    $pidPort = Get-PortProcess $P.Port
    Write-Host ("$($P.Name): " + $(if ($pidPort) { "порт $($P.Port) слушает PID $pidPort" } else { "не слушает" }))
}

# Stop-Profile: останавливает задачу и процесс на порту профиля.
function Stop-Profile {
    param($P)
    cmd /c "schtasks /end /tn `"$($P.Task)`" 2>nul" | Out-Null
    Start-Sleep -Seconds 2
    $pidPort = Get-PortProcess $P.Port
    if ($pidPort) {
        Stop-Process -Id $pidPort -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 1
    }
    Write-Host ("$($P.Name): остановлен")
}

# Install-Task: создаёт задачу автозапуска (SYSTEM, при старте машины).
function Install-Task {
    param($P)
    $script = Join-Path (Get-ProfilePath $P) "start.ps1"
    if (-not (Test-Path $script)) {
        Write-Host ("$($P.Name): нет start.ps1 — задача не создаётся") -ForegroundColor Yellow
        return
    }
    $tr = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$script`""
    $cmd = "schtasks /create /tn `"$($P.Task)`" /tr `"$tr`" /sc onstart /ru SYSTEM /rl HIGHEST /f"
    $out = cmd /c "$cmd 2>&1"
    Write-Host ("$($P.Name): задача $($P.Task) создана")
    if ($out -match "ОШИБКА|ERROR") { Write-Host $out -ForegroundColor Yellow }
}

# Move-ProfileFiles: переносит содержимое старой папки в новую, включая скрытые файлы,
# с перезаписью и слиянием каталогов config/logs.
function Move-ProfileFiles {
    param($Old, $New)
    if (-not (Test-Path $Old)) { return }
    New-Item -ItemType Directory -Force -Path $New | Out-Null
    foreach ($item in Get-ChildItem $Old -Force) {
        $target = Join-Path $New $item.Name
        if ($item.PSIsContainer -and (Test-Path $target)) {
            foreach ($child in Get-ChildItem $item.FullName -Force) {
                Move-Item $child.FullName (Join-Path $target $child.Name) -Force -ErrorAction Stop
            }
            Remove-Item $item.FullName -Force -Recurse -ErrorAction Stop
        }
        else {
            Move-Item $item.FullName $target -Force -ErrorAction Stop
        }
    }
    Remove-Item $Old -Force -Recurse -ErrorAction Stop
}

# Invoke-Migrate: останавливает экземпляры, переносит папки в Users, пересоздаёт и запускает задачи.
function Invoke-Migrate {
    if (-not (Test-Admin)) { throw "Нужны права администратора: запусти PowerShell от имени администратора." }
    $map = @(
        @{ Old = (Join-Path $root "user-srv"); New = (Join-Path $users "Ganov") },
        @{ Old = (Join-Path $root "1Cuser");  New = (Join-Path $users "1cUser") }
    )
    foreach ($p in $profiles | Where-Object { $_.Name -in @("Ganov", "1cUser") }) {
        Stop-Profile $p
    }
    foreach ($m in $map) {
        Move-ProfileFiles -Old $m.Old -New $m.New
        Write-Host ("перенесено: " + $m.Old + " -> " + $m.New)
    }
    foreach ($p in $profiles) { Install-Task $p }
    foreach ($p in $profiles) { Start-Profile $p }
    Show-Status
}

if (-not (Test-Admin) -and $Action -in @("migrate", "install", "start", "stop", "restart")) {
    Write-Host "Для этой операции нужны права администратора." -ForegroundColor Red
    exit 2
}

switch ($Action) {
    "status"  { Show-Status }
    "start"   { foreach ($p in Get-Selected) { Start-Profile $p } }
    "stop"    { foreach ($p in Get-Selected) { Stop-Profile $p } }
    "restart" { foreach ($p in Get-Selected) { Stop-Profile $p; Start-Profile $p } }
    "install" { foreach ($p in Get-Selected) { Install-Task $p } }
    "migrate" { Invoke-Migrate }
}

# Краткое описание функционала файла:
# Утилита контроля OpenCode Server: status/start/stop/restart экземпляров по портам и задачам,
# установка задач автозапуска от SYSTEM, миграция папок Ganov/1cUser в C:\AI_Work\1CLink\Users.
# 26.49.7 (04.12.2026) - файл перенесён в Handlers\VerControl; пути к Users не изменились.
# 26.49.8 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
