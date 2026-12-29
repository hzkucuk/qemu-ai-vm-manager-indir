@echo off
rem Cozunurlugu pencere boyuna uyduran yardimciyi (ekran.cs) derler; her oturumda kendiliginden acilir.
rem Geri almak icin: "%ProgramFiles%\EkranBoyutu" klasorunu ve asagidaki Run degerini sil.
set EV=%ProgramFiles%\EkranBoyutu
set CSC=
for %%a in (FrameworkArm64 Framework64) do if not defined CSC if exist "%SystemRoot%\Microsoft.NET\%%a\v4.0.30319\csc.exe" set CSC=%SystemRoot%\Microsoft.NET\%%a\v4.0.30319\csc.exe
if not defined CSC exit /b 1
mkdir "%EV%" 2>nul
"%CSC%" /nologo /target:winexe /optimize "/out:%EV%\EkranBoyutu.exe" "%~dp0ekran.cs" > "%EV%\kurulum.txt" 2>&1
if not exist "%EV%\EkranBoyutu.exe" exit /b 1
reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run /v EkranBoyutu /t REG_SZ /d "\"%EV%\EkranBoyutu.exe\"" /f
exit /b 0
