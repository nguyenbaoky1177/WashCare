@echo off
cd /d "%~dp0"
sc query MSSQL$SQLEXPRESS | findstr RUNNING >nul || (
  echo SQL Server Express chua chay. Mo "Services", bam Start o "SQL Server (SQLEXPRESS)" roi chay lai.
  pause
  exit /b 1
)
if not exist backend\wwwroot\index.html (
  pushd frontend
  call npm install
  call npm run build
  popd
)
cd backend
dotnet build -nologo -v q || (pause & exit /b 1)
echo.
echo Web: http://localhost:5080   -   Nhan Ctrl+C de tat
start "" /b cmd /c "ping -n 8 127.0.0.1 >nul & start http://localhost:5080"
dotnet run --no-build
pause
