@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "& ([scriptblock]::Create((Get-Content -Raw 'C:\OpenCode\ChControl\Commands\ocrst-watch.ps1')))"
