# Версия файла: 26.49.5 от 04.12.2026
# Название файла: install-rulescopier-task.ps1
# Один раз создаёт задачу RulesCopier: каждые 5 минут под текущим пользователем Ганов.
$ErrorActionPreference = "Stop"

if ($env:USERNAME -ine "Ганов") {
    Write-Host "Запусти от пользователя Ганов (сейчас: $env:USERNAME)." -ForegroundColor Red
    exit 1
}

$cli = if (Test-Path "H:\1CLink\CLI") { "H:\1CLink\CLI" } else { "\\server\1CLink\CLI" }
$script = Join-Path $cli "RulesCopier.ps1"
$vbs = Join-Path $cli "RulesCopier.vbs"
if (-not (Test-Path $script)) {
    Write-Host "Не найден $script" -ForegroundColor Red
    exit 1
}
if (-not (Test-Path $vbs)) {
    Write-Host "Не найден $vbs" -ForegroundColor Red
    exit 1
}

$action = "wscript.exe //B //Nologo `"$vbs`""
schtasks /create /tn "RulesCopier" /tr $action /sc minute /mo 5 /ru "$env:USERDOMAIN\$env:USERNAME" /it /f | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Не удалось создать задачу RulesCopier." -ForegroundColor Red
    exit 1
}
schtasks /run /tn "RulesCopier" | Out-Null
Write-Host "Задача RulesCopier создана: каждые 5 минут, пользователь $env:USERNAME."

# Краткое описание функционала файла:
# Создаёт задачу планировщика RulesCopier, которая каждые 5 минут под текущим
# пользователем Ганов запускает RulesCopier.ps1 без окна. Запускается один раз.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — проверка пользователя «Ганов» (кириллица), а не «Ganov».
# 26.49.3 (03.12.2026) — файл перенесён в Handlers\Guard.
# 26.49.4 (03.12.2026) — запуск через RulesCopier.vbs: без окна PowerShell.
# 26.49.5 (04.12.2026) - путь Handlers\Guard.
