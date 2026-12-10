@echo off
setlocal EnableExtensions
title Temporary Cleaning Program from C.K.

:: ================= SETTINGS =================
:: Only files older than this many days are deleted from the temp folders
set KEEP_DAYS=1
:: 1 = scheduled run is hidden (brief flash only), 0 = visible window
set HIDE_WINDOW=0
set TASK_NAME=Weekly Windows Clean
set LOG=%~dp0win_clean.log
:: ============================================

:: --- Admin check ---
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%1 ' -Verb RunAs"
    exit /b
)
cd /d "%~dp0"

:: --- Modes ---
:: "scheduled" = run by Task Scheduler: logged
:: "auto"      = manual one-click: logged, closes itself
set SCHEDULED=0
if /i "%~1"=="scheduled" (
    if "%HIDE_WINDOW%"=="1" if /i not "%~2"=="child" (
        set "SELF=%~f0"
        powershell -NoProfile -WindowStyle Hidden -Command "Start-Process -FilePath $env:SELF -ArgumentList 'scheduled','child' -WindowStyle Hidden"
        exit /b
    )
    set SCHEDULED=1
    call :rotate_log
    call :run_logged >> "%LOG%" 2>&1
    exit /b
)
if /i "%~1"=="auto" (
    call :rotate_log
    call :run_logged >> "%LOG%" 2>&1
    echo Cleaning finished. Log: %LOG%
    timeout /t 4 >nul
    exit /b
)

:menu
cls
echo ========================================
echo  Temporary Cleaning Program from C.K.
echo ========================================
echo  0. RUN ALL  (steps 1 to 6, in this order)
echo ----------------------------------------
echo  1. Clean user's temporary folder older than %KEEP_DAYS% days
echo  2. Clean Windows temporary folder older than %KEEP_DAYS% days
echo  3. Empty Recycle Bin
echo  4. Clear Windows Update Cache
echo  5. Clear Thumbnail/Icon Cache
echo  6. Flush DNS Cache
echo ========================================
echo  Separate (NOT part of RUN ALL)
echo ========================================
echo  7. Empty Downloads folder
echo ========================================
echo  For Expert Users
echo ========================================
echo  8. Repair Windows System (DISM + SFC)
echo ========================================
echo  Weekly automation / Installation
echo ========================================
echo  9. Install weekly scheduled cleaning
echo 10. Remove weekly scheduled cleaning
echo 11. Show last log entries
echo ========================================
echo 12. Exit
echo.

set "choice="
set /p "choice=Enter the number of the desired option: "

if "%choice%"=="0"  (call :run_logged & goto afterrun)
if "%choice%"=="1"  (call :clean_user_temp & goto afterrun)
if "%choice%"=="2"  (call :clean_windows_temp & goto afterrun)
if "%choice%"=="3"  (call :empty_recycle_bin & goto afterrun)
if "%choice%"=="4"  (call :update_cache & goto afterrun)
if "%choice%"=="5"  (call :thumbnail_cache & goto afterrun)
if "%choice%"=="6"  (call :flush_dns & goto afterrun)
if "%choice%"=="7"  (call :empty_downloads & goto afterrun)
if "%choice%"=="8"  (call :repair_system & goto afterrun)
if "%choice%"=="9"  (call :install_task & goto afterrun)
if "%choice%"=="10" (call :remove_task & goto afterrun)
if "%choice%"=="11" (call :show_log & goto afterrun)
if "%choice%"=="12" goto exit_program

echo Enter a valid choice.
pause
goto menu

:afterrun
echo.
echo Done.
pause
goto menu

:: ======================= RUNNERS =======================
:run_logged
for /f %%B in ('powershell -NoProfile -Command "(Get-PSDrive C).Free"') do set "BEFORE=%%B"
echo ===== Cleaning started: %date% %time% =====
call :run_all
for /f %%A in ('powershell -NoProfile -Command "(Get-PSDrive C).Free"') do set "AFTER=%%A"
for /f %%M in ('powershell -NoProfile -Command "[math]::Round(([int64]$env:AFTER-[int64]$env:BEFORE)/1MB)"') do echo Space freed on C: approx %%M MB
echo ===== Cleaning finished: %date% %time% =====
echo.
exit /b

:: Order: files first, then update cache (needs services), then caches, DNS last.
:run_all
call :clean_user_temp
call :clean_windows_temp
call :empty_recycle_bin
call :update_cache
call :thumbnail_cache
call :flush_dns
exit /b

:: Keeps the log under ~1 MB (one old copy is kept as .old)
:rotate_log
if exist "%LOG%" for %%F in ("%LOG%") do if %%~zF gtr 1000000 move /y "%LOG%" "%LOG%.old" >nul
exit /b

:: ======================= HELPERS =======================
:: Deletes files older than KEEP_DAYS (and then-empty old folders) inside a folder.
:: Never touches the folder itself; does nothing if it does not exist.
:wipe_old
if not exist "%~1" exit /b
set "WP=%~1"
powershell -NoProfile -Command "$p=$env:WP; $d=(Get-Date).AddDays(-[int]$env:KEEP_DAYS); Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt $d } | Remove-Item -Force -ErrorAction SilentlyContinue; Get-ChildItem -LiteralPath $p -Recurse -Force -Directory -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Length } -Descending | Where-Object { $_.LastWriteTime -lt $d -and -not (Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue) } | Remove-Item -Force -ErrorAction SilentlyContinue"
exit /b

:: Wipes EVERYTHING inside a folder (used only for Downloads, after confirmation)
:wipe_all
if not exist "%~1" exit /b
pushd "%~1" 2>nul || exit /b
del /q /f /s * >nul 2>&1
for /d %%D in (*) do rd /s /q "%%D" >nul 2>&1
popd
exit /b

:: ======================= TASKS =======================
:clean_user_temp
echo Cleaning user's temporary folder (older than %KEEP_DAYS% days)...
call :wipe_old "%TEMP%"
call :wipe_old "%LocalAppData%\Temp"
exit /b

:clean_windows_temp
echo Cleaning Windows temporary folder (older than %KEEP_DAYS% days)...
call :wipe_old "%SystemRoot%\Temp"
exit /b

:empty_recycle_bin
echo Emptying Recycle Bin (all drives)...
powershell -NoProfile -Command "Clear-RecycleBin -Force -ErrorAction SilentlyContinue"
exit /b

:update_cache
echo Checking Windows Update state...
set "UBUSY="
tasklist /fi "imagename eq TiWorker.exe" 2>nul | find /i "TiWorker.exe" >nul && set "UBUSY=an update is being installed"
tasklist /fi "imagename eq MoUsoCoreWorker.exe" 2>nul | find /i "MoUsoCoreWorker.exe" >nul && set "UBUSY=Windows Update is scanning or downloading"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" >nul 2>&1 && set "UBUSY=a restart is pending after updates"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending" >nul 2>&1 && set "UBUSY=a restart is pending after updates"
if defined UBUSY (
    echo Skipping Windows Update cache: %UBUSY%.
    exit /b
)
echo Clearing Windows Update cache (older than %KEEP_DAYS% days)...
net stop wuauserv >nul 2>&1
net stop bits >nul 2>&1
call :wipe_old "%SystemRoot%\SoftwareDistribution\Download"
net start bits >nul 2>&1
net start wuauserv >nul 2>&1
exit /b

:thumbnail_cache
:: Same approach as the original script: delete the cache files, never touch Explorer
echo Clearing thumbnail cache...
del /s /q /f "%LocalAppData%\Microsoft\Windows\Explorer\thumbcache_*.db" >nul 2>&1
del /s /q /f "%LocalAppData%\Microsoft\Windows\Explorer\iconcache_*.db" >nul 2>&1
exit /b

:flush_dns
echo Flushing DNS cache...
ipconfig /flushdns >nul
exit /b

:: ======================= SEPARATE =======================
:empty_downloads
echo.
echo This will DELETE EVERYTHING in %USERPROFILE%\Downloads
choice /c YN /m "Are you sure"
if errorlevel 2 exit /b
echo Emptying Downloads folder...
call :wipe_all "%USERPROFILE%\Downloads"
exit /b

:: ======================= EXPERT =======================
:repair_system
echo Running DISM (this can take a while)...
DISM /Online /Cleanup-Image /RestoreHealth
echo Running SFC...
sfc /scannow
exit /b

:: ======================= WEEKLY TASK / INSTALLATION =======================
:install_task
echo.
echo NOTE: the task points to this file's location:
echo   %~f0
echo Keep it in a permanent folder (e.g. C:\Tools), NOT in Downloads.
echo.
set "TDAY="
set "TTIME="
set /p "TDAY=Day (MON,TUE,WED,THU,FRI,SAT,SUN) [SUN]: "
set /p "TTIME=Time in 24h format HH:MM [12:00]: "
if not defined TDAY set TDAY=SUN
if not defined TTIME set TTIME=12:00
schtasks /create /tn "%TASK_NAME%" /tr "\"%~f0\" scheduled" /sc weekly /d %TDAY% /st %TTIME% /rl highest /f
if errorlevel 1 (
    echo Failed to create the task.
    exit /b
)
:: Run as soon as possible if the PC was off at the scheduled time; allow on battery
powershell -NoProfile -Command "$s=New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries; Set-ScheduledTask -TaskName '%TASK_NAME%' -Settings $s | Out-Null"
echo Weekly task installed: %TDAY% at %TTIME%.
exit /b

:remove_task
schtasks /delete /tn "%TASK_NAME%" /f
exit /b

:show_log
if not exist "%LOG%" (
    echo No log yet.
    exit /b
)
powershell -NoProfile -Command "Get-Content -Path '%LOG%' -Tail 25"
exit /b

:exit_program
echo Thank you for using the program!
timeout /t 2 >nul
exit /b
