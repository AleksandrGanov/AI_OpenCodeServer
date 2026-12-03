# Версия файла: 26.49.2 от 03.12.2026
# Название файла: install-ocrst-task.ps1
# Один раз создаёт задачу OpenCodeRestart (SYSTEM, highest), чтобы ocrst работал без UAC.
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$script = "C:\OpenCode\ChControl\ocrst.ps1"
$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`" -NoElevate"
$user = "$env:USERDOMAIN\$env:USERNAME"
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName "OpenCodeRestart" -Action $action -Principal $principal -Force | Out-Null
Write-Host ("Задача OpenCodeRestart создана для " + $user + ". Теперь ocrst запускается без UAC.")

# Краткое описание функционала файла:
# Создаёт задачу планировщика OpenCodeRestart от SYSTEM с высшими правами,
# которая запускает ocrst.ps1 -NoElevate. Нужна один раз, чтобы ocrst не требовал UAC.
