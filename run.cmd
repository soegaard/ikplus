@echo off
setlocal
set "racket_bin=%IKPLUS_RACKET%"
if not defined racket_bin (
    where racket.exe >nul 2>nul
    if errorlevel 1 (
        echo Install Racket and add it to PATH, or set IKPLUS_RACKET to its executable. 1>&2
        exit /b 1
    )
    set "racket_bin=racket.exe"
)
"%racket_bin%" -y "%~dp0run.rkt" %*
exit /b %errorlevel%
