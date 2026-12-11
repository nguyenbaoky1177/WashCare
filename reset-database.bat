@echo off
echo Xoa database GiatUiDb va tao lai du lieu mau o lan chay sau. Tat web truoc khi tiep tuc.
set /p ok=Go YES de xac nhan: 
if /i not "%ok%"=="YES" exit /b
sqlcmd -S ".\SQLEXPRESS" -C -Q "IF DB_ID('GiatUiDb') IS NOT NULL BEGIN ALTER DATABASE GiatUiDb SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE GiatUiDb; END"
echo Xong. Chay start.bat de tao lai.
pause
