@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "& ([scriptblock]::Create((Get-Content -Raw 'C:\AI_Work\OpenCode\Handlers\Restart\ocrst-run.ps1'))) -NoElevate"
