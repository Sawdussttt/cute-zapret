@echo off
rem Install-ZapretKawaii.cmd — обёртка для Install-ZapretKawaii.ps1 (Zapret2 v22.0.1.15)
rem Запуск: двойной щелчок либо: Install-ZapretKawaii.cmd [-RootDir R:\Dev] [-ForceLight] [-NoShortcuts] [-Quiet]
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-ZapretKawaii.ps1" %*
set ERR=%errorlevel%
echo.
if not "%ERR%"=="0" (
  echo [kawaii] Установка завершилась с ошибкой ^(код %ERR%^).
) else (
  echo [kawaii] Установка завершена.
)
pause
exit /b %ERR%
