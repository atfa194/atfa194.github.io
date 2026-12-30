# ATFAMatch - Servidor del banco (WiFi local)
# Sirve la pagina para la tablet, recibe los clips de la PC y las marcas hechas desde la tablet.
# Se abre junto con ATFAMatch escuchando solo dentro de la PC (-Loopback, sin aviso del firewall).
# Cuando se activa el banco, pasa a escuchar en la red WiFi (/api/lan). Se cierra solo si ATFAMatch deja de usarlo.
param([int]$Port = 8090, [string]$Root = '', [switch]$Loopback)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Join-Path $env:LOCALAPPDATA 'ATFAMatch\banco' }
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$AiDir = Join-Path (Split-Path -Parent $Here) 'ai'
$ClipDir = Join-Path $Root 'clips'
New-Item -ItemType Directory -Force -Path $ClipDir | Out-Null
$StateFile = Join-Path $Root 'state.json'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
if (-not (Test-Path $StateFile)) { [IO.File]::WriteAllText($StateFile, '{"clips":[],"panel":[],"last":[]}', $Utf8) }

$script:Lan = -not $Loopback
$script:LastDir = $null
$script:CurLocal = $false
function Get-LocalIps {
  $r = @()
  try {
    foreach ($a in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      if ($a.OperationalStatus -ne 'Up' -or $a.NetworkInterfaceType -eq 'Loopback') { continue }
      foreach ($u in $a.GetIPProperties().UnicastAddresses) { if ($u.Address.AddressFamily -eq 'InterNetwork') { $r += $u.Address.ToString() } }
    }
  } catch { }
  return $r
}
function Test-Port([string]$Ip) {
  try { $c = New-Object System.Net.Sockets.TcpClient; $ar = $c.BeginConnect($Ip, $Port, $null, $null); $ok = $ar.AsyncWaitHandle.WaitOne(600) -and $c.Connected; $c.Close(); return $ok } catch { return $false }
}
# Pide a otro servidor del banco (por ejemplo de una version anterior) que se cierre
function Stop-Other([string]$Ip) {
  try {
    $c = New-Object System.Net.Sockets.TcpClient; $ar = $c.BeginConnect($Ip, $Port, $null, $null)
    if ($ar.AsyncWaitHandle.WaitOne(800) -and $c.Connected) {
      $s = $c.GetStream(); $b = [Text.Encoding]::ASCII.GetBytes("POST /api/stop HTTP/1.1`r`nHost: atfa`r`nContent-Type: application/json`r`nContent-Length: 2`r`nConnection: close`r`n`r`n{}")
      $s.Write($b, 0, $b.Length); $s.Flush(); Start-Sleep -Milliseconds 400
    }
    $c.Close()
  } catch { }
}
function New-Listener([bool]$Lan) {
  $addr = [System.Net.IPAddress]::Loopback; if ($Lan) { $addr = [System.Net.IPAddress]::Any }
  $l = New-Object System.Net.Sockets.TcpListener($addr, $Port)
  $l.ExclusiveAddressUse = $true   # que ningun otro programa pueda escuchar en el mismo puerto a la vez
  $l.Start()
  return $l
}
# Si ya hay un servidor andando (en esta PC o abierto a la red), se cierra el viejo para que quede uno solo y actualizado
$others = @('127.0.0.1') + (Get-LocalIps)
$found = $false; foreach ($ip in $others) { if (Test-Port $ip) { $found = $true; Stop-Other $ip } }
if ($found) { Start-Sleep -Milliseconds 1200 }
$script:Listener = $null
for ($try = 0; $try -lt 5 -and -not $script:Listener; $try++) {
  try { $script:Listener = New-Listener $script:Lan } catch { foreach ($ip in $others) { Stop-Other $ip }; Start-Sleep -Milliseconds 1000 }
}
if (-not $script:Listener) { exit 0 }
$script:WantLan = $false

$script:Inbox = New-Object System.Collections.ArrayList
$script:Seq = 0
$script:LastApp = Get-Date
$script:Running = $true

function Get-IpsJson {
  $r = @()
  try {
    foreach ($a in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      if ($a.OperationalStatus -ne 'Up') { continue }
      if ($a.NetworkInterfaceType -eq 'Loopback') { continue }
      $wifi = 'false'; if ($a.NetworkInterfaceType -eq 'Wireless80211') { $wifi = 'true' }
      $nm = ($a.Name -replace '[\\"]', '')
      foreach ($u in $a.GetIPProperties().UnicastAddresses) {
        if ($u.Address.AddressFamily -eq 'InterNetwork') { $r += ('{"ip":"' + $u.Address.ToString() + '","name":"' + $nm + '","wifi":' + $wifi + '}') }
      }
    }
  } catch { }
  return '[' + ($r -join ',') + ']'
}

function Write-Head($S, [int]$Code, [string]$Status, [string]$CType, [long]$Len, [string]$Extra) {
  $h = "HTTP/1.1 $Code $Status`r`nContent-Type: $CType`r`nContent-Length: $Len`r`n" +
       "Access-Control-Allow-Origin: *`r`nAccess-Control-Allow-Private-Network: true`r`n" +
       "Access-Control-Allow-Methods: GET, POST, OPTIONS`r`nAccess-Control-Allow-Headers: Content-Type`r`n" +
       "Cache-Control: no-store`r`nConnection: close`r`n" + $Extra + "`r`n"
  $hb = [Text.Encoding]::ASCII.GetBytes($h)
  $S.Write($hb, 0, $hb.Length)
}
function Send-Bytes($S, [int]$Code, [string]$Status, [string]$CType, [byte[]]$Body) {
  if ($null -eq $Body) { $Body = New-Object byte[] 0 }
  Write-Head $S $Code $Status $CType $Body.Length ''
  if ($Body.Length -gt 0) { $S.Write($Body, 0, $Body.Length) }
}
function Send-Json($S, [string]$Json) { Send-Bytes $S 200 'OK' 'application/json; charset=utf-8' ($Utf8.GetBytes($Json)) }
function Send-Text($S, [int]$Code, [string]$Status, [string]$Txt) { Send-Bytes $S $Code $Status 'text/plain; charset=utf-8' ($Utf8.GetBytes($Txt)) }

function Send-File($S, [string]$Path, [string]$CType, [string]$Range) {
  $fs = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
  try {
    $len = [long]$fs.Length; $start = [long]0; $end = $len - 1; $code = 200; $status = 'OK'; $extra = "Accept-Ranges: bytes`r`n"
    if ($Range -and ($Range -match 'bytes=(\d*)-(\d*)')) {
      $a = $Matches[1]; $b = $Matches[2]
      if ($a -ne '') { $start = [long]$a; if ($b -ne '') { $end = [Math]::Min([long]$b, $len - 1) } }
      elseif ($b -ne '') { $start = [Math]::Max([long]0, $len - [long]$b) }
      if ($start -ge $len -or $start -gt $end) {
        Write-Head $S 416 'Range Not Satisfiable' $CType 0 ("Content-Range: bytes */$len`r`n"); return
      }
      $code = 206; $status = 'Partial Content'; $extra += "Content-Range: bytes $start-$end/$len`r`n"
    }
    $count = $end - $start + 1
    Write-Head $S $code $status $CType $count $extra
    [void]$fs.Seek($start, 'Begin')
    $buf = New-Object byte[] 65536; $left = $count
    while ($left -gt 0) {
      $n = $fs.Read($buf, 0, [int][Math]::Min([long]65536, $left))
      if ($n -le 0) { break }
      $S.Write($buf, 0, $n); $left -= $n
    }
  } finally { $fs.Close() }
}

function Read-Request($S) {
  $buf = New-Object byte[] 65536
  $ms = New-Object System.IO.MemoryStream
  $hEnd = -1; $txt = ''
  while ($hEnd -lt 0) {
    $n = $S.Read($buf, 0, $buf.Length)
    if ($n -le 0) { return $null }
    $ms.Write($buf, 0, $n)
    $txt = [Text.Encoding]::ASCII.GetString($ms.GetBuffer(), 0, [int]$ms.Length)
    $hEnd = $txt.IndexOf("`r`n`r`n")
    if ($hEnd -lt 0 -and $ms.Length -gt 65536) { return $null }
  }
  $lines = $txt.Substring(0, $hEnd).Split([string[]]@("`r`n"), [StringSplitOptions]::None)
  $first = $lines[0].Split([char[]]@(' '))
  $hdr = @{}
  for ($i = 1; $i -lt $lines.Length; $i++) { $k = $lines[$i].IndexOf(':'); if ($k -gt 0) { $hdr[$lines[$i].Substring(0, $k).Trim().ToLower()] = $lines[$i].Substring($k + 1).Trim() } }
  $clen = 0; if ($hdr.ContainsKey('content-length')) { $clen = [long]$hdr['content-length'] }
  if ($clen -gt 300MB) { return $null }
  $need = $hEnd + 4 + $clen
  while ($ms.Length -lt $need) { $n = $S.Read($buf, 0, $buf.Length); if ($n -le 0) { break }; $ms.Write($buf, 0, $n) }
  $body = New-Object byte[] ([int]$clen)
  if ($clen -gt 0) { [Array]::Copy($ms.GetBuffer(), [int]($hEnd + 4), $body, [int]0, [int][Math]::Min([long]$clen, [long]($ms.Length - $hEnd - 4))) }
  $target = $first[1]; $path = $target; $query = @{}
  $q = $target.IndexOf('?')
  if ($q -ge 0) {
    $path = $target.Substring(0, $q)
    foreach ($pair in $target.Substring($q + 1).Split('&')) { $kv = $pair.Split([char[]]@('='), 2); if ($kv[0]) { $v = ''; if ($kv.Length -gt 1) { $v = [Uri]::UnescapeDataString($kv[1].Replace('+', ' ')) }; $query[$kv[0]] = $v } }
  }
  return @{ Method = $first[0].ToUpper(); Path = [Uri]::UnescapeDataString($path); Query = $query; Headers = $hdr; Body = $body }
}


# ---- Videos del partido por ruta (asi Edge no pide permiso cada vez) ----
function Json-Str([string]$t) { if ($null -eq $t) { return 'null' }; return (ConvertTo-Json -InputObject $t -Compress) }
function File-Json($fi) {
  $mt = [long](($fi.LastWriteTimeUtc - [datetime]'1970-01-01').TotalMilliseconds)
  return '{"path":' + (Json-Str $fi.FullName) + ',"name":' + (Json-Str $fi.Name) + ',"size":' + $fi.Length + ',"mtime":' + $mt + '}'
}
function Pick-Video {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'ATFAMatch'; $f.TopMost = $true; $f.ShowInTaskbar = $true; $f.FormBorderStyle = 'None'; $f.Opacity = 0
  $f.StartPosition = 'CenterScreen'; $f.Size = New-Object System.Drawing.Size(1, 1)
  $f.Show(); $f.Activate(); [void]$f.Focus()
  $d = New-Object System.Windows.Forms.OpenFileDialog
  $d.Title = 'ATFAMatch - Elegi el video del partido'
  $d.Filter = 'Videos (mp4, mov, mkv, webm, avi...)|*.mp4;*.m4v;*.mov;*.mkv;*.webm;*.avi;*.ogv;*.mts;*.m2ts;*.ts;*.wmv|Todos los archivos (*.*)|*.*'
  $d.Multiselect = $false; $d.RestoreDirectory = $true
  if ($script:LastDir -and (Test-Path -LiteralPath $script:LastDir)) { $d.InitialDirectory = $script:LastDir }
  else { $d.InitialDirectory = [Environment]::GetFolderPath('MyVideos') }
  $res = $d.ShowDialog($f)
  $f.Close(); $f.Dispose()
  if ($res -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
  $script:LastDir = [IO.Path]::GetDirectoryName($d.FileName)
  return (Get-Item -LiteralPath $d.FileName)
}
function Find-Video([string]$Name, [long]$Size) {
  $prof = $env:USERPROFILE
  $roots = New-Object System.Collections.ArrayList
  if ($script:LastDir) { [void]$roots.Add(@($script:LastDir, 1)) }
  foreach ($sub in @('Videos', 'Downloads', 'Desktop', 'Documents', 'Pictures', 'Music')) { [void]$roots.Add(@((Join-Path $prof $sub), 6)) }
  foreach ($od in @(Get-ChildItem -LiteralPath $prof -Directory -Filter 'OneDrive*' -ErrorAction SilentlyContinue)) { [void]$roots.Add(@($od.FullName, 6)) }
  [void]$roots.Add(@((Join-Path $env:PUBLIC 'Videos'), 4))
  $skip = @('Windows', 'Program Files', 'Program Files (x86)', 'ProgramData', 'Users', '$Recycle.Bin', 'System Volume Information', 'Recovery', 'PerfLogs', 'Intel', 'AMD', 'NVIDIA', 'MSOCache', 'Config.Msi')
  foreach ($dr in [IO.DriveInfo]::GetDrives()) {
    if (-not (($dr.DriveType -eq 'Fixed' -or $dr.DriveType -eq 'Removable') -and $dr.IsReady)) { continue }
    $rootDir = $dr.RootDirectory.FullName
    if ($prof.StartsWith($rootDir, [StringComparison]::OrdinalIgnoreCase)) {
      foreach ($top in @(Get-ChildItem -LiteralPath $rootDir -Directory -ErrorAction SilentlyContinue)) { if ($skip -notcontains $top.Name) { [void]$roots.Add(@($top.FullName, 3)) } }
      [void]$roots.Add(@($rootDir, 0))
    } else { [void]$roots.Add(@($rootDir, 4)) }
  }
  [void]$roots.Add(@($prof, 3))
  foreach ($r in $roots) {
    $dir = [string]$r[0]; if (-not (Test-Path -LiteralPath $dir)) { continue }
    $hit = Get-ChildItem -LiteralPath $dir -Recurse -Depth ([int]$r[1]) -File -Filter $Name -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -eq $Name -and ($Size -le 0 -or $_.Length -eq $Size) } | Select-Object -First 1
    if ($hit) { return $hit }
  }
  return $null
}

# ---- Pasar un partido completo: zip con el partido (.json) y el video ----
function Pick-Match {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'ATFA 194'; $f.TopMost = $true; $f.ShowInTaskbar = $true; $f.FormBorderStyle = 'None'; $f.Opacity = 0
  $f.StartPosition = 'CenterScreen'; $f.Size = New-Object System.Drawing.Size(1, 1)
  $f.Show(); $f.Activate(); [void]$f.Focus()
  $d = New-Object System.Windows.Forms.OpenFileDialog
  $d.Title = 'ATFA 194 - Elegi el partido que te pasaron (.zip o .json)'
  $d.Filter = 'Partido de ATFA 194 (*.zip, *.json)|*.zip;*.json|Todos los archivos (*.*)|*.*'
  $d.Multiselect = $false; $d.RestoreDirectory = $true
  $d.InitialDirectory = (Join-Path $env:USERPROFILE 'Downloads')
  $res = $d.ShowDialog($f)
  $f.Close(); $f.Dispose()
  if ($res -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
  return (Get-Item -LiteralPath $d.FileName)
}
function Zip-Match([string]$Dir, [string]$Name, $Videos, [byte[]]$Json) {
  Add-Type -AssemblyName System.IO.Compression
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  if (-not $Dir -or -not (Test-Path -LiteralPath $Dir -PathType Container)) { throw 'no existe la carpeta elegida' }
  $safe = ($Name -replace '[\\/:*?"<>|]', '_').Trim(); if (-not $safe) { $safe = 'partido' }
  $dest = Join-Path $Dir ($safe + '.atfa194.zip'); $i = 2
  while (Test-Path -LiteralPath $dest) { $dest = Join-Path $Dir ($safe + ' (' + $i + ').atfa194.zip'); $i++ }
  foreach ($v in $Videos) { if (-not (Test-Path -LiteralPath $v -PathType Leaf)) { throw ('no se encontro el video: ' + $v) } }
  $zip = [System.IO.Compression.ZipFile]::Open($dest, [System.IO.Compression.ZipArchiveMode]::Create)
  try {
    $e = $zip.CreateEntry('partido.atfa194.json', [System.IO.Compression.CompressionLevel]::Optimal); $st = $e.Open(); $st.Write($Json, 0, $Json.Length); $st.Close()
    $used = @{}
    foreach ($v in $Videos) {
      $n = [IO.Path]::GetFileName($v); if ($used.ContainsKey($n)) { $n = ([string]$used.Count) + '_' + $n }; $used[$n] = 1
      [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $v, $n, [System.IO.Compression.CompressionLevel]::NoCompression)
    }
  } catch { try { $zip.Dispose() } catch { }; Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue; throw }
  $zip.Dispose()
  return $dest
}
function Open-Match([string]$Path) {
  if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'no se encontro el archivo' }
  if ($Path -match '\.json$') { return '{"ok":true,"json":' + (Json-Str ([IO.File]::ReadAllText($Path, $Utf8))) + ',"videos":[]}' }
  Add-Type -AssemblyName System.IO.Compression
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $base = [IO.Path]::GetFileNameWithoutExtension($Path) -replace '\.atfa194$', ''
  $dir = Join-Path ([IO.Path]::GetDirectoryName($Path)) $base
  if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir) }
  $json = $null; $vids = @()
  $za = [System.IO.Compression.ZipFile]::OpenRead($Path)
  try {
    foreach ($e in $za.Entries) {
      if ($e.FullName.EndsWith('/')) { continue }
      $leaf = [IO.Path]::GetFileName($e.FullName); if (-not $leaf) { continue }
      if ($leaf -match '\.json$') { $sr = New-Object IO.StreamReader($e.Open(), $Utf8); $json = $sr.ReadToEnd(); $sr.Close(); continue }
      $out = Join-Path $dir $leaf
      $same = $false; if (Test-Path -LiteralPath $out) { $same = ((Get-Item -LiteralPath $out).Length -eq $e.Length) }
      if (-not $same) { [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $out, $true) }
      $vids += (File-Json (Get-Item -LiteralPath $out))
    }
  } finally { $za.Dispose() }
  if (-not $json) { throw 'el zip no tiene un partido de ATFA 194 adentro' }
  return '{"ok":true,"dir":' + (Json-Str $dir) + ',"json":' + (Json-Str $json) + ',"videos":[' + ($vids -join ',') + ']}'
}

# ---- Carpeta de exportacion por ruta (sin permisos del navegador) ----
function Pick-Folder([string]$Start) {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'ATFAMatch'; $f.TopMost = $true; $f.ShowInTaskbar = $true; $f.FormBorderStyle = 'None'; $f.Opacity = 0
  $f.StartPosition = 'CenterScreen'; $f.Size = New-Object System.Drawing.Size(1, 1)
  $f.Show(); $f.Activate(); [void]$f.Focus()
  # ventana moderna del Explorador usada como selector de carpeta
  $d = New-Object System.Windows.Forms.OpenFileDialog
  $d.Title = 'ATFAMatch - Entra en la carpeta donde exportar y toca Abrir'
  $d.ValidateNames = $false; $d.CheckFileExists = $false; $d.CheckPathExists = $true
  $d.FileName = 'Usar esta carpeta'; $d.Filter = 'Carpetas|*.carpeta'
  if ($Start -and (Test-Path -LiteralPath $Start)) { $d.InitialDirectory = $Start } else { $d.InitialDirectory = [Environment]::GetFolderPath('MyVideos') }
  $res = $d.ShowDialog($f)
  $f.Close(); $f.Dispose()
  if ($res -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
  $dir = [IO.Path]::GetDirectoryName($d.FileName)
  if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { return $null }
  return $dir
}
function Save-Part([string]$Dir, [string]$Name, [long]$Pos, [bool]$IsNew, [byte[]]$Body) {
  if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return @{ ok = $false; error = 'la carpeta no existe' } }
  if (-not $Name -or $Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or $Name.Length -gt 180) { return @{ ok = $false; error = 'nombre de archivo invalido' } }
  $full = Join-Path $Dir $Name
  if ($IsNew) {
    $base = [IO.Path]::GetFileNameWithoutExtension($Name); $ext = [IO.Path]::GetExtension($Name); $i = 2
    while ((Test-Path -LiteralPath $full) -and $i -lt 500) { $Name = "$base ($i)$ext"; $full = Join-Path $Dir $Name; $i++ }
    $fs = [IO.File]::Open($full, 'CreateNew', 'Write', 'None')
  } else {
    if (-not (Test-Path -LiteralPath $full)) { return @{ ok = $false; error = 'falta el comienzo del archivo' } }
    $fs = [IO.File]::Open($full, 'Open', 'Write', 'None'); [void]$fs.Seek($Pos, 'Begin')
  }
  try { $fs.Write($Body, 0, $Body.Length) } finally { $fs.Close() }
  return @{ ok = $true; name = $Name; path = $full }
}

function Handle($S, $R) {
  $m = $R.Method; $p = $R.Path
  if ($m -eq 'OPTIONS') { Send-Bytes $S 204 'No Content' 'text/plain' $null; return }
  if ($m -eq 'GET' -and ($p -eq '/' -or $p -eq '/index.html')) {
    Send-Bytes $S 200 'OK' 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes((Join-Path $Here 'banco.html'))); return
  }
  if ($p -eq '/api/ping') { $lan = 'false'; if ($script:Lan) { $lan = 'true' }; $aiOk = 'false'; if (Test-Path -LiteralPath (Join-Path $AiDir 'yolox_s.onnx')) { $aiOk = 'true' }; Send-Json $S ('{"app":"atfamatch-banco","version":5,"ai":' + $aiOk + ',"lan":' + $lan + ',"port":' + $Port + ',"ips":' + (Get-IpsJson) + '}'); return }
  if ($p -eq '/api/keepalive') { $script:LastApp = Get-Date; Send-Json $S '{"ok":true}'; return }
  if ($p -eq '/api/lan' -and $m -eq 'POST') { $script:LastApp = Get-Date; if (-not $script:Lan) { $script:WantLan = $true }; Send-Json $S '{"ok":true}'; return }
  if ($p -eq '/api/state') {
    if ($m -eq 'POST') { [IO.File]::WriteAllBytes($StateFile, $R.Body); $script:LastApp = Get-Date; Send-Json $S '{"ok":true}' }
    else { Send-Bytes $S 200 'OK' 'application/json; charset=utf-8' ([IO.File]::ReadAllBytes($StateFile)) }
    return
  }
  if ($p -eq '/api/clip' -and $m -eq 'POST') {
    $f = [string]$R.Query['file']
    if ($f -notmatch '^[A-Za-z0-9_-]{1,80}\.(mp4|webm)$') { Send-Text $S 400 'Bad Request' 'nombre invalido'; return }
    [IO.File]::WriteAllBytes((Join-Path $ClipDir $f), $R.Body); $script:LastApp = Get-Date
    Send-Json $S '{"ok":true}'; return
  }
  if ($p.StartsWith('/clips/') -and $m -eq 'GET') {
    $f = $p.Substring(7)
    if ($f -notmatch '^[A-Za-z0-9_-]{1,80}\.(mp4|webm)$') { Send-Text $S 404 'Not Found' 'no existe'; return }
    $full = Join-Path $ClipDir $f
    if (-not (Test-Path -LiteralPath $full)) { Send-Text $S 404 'Not Found' 'no existe'; return }
    $ct = 'video/mp4'; if ($f.EndsWith('.webm')) { $ct = 'video/webm' }
    Send-File $S $full $ct ([string]$R.Headers['range']); return
  }
  if ($p -eq '/api/tag' -and $m -eq 'POST') {
    $json = $Utf8.GetString($R.Body)
    if ($json.Length -gt 2000) { Send-Text $S 400 'Bad Request' 'muy largo'; return }
    $script:Seq++
    [void]$script:Inbox.Add(@{ Seq = $script:Seq; Json = $json })
    while ($script:Inbox.Count -gt 500) { $script:Inbox.RemoveAt(0) }
    Send-Json $S ('{"ok":true,"seq":' + $script:Seq + '}'); return
  }
  if ($p -eq '/api/inbox') {
    $script:LastApp = Get-Date
    $since = 0; [void][int]::TryParse([string]$R.Query['since'], [ref]$since)
    $items = @(); foreach ($it in $script:Inbox) { if ($it.Seq -gt $since) { $items += ('{"seq":' + $it.Seq + ',"data":' + $it.Json + '}') } }
    Send-Json $S ('{"seq":' + $script:Seq + ',"items":[' + ($items -join ',') + ']}'); return
  }
  if ($p -eq '/api/reset' -and $m -eq 'POST') {
    Get-ChildItem -LiteralPath $ClipDir -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    [IO.File]::WriteAllText($StateFile, '{"clips":[],"panel":[],"last":[]}', $Utf8)
    $script:Inbox.Clear(); Send-Json $S '{"ok":true}'; return
  }
  if ($p -eq '/api/pick' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $fi = $null; try { $fi = Pick-Video } catch { $fi = $null }
    $script:LastApp = Get-Date
    if ($fi) { Send-Json $S (File-Json $fi) } else { Send-Json $S '{"cancel":true}' }
    return
  }
  if ($p -eq '/api/find') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $nm = [string]$R.Query['name']; $sz = [long]0; [void][long]::TryParse([string]$R.Query['size'], [ref]$sz)
    if (-not $nm -or $nm.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or $nm.Contains('*') -or $nm.Contains('?')) { Send-Json $S '{"path":null}'; return }
    $fi = $null; try { $fi = Find-Video $nm $sz } catch { $fi = $null }
    $script:LastApp = Get-Date
    if ($fi) { $script:LastDir = $fi.DirectoryName; Send-Json $S (File-Json $fi) } else { Send-Json $S '{"path":null}' }
    return
  }
  if ($p -eq '/api/pickdir' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $start = ''; try { $j = $Utf8.GetString($R.Body) | ConvertFrom-Json; if ($j.start) { $start = [string]$j.start } } catch { }
    $dir = $null; try { $dir = Pick-Folder $start } catch { $dir = $null }
    $script:LastApp = Get-Date
    if ($dir) { Send-Json $S ('{"path":' + (Json-Str $dir) + ',"name":' + (Json-Str ([IO.Path]::GetFileName($dir.TrimEnd('\')))) + '}') } else { Send-Json $S '{"cancel":true}' }
    return
  }
  if ($p -eq '/api/save' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $pos = [long]0; [void][long]::TryParse([string]$R.Query['pos'], [ref]$pos)
    $r2 = $null; try { $r2 = Save-Part ([string]$R.Query['dir']) ([string]$R.Query['name']) $pos ([string]$R.Query['new'] -eq '1') $R.Body } catch { $r2 = @{ ok = $false; error = $_.Exception.Message } }
    if ($r2.ok) { Send-Json $S ('{"ok":true,"name":' + (Json-Str $r2.name) + ',"path":' + (Json-Str $r2.path) + '}') } else { Send-Json $S ('{"ok":false,"error":' + (Json-Str ([string]$r2.error)) + '}') }
    return
  }
  if ($p -eq '/api/pickmatch' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $fi = $null; try { $fi = Pick-Match } catch { $fi = $null }
    $script:LastApp = Get-Date
    if ($fi) { Send-Json $S (File-Json $fi) } else { Send-Json $S '{"cancel":true}' }
    return
  }
  if ($p -eq '/api/zipmatch' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $vs = @(); for ($k = 0; $k -lt 16; $k++) { $v = [string]$R.Query['v' + $k]; if ($v) { $vs += $v } }
    try { $dest = Zip-Match ([string]$R.Query['dir']) ([string]$R.Query['name']) $vs $R.Body; $script:LastApp = Get-Date; Send-Json $S ('{"ok":true,"path":' + (Json-Str $dest) + ',"dir":' + (Json-Str ([IO.Path]::GetDirectoryName($dest))) + '}') }
    catch { $script:LastApp = Get-Date; Send-Json $S ('{"ok":false,"error":' + (Json-Str ([string]$_.Exception.Message)) + '}') }
    return
  }
  if ($p -eq '/api/openmatch' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    try { $out = Open-Match ([string]$R.Query['path']); $script:LastApp = Get-Date; Send-Json $S $out }
    catch { $script:LastApp = Get-Date; Send-Json $S ('{"ok":false,"error":' + (Json-Str ([string]$_.Exception.Message)) + '}') }
    return
  }
  if ($p -eq '/api/ytdl' -and $m -eq 'POST') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $url = [string]$R.Query['url']; $q = 720; [void][int]::TryParse([string]$R.Query['q'], [ref]$q)
    if ($url -notmatch '^https://(www\.|m\.|music\.)?(youtube\.com|youtu\.be)/[\w\-\./?=&%]+$') { Send-Json $S '{"ok":false,"error":"link no valido"}'; return }
    $jobs = Join-Path $env:LOCALAPPDATA 'ATFAMatch\tools\jobs'; [void](New-Item -ItemType Directory -Force -Path $jobs)
    $job = 'yt' + [DateTime]::Now.ToString('yyyyMMddHHmmssfff'); $st = Join-Path $jobs ($job + '.json')
    $vids = [Environment]::GetFolderPath('MyVideos'); if (-not $vids) { $vids = Join-Path $env:USERPROFILE 'Videos' }
    $out = Join-Path $vids 'ATFA 194'
    $ps = Join-Path $PSHOME 'powershell.exe'; if (-not (Test-Path -LiteralPath $ps)) { $ps = 'powershell.exe' }
    $a = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'ytdl.ps1') + '" -Url "' + $url + '" -Q ' + $q + ' -Out "' + $out + '" -Status "' + $st + '"'
    try { Start-Process -FilePath $ps -ArgumentList $a -WindowStyle Hidden; Send-Json $S ('{"ok":true,"job":"' + $job + '","dir":' + (Json-Str $out) + '}') }
    catch { Send-Json $S ('{"ok":false,"error":' + (Json-Str ([string]$_.Exception.Message)) + '}') }
    return
  }
  if ($p -eq '/api/ytstatus') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $script:LastApp = Get-Date
    $job = [string]$R.Query['job']
    if ($job -notmatch '^yt\d{17}$') { Send-Json $S '{"stage":"error","error":"trabajo desconocido"}'; return }
    $st = Join-Path $env:LOCALAPPDATA ('ATFAMatch\tools\jobs\' + $job + '.json')
    $txt = $null; for ($i = 0; $i -lt 3 -and $null -eq $txt; $i++) { try { if (Test-Path -LiteralPath $st) { $txt = [IO.File]::ReadAllText($st) } else { $txt = '{"stage":"start","pct":0}' } } catch { Start-Sleep -Milliseconds 60 } }
    if (-not $txt) { $txt = '{"stage":"start","pct":0}' }
    Send-Json $S $txt; return
  }
  if ($p.StartsWith('/ai/') -and $m -eq 'GET') {
    $f = $p.Substring(4)
    if ($f -notmatch '^[A-Za-z0-9._-]{1,80}$') { Send-Text $S 404 'Not Found' 'no existe'; return }
    $full = Join-Path $AiDir $f
    if (-not (Test-Path -LiteralPath $full)) { Send-Text $S 404 'Not Found' 'no existe'; return }
    $ct = 'application/octet-stream'
    if ($f.EndsWith('.js') -or $f.EndsWith('.mjs')) { $ct = 'text/javascript' } elseif ($f.EndsWith('.wasm')) { $ct = 'application/wasm' }
    $script:LastApp = Get-Date
    Send-File $S $full $ct ([string]$R.Headers['range']); return
  }
  if ($p -eq '/api/opendir') {
    if (-not $script:CurLocal) { Send-Text $S 403 'Forbidden' 'solo desde esta PC'; return }
    $dir = [string]$R.Query['dir']
    if ($dir -and (Test-Path -LiteralPath $dir -PathType Container)) { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $dir + '"'); Send-Json $S '{"ok":true}' } else { Send-Json $S '{"ok":false}' }
    return
  }
  if ($p -eq '/api/stop' -and $m -eq 'POST') { Send-Json $S '{"ok":true}'; $script:Running = $false; return }
  Send-Text $S 404 'Not Found' 'no existe'
}

while ($script:Running) {
  if ($script:WantLan) {
    $script:WantLan = $false
    $script:Listener.Stop(); $ok = $false
    for ($try = 0; $try -lt 4 -and -not $ok; $try++) {
      try { $script:Listener = New-Listener $true; $script:Lan = $true; $ok = $true }
      catch { foreach ($ip in (Get-LocalIps)) { Stop-Other $ip }; Start-Sleep -Milliseconds 800 }
    }
    if (-not $ok) { try { $script:Listener = New-Listener $false } catch { exit 0 } }
  }
  if (-not $script:Listener.Pending()) {
    Start-Sleep -Milliseconds 15
    $idle = ((Get-Date) - $script:LastApp).TotalMinutes
    if ($idle -gt 20 -or (-not $script:Lan -and $idle -gt 10)) { $script:Running = $false }
    continue
  }
  $client = $script:Listener.AcceptTcpClient()
  try {
    $client.ReceiveTimeout = 10000; $client.SendTimeout = 20000; $client.NoDelay = $true
    $stream = $client.GetStream()
    $req = Read-Request $stream
    $script:CurLocal = $false; try { $script:CurLocal = [Net.IPAddress]::IsLoopback($client.Client.RemoteEndPoint.Address) } catch { }
    if ($req) { Handle $stream $req }
    $stream.Flush()
  } catch {
  } finally {
    try { $client.Close() } catch { }
  }
}
$script:Listener.Stop()
