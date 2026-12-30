@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT set "GODOT=D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=godot"
"%GODOT%" --path "%CD%" %*
if errorlevel 1 pause
