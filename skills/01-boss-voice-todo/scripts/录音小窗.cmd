@echo off
rem Double-click to open the recording window (records only what the PC plays, never the microphone).
rem Recordings go to the Recordings folder inside Documents. To choose another folder add:  -OutDir "D:\some folder"
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0rec_window.ps1" %*
