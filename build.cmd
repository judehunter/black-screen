@echo off
setlocal
cd /d "%~dp0" || exit /b 1
set "csc=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%csc%" set "csc=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%csc%" (
    echo The .NET Framework 4 compiler was not found.
    exit /b 1
)
if not exist bin mkdir bin || exit /b 1
set "common=/nologo /platform:anycpu /optimize+ /warnaserror+ /resource:LICENSE,BlackScreen.LICENSE /reference:System.Drawing.dll /reference:System.Windows.Forms.dll"
if /i "%~1"=="test" goto test
"%csc%" %common% /target:winexe /win32manifest:app.manifest /win32icon:monitor.ico ^
    /out:bin\BlackScreen.exe BlackScreen.cs windows\Shortcut.cs
exit /b %errorlevel%

:test
"%csc%" %common% /target:exe /main:Tests /out:bin\Tests.exe ^
    BlackScreen.cs windows\Shortcut.cs windows\Tests.cs
if errorlevel 1 exit /b 1
bin\Tests.exe
exit /b %errorlevel%
