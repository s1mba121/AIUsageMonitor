@echo off
call "%~dp0Run.cmd" --build
exit /b %errorlevel%
