@echo off
rem Serves the mobile app (web build) on http://localhost:8090. Double-click, or run from any folder.
setlocal
cd /d "%~dp0"
node scripts\serve-mobile-web.mjs
pause
