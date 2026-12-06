@echo off
if exist "%~dp0rojo-sync.exe" (
    "%~dp0rojo-sync.exe" %*
) else (
    python "%~dp0sync_cli.py" %*
)
