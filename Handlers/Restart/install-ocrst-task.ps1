# Версия файла: 26.49.6 от 04.12.2026
# Название файла: install-ocrst-task.ps1
# Один раз создаёт задачу OpenCodeRestart (SYSTEM, highest), чтобы ocrst работал без UAC.
$ErrorActionPreference = "Stop"

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Запусти от администратора." -ForegroundColor Red
    exit 1
}

$action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"C:\AI_Work\1CLink\Handlers\Restart\ocrst-run.cmd`""
$user = "$env:USERDOMAIN\$env:USERNAME"
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName "OpenCodeRestart" -Action $action -Principal $principal -Force | Out-Null

# Доступ к файлу задачи: иначе неэлевированный schtasks /run получает «Отказано в доступе».
$taskFile = "C:\Windows\System32\Tasks\OpenCodeRestart"
if (Test-Path $taskFile) {
    icacls $taskFile /grant "$($user):(F)" | Out-Null
    Write-Host ("доступ к задаче выдан: " + $user)
}
Write-Host ("Задача OpenCodeRestart создана для " + $user + ". Теперь ocrst запускается без UAC.")

# Краткое описание функционала файла:
# Создаёт задачу планировщика OpenCodeRestart от SYSTEM с высшими правами,
# которая запускает ocrst.ps1 -NoElevate. Нужна один раз, чтобы ocrst не требовал UAC.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — задача от пользователя, Highest/Interactive.
# 26.49.3 (03.12.2026) — действие через ocrst-run.cmd (scriptblock, обход политики).
# 26.49.4 (03.12.2026) — ACL файла задачи для запуска без прав администратора.
# 26.49.5 (03.12.2026) — действие задачи указывает на Handlers\Restart.
# 26.49.6 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
