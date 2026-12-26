@echo off
chcp 65001 >nul
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0realme_tool.ps1"
if errorlevel 1 (
    echo.
    echo [ERRO] O script encerrou com erro. Verifique se o PowerShell esta disponivel.
    pause
)
