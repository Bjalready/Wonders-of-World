@echo off
setlocal
cd /d "%~dp0"

set "SCRIPT=%~dpn0.ps1"

if not exist "%SCRIPT%" (
    for %%F in ("%~dp0*.ps1") do (
        set "SCRIPT=%%~fF"
        goto :run
    )
    echo [ERREUR] Aucun fichier .ps1 trouve dans %~dp0
    pause
    exit /b 1
)

:run
start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "%SCRIPT%"
exit /b 0
