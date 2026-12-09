
@echo off
set "SCRIPT=%~dp0no-ejecutar.ps1"

if not exist "%SCRIPT%" (
    echo No se encuentra el archivo PS1.
    pause
    exit /b
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File ""%SCRIPT%""'"
