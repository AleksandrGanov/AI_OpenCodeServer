@echo off
set "REQ=C:\OpenCode\ChControl\restart.request"
echo.>"%REQ%"
echo ocrst: запрос отправлен
powershell.exe -NoProfile -Command "Start-Sleep 10; $f=Get-ChildItem 'C:\OpenCode\ChControl\logs\*_ocrst.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if($f){Get-Content $f.FullName -Tail 12} else {Write-Host 'лог не найден: проверь задачу OpenCodeRestartWatcher'}"
