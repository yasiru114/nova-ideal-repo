@echo off
rem Starts the NovaSys backend on http://localhost:8085 with demo data. Double-click, or run from any folder.
setlocal
cd /d "%~dp0backend"
if not exist "target\novasys-backend-1.0.0.jar" (
  echo Building the backend. The first build downloads libraries and takes a few minutes...
  call mvnw.cmd -q -B -DskipTests package
  if errorlevel 1 (
    echo The build failed. Run "mvnw.cmd -DskipTests package" in the backend folder to see why.
    pause
    exit /b 1
  )
)
echo NovaSys backend: http://localhost:8085   (wait for "Started NovaSysApplication")
echo Admin: admin@novasys.lk / Admin@123   Parent: 0771234567 / Parent@123   Driver: 0712345001 / Driver@123
java -jar target\novasys-backend-1.0.0.jar --spring.profiles.active=dev
pause
