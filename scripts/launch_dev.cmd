@echo off
setlocal EnableExtensions
rem NetPulse masaustu gelistirici baslatici (scripts\ altindan depo kokune goreceli).
rem Kullanim: scripts\launch_dev.cmd = baslat | scripts\launch_dev.cmd --rebuild = yeniden derle + baslat

for %%I in ("%~dp0..") do set "ROOT=%%~fI\"
set "DEBUG_DIR=%ROOT%app-flutter\build\windows\x64\runner\Debug"
set "APP_EXE=%DEBUG_DIR%\netpulse_app.exe"
set "ENGINE_EXE=%DEBUG_DIR%\netpulse-engine.exe"

set "NEED_BUILD=0"
if /I "%~1"=="--rebuild" set "NEED_BUILD=1"
if not exist "%APP_EXE%" set "NEED_BUILD=1"
if not exist "%ENGINE_EXE%" set "NEED_BUILD=1"

if "%NEED_BUILD%"=="0" goto :launch

rem --- Yeniden derleme yolu: calisan surec varsa zorla kapatma, uyar ve bekle ---
tasklist /FI "IMAGENAME eq netpulse_app.exe" 2>nul | find /I "netpulse_app.exe" >nul
if not errorlevel 1 goto :running
tasklist /FI "IMAGENAME eq netpulse-engine.exe" 2>nul | find /I "netpulse-engine.exe" >nul
if not errorlevel 1 goto :running

echo NetPulse yeniden derleniyor...
if /I "%~1"=="--rebuild" goto :flutter_build
if not exist "%APP_EXE%" goto :flutter_build
goto :engine_build

:flutter_build
pushd "%ROOT%app-flutter"
call flutter build windows --debug
set "RC=%ERRORLEVEL%"
popd
if not "%RC%"=="0" (
    echo.
    echo HATA: flutter build windows --debug basarisiz oldu ^(kod %RC%^).
    pause
    exit /b %RC%
)

:engine_build
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%scripts\run_desktop_dev.ps1"
if errorlevel 1 (
    echo.
    echo HATA: Motor ^(netpulse-engine.exe^) derlenemedi veya kopyalanamadi.
    pause
    exit /b 1
)
if not exist "%APP_EXE%" (
    echo.
    echo HATA: %APP_EXE% bulunamadi.
    pause
    exit /b 1
)
if not exist "%ENGINE_EXE%" (
    echo.
    echo HATA: %ENGINE_EXE% bulunamadi.
    pause
    exit /b 1
)
goto :launch

:running
echo.
echo UYARI: NetPulse ^(netpulse_app.exe veya netpulse-engine.exe^) su an calisiyor.
echo Dosyalar kilitli oldugu icin yeniden derleme yapilamaz. Uygulamayi kapatip tekrar deneyin.
pause
exit /b 1

:launch
start "" /d "%DEBUG_DIR%" "%APP_EXE%"
exit /b 0
