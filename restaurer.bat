@echo off
setlocal
title WMS Habibo - Restaurer la demo

set "BACKEND_DIR=%~dp0Backend"
set "RESTAURATION=%~dp0demo\restaurer.ps1"

rem Le dump (absent de GitHub) est cherche ici, puis dans le dossier parent, puis dans les sauvegardes.
set "DUMP=%~dp0stock_habibo_2026-12-12_demo.sql"
if not exist "%DUMP%" set "DUMP=%~dp0..\stock_habibo_2026-12-12_demo.sql"
if not exist "%DUMP%" set "DUMP=D:\DOSSIER_STAGE\sauvegardes\stock_habibo_2026-12-12_demo.sql"
if not exist "%DUMP%" (
    echo [ERREUR] Dump introuvable : %DUMP%
    pause
    exit /b 1
)

echo La base va etre remplacee par la demo. Tout ce qui a ete fait depuis sera perdu.
set "REPONSE="
set /p REPONSE=Tapez OUI pour continuer :
if /i not "%REPONSE%"=="OUI" (
    echo Annule. Rien n'a ete modifie.
    pause
    exit /b 0
)

echo.
echo [1/3] Arret du backend...
rem Ferme la fenetre du backend, puis ce qui occupe le port 8080.
powershell -NoProfile -Command "$ids = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'cmd.exe' -and $_.CommandLine -match 'mvn spring-boot:run' } | ForEach-Object ProcessId); $ids += @(Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue | ForEach-Object OwningProcess); $ids | Sort-Object -Unique | ForEach-Object { taskkill /PID $_ /T /F }" >nul 2>nul
timeout /t 3 /nobreak >nul

echo [2/3] Restauration de la base...
powershell -NoProfile -ExecutionPolicy Bypass -File "%RESTAURATION%" -Sauvegarde "%DUMP%" -Oui
if errorlevel 1 (
    echo.
    echo [ERREUR] La restauration a echoue. Le backend n'est pas relance.
    pause
    exit /b 1
)

echo [3/3] Redemarrage du backend...
start "WMS Habibo - Backend" cmd /k "cd /d ""%BACKEND_DIR%"" && mvn spring-boot:run"

echo.
echo Termine. Attends "Started DemoApplication", puis reconnecte-toi sur le site.
echo.
pause
endlocal
