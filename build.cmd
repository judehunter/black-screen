@echo off
setlocal
cd /d "%~dp0"
set "csc=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%csc%" set "csc=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%csc%" (
    echo The .NET Framework 4 compiler was not found.
    exit /b 1
)
if not exist bin mkdir bin
"%csc%" /nologo /target:winexe /platform:anycpu /optimize+ /warnaserror+ ^
    /win32manifest:app.manifest /win32icon:monitor.ico ^
    /reference:System.Drawing.dll /reference:System.Windows.Forms.dll ^
    /out:bin\BlackScreen.exe BlackScreen.cs
exit /b %errorlevel%
