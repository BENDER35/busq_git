@echo off
rem Lanzador Windows para busq git (delega en el .ps1 de esta carpeta)
setlocal
powershell -ExecutionPolicy Bypass -File "%~dp0busq-git.ps1" %*
exit /b %ERRORLEVEL%
