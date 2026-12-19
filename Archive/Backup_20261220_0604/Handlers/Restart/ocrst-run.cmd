@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "& ([scriptblock]::Create((Get-Content -Raw 'C:\AIWork\1CLink\Handlers\Restart\ocrst-run.ps1'))) -NoElevate"
