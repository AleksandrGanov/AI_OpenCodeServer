@echo off
set "REQ=C:\AIWork\1CLink\Handlers\restart.request"
echo.>"%REQ%"
echo ocrst: request sent
powershell.exe -NoProfile -Command "Start-Sleep 12; $f=Join-Path 'C:\AIWork\1CLink\Logs' ((Get-Date).ToString('yyyyMMdd') + '.log'); if (Test-Path $f) { Get-Content -Path $f -Encoding UTF8 | Select-String '\[OCRst\]' | Select-Object -Last 12 | ForEach-Object { $_.Line } } else { Write-Host 'no log: check OpenCodeRestartWatcher' }"
