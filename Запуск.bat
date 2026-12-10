@echo off
set "AHK_EXE=AutoHotkey32.exe"

REM ProgramFiles(x86) есть только на 64-битной Windows
if defined ProgramFiles(x86) set "AHK_EXE=AutoHotkey64.exe"

start "" "%~dp0%AHK_EXE%" "%~dp0Launcher.ahk"