# Oturum açılınca, uygulamada paylaşım açıksa Mac klasörünü sürücü olarak bağlar. 10.0.2.100 yalnız makinenin kendi sanal ağındadır.
$ErrorActionPreference = 'SilentlyContinue'
foreach ($n in 1..6) {
  if (Get-CimInstance Win32_NetworkConnection | ? RemoteName -like '*10.0.2.100*') { exit }
  $c = New-Object Net.Sockets.TcpClient
  if ($c.ConnectAsync('10.0.2.100', 80).Wait(3000)) {
    $harf = 'Z', 'Y', 'X', 'W', 'V', 'U', 'T' | ? { -not (Test-Path "${_}:\") } | select -First 1
    net use "${harf}:" 'http://10.0.2.100/' /persistent:yes
    if (-not $LASTEXITCODE) { exit }
  }
  $c.Dispose(); Start-Sleep 10
}
