@echo off
rem Deletes the local demo database so fresh demo data is created at the next start. Stop the backend first.
setlocal
cd /d "%~dp0backend"
if exist data rmdir /s /q data
if exist uploads rmdir /s /q uploads
echo Done. Start the backend again to load fresh demo data.
pause
