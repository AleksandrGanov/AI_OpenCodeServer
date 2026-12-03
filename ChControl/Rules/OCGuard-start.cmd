@echo off
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\OpenCode\ChControl\Rules\OCGuard.ps1" -Port 4097 -BackendPort 5097
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\OpenCode\ChControl\Rules\OCGuard.ps1" -Port 4098 -BackendPort 5098
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\OpenCode\ChControl\Rules\OCGuard.ps1" -Port 4099 -BackendPort 5099
