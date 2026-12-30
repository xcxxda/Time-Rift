@echo off
setlocal
cd /d "%~dp0"
set "RIFT_NODE=%CD%\runtime\node.exe"
set "GODOT=%CD%\runtime\Godot_v4.8-stable_win64.exe"
if not exist "%RIFT_NODE%" goto :missing
if not exist "%GODOT%" (
  if not exist "runtime\Godot.zip" goto :missing
  echo Preparing Godot for the first launch. Please wait...
  "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "Expand-Archive -LiteralPath 'runtime\Godot.zip' -DestinationPath 'runtime' -Force -ErrorAction Stop"
  if errorlevel 1 goto :missing
)
if not exist "%GODOT%" goto :missing
if not exist "GodotV1\project.godot" goto :missing
"%GODOT%" --path "%CD%\GodotV1" %*
if errorlevel 1 pause
exit /b
:missing
echo Please extract the full ZIP into a writable folder before launching.
pause
exit /b 1
