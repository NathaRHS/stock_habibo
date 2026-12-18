@echo off
setlocal

set "PROJECT_ROOT=%~dp0"
set "BACKEND_DIR=%PROJECT_ROOT%Backend"
set "FRONTEND_DIR=%PROJECT_ROOT%web-react-js"
set "SCRCPY_DIR=%USERPROFILE%\Desktop\scrcpy-win64-v5.0.1\scrcpy-win64-v5.0.1"

echo ======================================================
echo              DEMARRAGE DU WMS HABIBO
echo ======================================================
echo.

if not exist "%BACKEND_DIR%\pom.xml" (
    echo [ERREUR] Backend introuvable :
    echo %BACKEND_DIR%
    pause
    exit /b 1
)

if not exist "%FRONTEND_DIR%\package.json" (
    echo [ERREUR] Frontend introuvable :
    echo %FRONTEND_DIR%
    pause
    exit /b 1
)

where mvn >nul 2>nul
if errorlevel 1 (
    echo [ERREUR] Maven n'est pas disponible dans le PATH.
    echo Installe Maven ou ajoute son dossier bin dans le PATH.
    pause
    exit /b 1
)

where npm >nul 2>nul
if errorlevel 1 (
    echo [ERREUR] npm n'est pas disponible dans le PATH.
    echo Installe Node.js avant de lancer le projet.
    pause
    exit /b 1
)

netstat -ano | findstr /r /c:":3307 .*LISTENING" >nul
if errorlevel 1 (
    echo [ERREUR] MySQL ne repond pas sur le port 3307. Demarre le service MySQL.
    pause
    exit /b 1
)

echo [1/4] Arret des instances deja lancees...
taskkill /IM scrcpy.exe /F >nul 2>nul
rem Ferme les anciennes fenetres Backend/Site, puis ce qui occupe les ports 8080 et 5173.
powershell -NoProfile -Command "$ids = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'cmd.exe' -and $_.CommandLine -match 'mvn spring-boot:run|npm run dev' } | ForEach-Object ProcessId); $ids += @(Get-NetTCPConnection -LocalPort 8080,5173 -State Listen -ErrorAction SilentlyContinue | ForEach-Object OwningProcess); $ids | Sort-Object -Unique | ForEach-Object { taskkill /PID $_ /T /F }" >nul 2>nul
timeout /t 2 /nobreak >nul

echo [2/4] Ouverture du backend Spring Boot...
start "WMS Habibo - Backend" cmd /k "cd /d ""%BACKEND_DIR%"" && mvn spring-boot:run"

echo       Attente du backend...
set /a essais=0
:attente_backend
timeout /t 2 /nobreak >nul
netstat -ano | findstr /r /c:":8080 .*LISTENING" >nul
if not errorlevel 1 goto backend_pret
set /a essais+=1
if %essais% lss 60 goto attente_backend
echo [ERREUR] Le backend n'a pas demarre. Lis la fenetre "WMS Habibo - Backend".
pause
exit /b 1
:backend_pret

echo [3/4] Ouverture du frontend React...
start "WMS Habibo - Frontend" cmd /k "cd /d ""%FRONTEND_DIR%"" && npm run dev"
timeout /t 6 /nobreak >nul
start "" "http://localhost:5173"

echo [4/4] Telephone...
if not exist "%SCRCPY_DIR%\adb.exe" (
    echo       scrcpy absent sur ce PC : etape ignoree.
    goto fin
)
"%SCRCPY_DIR%\adb.exe" -d reverse tcp:8080 tcp:8080
if errorlevel 1 (
    echo [ATTENTION] Telephone non detecte. Branche-le, active le debogage USB,
    echo             puis relance ce script.
    goto fin
)
start "" "%SCRCPY_DIR%\scrcpy.exe" -d

:fin
echo.
echo Backend : http://localhost:8080
echo Site    : http://localhost:5173
echo.
pause
endlocal
