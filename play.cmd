@echo off
rem Builds the server and starts the game. Needs the .NET SDK (8 or later) and Godot 4.7 or later, standard version.
rem Everything after play.cmd goes to the game, for example:  play.cmd --play neon --set guests.max=60
setlocal
cd /d "%~dp0"

where dotnet >nul 2>nul
if errorlevel 1 (
  echo The .NET SDK is missing: https://dotnet.microsoft.com/download
  pause
  exit /b 1
)
dotnet build -c Release --nologo -v q
if errorlevel 1 (
  pause
  exit /b 1
)

if not defined GODOT call :find
if not defined GODOT (
  echo Godot was not found. Download the standard version from https://godotengine.org/download
  echo and put it in this folder, or write its path in the GODOT environment variable.
  pause
  exit /b 1
)
if not exist clients\godot\.godot "%GODOT%" --headless --path clients\godot --import >nul 2>nul
start "" "%GODOT%" --path clients\godot -- %*
exit /b 0

rem In the PATH, in this folder, or in the folder above.
:find
for /f "delims=" %%g in ('where godot 2^>nul') do set "GODOT=%%g"
for /d %%d in (".." "..\Godot_v4*" "." "Godot_v4*") do for %%g in ("%%~d\Godot_v4*.exe") do (
  echo %%g| findstr /i "console mono" >nul || set "GODOT=%%~fg"
)
exit /b 0
