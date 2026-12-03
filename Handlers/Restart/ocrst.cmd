@echo off
set "REQ=C:\AI_Work\OpenCode\Handlers\restart.request"
echo.>"%REQ%"
echo ocrst: request sent
powershell.exe -NoProfile -Command "Start-Sleep 12; $f=Join-Path 'C:\AI_Work\OpenCode\Handlers\Logs' ((Get-Date).ToString('yyyyMMdd') + '.log'); if (Test-Path $f) { Get-Content -Path $f -Encoding UTF8 | Select-String '\[ocrst\]' | Select-Object -Last 12 | ForEach-Object { $_.Line } } else { Write-Host 'no log: check OpenCodeRestartWatcher' }"
