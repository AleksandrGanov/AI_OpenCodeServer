@echo off
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\OpenCode\ChControl\ОCGuard\OCGuard.ps1" -Port 4097 -BackendPort 5097
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\OpenCode\ChControl\ОCGuard\OCGuard.ps1" -Port 4098 -BackendPort 5098
