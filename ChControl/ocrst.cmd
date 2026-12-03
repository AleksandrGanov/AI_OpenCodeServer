@echo off
set "REQ=C:\OpenCode\ChControl\restart.request"
echo.>"%REQ%"
echo ocrst: request sent
powershell.exe -NoProfile -Command "Start-Sleep 12; $f=Get-ChildItem 'C:\OpenCode\ChControl\logs\*_ocrst.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if($f){Get-Content -Path $f.FullName -Encoding UTF8 -Tail 12} else {Write-Host 'no log: check OpenCodeRestartWatcher'}"
