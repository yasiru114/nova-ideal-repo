@echo off
rem Starts the admin console on http://localhost:5173. Double-click, or run from any folder.
setlocal
cd /d "%~dp0admin-web"
if not exist "node_modules" call npm install
call npm run dev
pause
