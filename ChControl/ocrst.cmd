@echo off
schtasks /query /tn "OpenCodeRestart" >nul 2>&1
if errorlevel 1 (
  echo Задача OpenCodeRestart не установлена.
  echo Один раз запусти от администратора:
  echo   powershell -NoProfile -ExecutionPolicy Bypass -File C:\OpenCode\ChControl\install-ocrst-task.ps1
  exit /b 1
)
schtasks /run /tn "OpenCodeRestart" >nul 2>&1
if errorlevel 1 (
  echo Не удалось запустить задачу OpenCodeRestart.
  echo Запусти PowerShell от администратора и повтори.
  exit /b 2
)
echo ocrst: запущено
powershell.exe -NoProfile -Command "Start-Sleep 8; $f=Get-ChildItem 'C:\OpenCode\ChControl\logs\*_ocrst.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if($f){Get-Content $f.FullName -Tail 12}"
