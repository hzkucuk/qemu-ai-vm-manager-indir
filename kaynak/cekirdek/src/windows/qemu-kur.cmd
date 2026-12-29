@echo off
rem Kurulum CD'sinden calisir. surucu: Windows ilk acilirken; son: ilk oturumda.
set KAPI=\\.\Global\local.kurulum
if "%1"=="son" goto son

rem TPM acikken Windows diski kendiliginden sifreler; kurtarma anahtari sorulmasin diye kapali.
reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f
rem Ag surucusu burada kurulmaz: internet varken ilk acilis guncelleme arayip uzar.
for %%a in (vioserial viogpudo) do pnputil /add-driver "%~dp0surucu\%%a\*.inf" /install
call "%~dp0ekran.cmd"
(echo ayar> %KAPI%) 2>nul
exit /b 0

:son
rem Windows, UEFI goruntusunu ayri bir ekran sanip pencereleri oraya koyar; yalniz gorunen ekran kalsin.
displayswitch.exe 1
pnputil /add-driver "%~dp0surucu\NetKVM\*.inf" /install
rem Uyutulan makinenin saati uyudugu kadar geri kalir; gorev bes dakikada bir internetten duzeltir.
reg add HKLM\SYSTEM\CurrentControlSet\Services\W32Time\Config /v MaxPosPhaseCorrection /t REG_DWORD /d 0xFFFFFFFF /f
schtasks /create /f /tn SaatEsitle /ru SYSTEM /sc minute /mo 5 /tr "cmd /c net start w32time & w32tm /resync /force"
rem Kurulum, hesap adindaki Turkce harfleri bozar; hesap sade adla acilir, gorunen ad burada duzelir.
powershell -NoProfile -Command "$k = Get-Content -Encoding UTF8 '%~dp0ad.txt'; Set-LocalUser -Name $k[0] -FullName $k[1]"
rem Araclar kurulamazsa Windows yine kullanilir; uygulamadaki dugmeyle yeniden kurulur.
set EK=
if exist "%~dp0rustyfiles.txt" set EK=-RustyFiles
if exist "%~dp0araclar\kur.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0araclar\kur.ps1" -Sessiz %EK%
rem Windows sayiyi bir fazla isler; 0 yazilinca sonraki acilista giris ekrani gelir ve sakli parola silinir.
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v AutoLogonCount /t REG_DWORD /d 0 /f
rem Parola, Windows'un sakladigi cevap dosyasinda kalmasin.
for %%a in (unattend-original.xml unattend.xml Unattend\unattend.xml) do if exist "%SystemRoot%\Panther\%%a" del /f /q "%SystemRoot%\Panther\%%a"
(echo bitti> %KAPI%) 2>nul
exit /b 0
