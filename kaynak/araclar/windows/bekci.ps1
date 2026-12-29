# 3B'li ve 3B'siz ekran kartı Windows için iki ayrı aygıttır; ikisi de kendi sürücüsünde kalmalı.
# Windows 3B sürücüsünü bir karta kurarken o an takılı olmayan öbür kartı da "yeniden kurulacak" diye işaretler
# ve 3B'siz karta da 3B sürücüsünü verir: ekran 800x600 ya da kara kalır. Bu görev her açılışta bunu önler, olduysa düzeltir.
$ErrorActionPreference = 'SilentlyContinue'
$k = $PSScriptRoot
$e = 'HKLM:\SYSTEM\CurrentControlSet\Enum'
$temel = "$e\ROOT\BASICDISPLAY\0000"
$dogru = @{ 'PCI\VEN_1AF4&DEV_1050&SUBSYS_11001AF4&REV_01' = 'VioGpuDod', 'viogpudo.sys'; 'PCI\VEN_1AF4&DEV_1050&SUBSYS_113D1AF4&REV_01' = 'VioGpu3D', 'viogpu3d.sys' }
function yaz($m) { Add-Content "$k\bekci.log" "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss') $m" }
function kur($kimlik, $sys) {
  $inf = Get-ChildItem "$env:windir\INF\oem*.inf" | ? { Select-String -Path $_.FullName -Pattern "\\$([regex]::Escape($sys))\s*$" -Quiet } | select -Last 1
  if (-not $inf) { return 'inf yok' }
  if (-not ('Surucu3B.Nd' -as [type])) { Add-Type -Namespace Surucu3B -Name Nd -MemberDefinition '[DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool UpdateDriverForPlugAndPlayDevicesW(IntPtr pencere, string kimlik, string inf, uint bayrak, out bool yeniden);' }
  $y = $false
  $r = [Surucu3B.Nd]::UpdateDriverForPlugAndPlayDevicesW([IntPtr]::Zero, $kimlik, $inf.FullName, 1, [ref]$y); $h = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
  "$($inf.Name) sonuc=$r hata=$(if ($r) { 0 } else { $h }) yeniden=$y"
}
# OpenGL'i 3B kartına yalnız kart çalışırken bağlar; 3B kapalıyken Windows'un kendi OpenGL'i kalsın, programlar açılabilsin.
function opengl {
  $o = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\OpenGLDrivers\MSOGL'
  $var = (Test-Path "$env:windir\System32\mesazinkgl.dll") -and (Get-PnpDevice -PresentOnly -Class Display | ? { $_.InstanceId -like 'PCI\VEN_1AF4&DEV_1050&SUBSYS_113D*' -and $_.Status -eq 'OK' })
  if ($var -and (Get-ItemProperty $o).DLL -ne 'mesazink.dll') {
    New-Item $o -Force | Out-Null; Set-ItemProperty $o DLL 'mesazink.dll'
    foreach ($d in @(@('DriverVersion', 1), @('Flags', 1), @('Version', 2))) { Set-ItemProperty $o $d[0] $d[1] -Type DWord }
    yaz 'opengl acildi'
  } elseif (-not $var -and (Get-ItemProperty $o).DLL -eq 'mesazink.dll') { Remove-Item $o -Recurse; yaz 'opengl kapandi' }
}
$takili = @(Get-PnpDevice -PresentOnly | ? InstanceId -like 'PCI\VEN_1AF4&DEV_1050*' | % InstanceId)
$son = (Get-Date).AddMinutes(5); $dene = 0
do {
  # 3B'li kart hiç takılmadıysa ayrı iki aygıt yok, yapılacak iş de yok.
  if (Test-Path "$e\PCI\VEN_1AF4&DEV_1050&SUBSYS_113D1AF4&REV_01") {
    foreach ($kimlik in $dogru.Keys) {
      $hizmet, $sys = $dogru[$kimlik]
      foreach ($a in Get-ChildItem "$e\$kimlik") {
        $ad = "$kimlik\$($a.PSChildName)"; $b = [int]$a.GetValue('ConfigFlags'); $s = $a.GetValue('Service')
        if ($b -band 1) { continue } # bilerek devre dışı bırakılmış aygıta dokunma
        if ($takili -contains $ad) {
          if ($s -and $s -ne $hizmet -and $dene -lt 3) { $dene++; yaz "$ad $s -> $hizmet : $(kur $kimlik $sys)" }
        } elseif ($s -eq $hizmet -and ($b -band 0x20)) {
          Set-ItemProperty $a.PSPath ConfigFlags ($b -band -bnot 0x20); yaz "$ad yeniden kurma isareti silindi"
        } elseif ($s -eq 'VioGpuDod' -and $hizmet -eq 'VioGpu3D' -and -not ($b -band 0x20)) {
          Set-ItemProperty $a.PSPath ConfigFlags ($b -bor 0x20); yaz "$ad 3B surucusu icin isaretlendi"
        }
      }
    }
  }
  # Windows'un temel ekranı bu makinede kapalı tutuluyorsa (3b.ps1 not bırakır): o kapalıyken kartın sürücüsü yoksa Windows açılışta takılır.
  # Bu yüzden ancak iki kart da kendi sürücüsünde ve çalışır durumdayken kapalı kalır, yoksa bir sonraki açılış için geri açılır.
  if (Test-Path "$k\temel-ekran-kapali") {
    $iyi = Test-Path "$e\PCI\VEN_1AF4&DEV_1050&SUBSYS_113D1AF4&REV_01"
    foreach ($kimlik in $dogru.Keys) { foreach ($a in Get-ChildItem "$e\$kimlik") { if ($a.GetValue('Service') -ne $dogru[$kimlik][0] -or ([int]$a.GetValue('ConfigFlags') -band 0x21)) { $iyi = $false } } }
    if (Get-PnpDevice -InstanceId $takili | ? Status -ne 'OK') { $iyi = $false }
    $b = [int](Get-ItemProperty $temel).ConfigFlags; $y = if ($iyi) { $b -bor 1 } else { $b -band -bnot 1 }
    if ($y -ne $b) { Set-ItemProperty $temel ConfigFlags $y; yaz "temel ekran sonraki acilista $(if ($iyi) { 'kapali' } else { 'acik' })" }
  }
  opengl
  Start-Sleep 5
} while ((Get-Date) -lt $son)
