# ARM Windows'a sanal makine araçlarını kurar: sürücüler, 3B, OpenGL, pano, çözünürlük, Mac klasörü, yazıcı ve ayrı pencereler.
# Yeniden çalıştırmak zararsızdır. -Sessiz: soru sormaz, beklemez. -RustyFiles: RustyFiles dosya yöneticisini de kurar.
param([switch]$Sessiz, [switch]$RustyFiles)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$cd = $PSScriptRoot; $ev = "$env:ProgramFiles\QemuAraclari"; $eksik = @()
New-Item $ev -ItemType Directory -Force | Out-Null
Start-Transcript "$ev\kurulum.txt" -Force | Out-Null
function Adim($ad, $is) {
  Write-Host "-> $ad" -ForegroundColor Cyan
  try { & $is } catch { $script:eksik += $ad; Write-Host "   Olmadı: $_" -ForegroundColor Yellow }
}
function Gorev($ad, $betik, $tetik, $kim, $aciklama) {
  $ayar = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
  $is = New-ScheduledTaskAction -Execute "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$betik`""
  Register-ScheduledTask $ad -Action $is -Trigger $tetik -Principal $kim -Settings $ayar -Description $aciklama -Force | Out-Null
}
$sistem = New-ScheduledTaskPrincipal -UserId SYSTEM -RunLevel Highest
$herkes = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545'

if ($env:PROCESSOR_ARCHITECTURE -ne 'ARM64') { Write-Host 'Bu araçlar yalnız ARM Windows içindir.' -ForegroundColor Red; Stop-Transcript | Out-Null; if (-not $Sessiz) { Read-Host 'Enter' }; exit 1 }

Adim 'Ağ, bağlantı ve ekran sürücüleri' {
  foreach ($s in 'NetKVM', 'vioserial', 'viogpudo') {
    pnputil /add-driver "$cd\surucu\$s\*.inf" /install | Out-Null
    if ($LASTEXITCODE -notin 0, 259, 3010) { throw "$s ($LASTEXITCODE)" }
  }
}
Adim 'Çözünürlüğün pencereye uyması' { cmd /c "`"$cd\ekran.cmd`"" | Out-Null; if ($LASTEXITCODE) { throw 'yardımcı derlenemedi' } }

Adim '3B ekran sürücüsü' {
  $s = "$cd\viogpu3d"; $i = Get-AuthenticodeSignature "$s\viogpu3d.cat"
  if ($i.Status -ne 'Valid' -or $i.SignerCertificate.Subject -notlike '*Microsoft Windows Hardware Compatibility*') { throw 'sürücünün imzası geçerli değil' }
  # Hızlı başlatma açıkken 3B kartı ilk takıldığında Windows donabiliyor.
  powercfg /h off
  # Yalnız depoya konur; kart 3B açılınca görünür, Windows o zaman seçer.
  pnputil /add-driver "$s\viogpu3d.inf" | Out-Null
  if ($LASTEXITCODE -notin 0, 259, 3010) { throw "pnputil $LASTEXITCODE" }
  # Makine uykudan uyanınca programların kapanmasını önleyen düzeltilmiş çizim kitaplığı.
  foreach ($d in Get-Item "$env:windir\System32\DriverStore\FileRepository\viogpu3d.inf_*\neptune_umd_arm64.dll") {
    $f = $d.FullName
    if ((Get-FileHash $f).Hash -eq (Get-FileHash "$cd\neptune_umd_arm64.dll").Hash) { continue }
    takeown /f $f /a | Out-Null; takeown /f $d.DirectoryName /a | Out-Null
    icacls $d.DirectoryName /grant '*S-1-5-32-544:(OI)(CI)F' | Out-Null
    $izin = Get-Acl $f
    Rename-Item $f "$f.$(if (Test-Path "$f.asil") { Get-Random } else { 'asil' })"
    Copy-Item "$cd\neptune_umd_arm64.dll" $f; Set-Acl $f $izin
  }
}
Adim 'OpenGL' {
  Copy-Item "$cd\opengl\mesazink-x64.dll" "$env:windir\System32\mesazinkgl.dll" -Force
  Copy-Item "$cd\opengl\mesazink-onkapi-x64.dll" "$env:windir\System32\mesazink.dll" -Force
  $a = @{ MESA_GL_VERSION_OVERRIDE = '4.6COMPAT'; MESA_GLSL_VERSION_OVERRIDE = '460'; MESA_EXTENSION_OVERRIDE = '+GL_ARB_vertex_type_2_10_10_10_rev +GL_ARB_texture_buffer_object_rgb32' }
  foreach ($k in $a.Keys) { [Environment]::SetEnvironmentVariable($k, $a[$k], 'Machine') }
}
Adim 'Ekran kartı bekçisi' {
  Copy-Item "$cd\bekci.ps1" $ev -Force
  $temel = 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\BASICDISPLAY\0000'
  if ([int](Get-ItemProperty $temel -EA 0).ConfigFlags -band 1) { Set-Content "$ev\temel-ekran-kapali" 'Windows temel ekrani kapaliydi' }
  Gorev 'Ekran Kartı Bekçisi' "$ev\bekci.ps1" (New-ScheduledTaskTrigger -AtStartup) $sistem '3B açılıp kapanınca ekran kartını doğru sürücüde, OpenGL ayarını doğru hâlde tutar.'
  Start-ScheduledTask 'Ekran Kartı Bekçisi'
}
Adim 'Kopyala-yapıştır' {
  $h = Get-CimInstance Win32_Service -Filter "Name='vdservice' OR Name='spice-agent'" | select -First 1
  if ($h -and $h.PathName -notlike '*PanoPaylasimi*') { Write-Host '   Başka bir pano yardımcısı kurulu, ona dokunulmadı.'; return }
  $p = "$env:ProgramFiles\PanoPaylasimi"; New-Item $p -ItemType Directory -Force | Out-Null
  if ($h) { Stop-Service $h.Name -Force; Get-Process vdagent -EA 0 | Stop-Process -Force; Start-Sleep 1 }
  Copy-Item "$cd\pano\*.exe" $p -Force
  if (-not $h) { & "$p\vdservice.exe" install | Out-Null }
  $h = Get-CimInstance Win32_Service | ? PathName -like '*PanoPaylasimi*' | select -First 1
  if (-not $h) { throw 'hizmet kurulamadı' }
  Set-Service $h.Name -StartupType Automatic; Start-Service $h.Name -EA 0
}
Adim 'Mac klasörü' {
  $a = 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters'
  Set-ItemProperty $a FileSizeLimitInBytes -1 -Type DWord
  Set-ItemProperty $a FileAttributesLimitInBytes 0x2000000 -Type DWord
  Set-Service WebClient -StartupType Automatic; Restart-Service WebClient -Force
  Copy-Item "$cd\klasor.ps1" $ev -Force
  Gorev 'Mac Klasörü' "$ev\klasor.ps1" (New-ScheduledTaskTrigger -AtLogOn) $herkes 'Uygulamada paylaşılan Mac klasörünü sürücü olarak bağlar.'
  Start-ScheduledTask 'Mac Klasörü'
}
Adim 'Mac yazıcıları' {
  Copy-Item "$cd\yazici.ps1" $ev -Force
  Gorev 'Mac Yazıcıları' "$ev\yazici.ps1" (New-ScheduledTaskTrigger -AtLogOn) $sistem 'Uygulamada açılan Mac yazıcılarını ekler.'
  Start-ScheduledTask 'Mac Yazıcıları'
}
Adim 'Ayrı pencereler' {
  $csc = "$env:windir\Microsoft.NET\FrameworkArm64\v4.0.30319\csc.exe"
  $yeni = "$ev\yeni.exe"; $exe = "$ev\MacPencereleri.exe"
  & $csc /nologo /target:winexe /optimize /codepage:65001 "/out:$yeni" "/lib:$(Split-Path $csc)\WPF" /r:System.Core.dll /r:UIAutomationClient.dll /r:UIAutomationTypes.dll /r:WindowsBase.dll "$cd\pencereler.cs"
  if ($LASTEXITCODE) { throw 'yardımcı derlenemedi' }
  Get-Process MacPencereleri -EA 0 | Stop-Process -Force; Start-Sleep 1
  Move-Item $yeni $exe -Force
  # Elle kurulmuş eski kopya ikinci kez açılmasın.
  Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' MacPencereleri -EA 0
  Set-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' MacPencereleri "`"$exe`""
  # Gezgin üstünden açılınca yönetici yetkisi almaz.
  Start-Process "$env:windir\explorer.exe" "`"$exe`""
}

if (-not $Sessiz -and -not $RustyFiles) {
  Write-Host "`nRustyFiles: hızlı, ücretsiz bir dosya yöneticisi (isteğe bağlı, ~55 MB iner). Kurulum dosyası imzalı değil; Windows Defender yanlışlıkla engelleyebilir."
  $RustyFiles = (Read-Host 'Kurulsun mu? (e/H)') -match '^[eEyY]'
}
if ($RustyFiles) {
  Adim 'RustyFiles' {
    Copy-Item "$cd\rustyfiles.ps1" $ev -Force
    $a = "-NoProfile -ExecutionPolicy Bypass -File `"$ev\rustyfiles.ps1`""
    # Windows kurulurken inmesi beklenmez; arkada iner.
    if ($Sessiz) { Start-Process powershell $a -WindowStyle Hidden }
    else { Write-Host '   İniyor (yaklaşık 55 MB)...'; $s = Start-Process powershell $a -NoNewWindow -PassThru; $h = $s.Handle; $s.WaitForExit(); if ($s.ExitCode) { throw "kurulamadı ($($s.ExitCode))" } }
  }
}
Copy-Item "$cd\surum.txt" $ev -Force
Set-Content "$ev\sonuc.txt" $(if ($eksik) { "EKSIK: $($eksik -join ', ')" } else { 'TAMAM' }) -Encoding UTF8
if ($eksik) { Write-Host "`nKurulamayan: $($eksik -join ', '). Ayrıntı: $ev\kurulum.txt" -ForegroundColor Yellow }
else { Write-Host "`nHepsi kuruldu. 3B için Windows'u KAPAT (yeniden başlatma değil), sonra uygulamadan 3B hızlandırmayı aç." -ForegroundColor Green }
Stop-Transcript | Out-Null
if (-not $Sessiz) { Read-Host 'Kapatmak için Enter' | Out-Null }
exit [int][bool]$eksik
