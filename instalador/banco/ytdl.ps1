# ATFA 194 - descarga un video de YouTube a un archivo MP4 (lo usa el servidor local).
# Herramientas (se bajan solas la primera vez, en %LOCALAPPDATA%\ATFAMatch\tools):
#   yt-dlp.exe  (github.com/yt-dlp/yt-dlp)         ~18 MB
#   ffmpeg.exe  (github.com/yt-dlp/FFmpeg-Builds)  solo para 720p/1080p (une imagen y sonido)
# Escribe el avance en el archivo -Status (JSON) para que la app lo muestre.
param([string]$Url, [int]$Q = 720, [string]$Out, [string]$Status)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
$Tools = Join-Path $env:LOCALAPPDATA 'ATFAMatch\tools'
[void](New-Item -ItemType Directory -Force -Path $Tools)
[void](New-Item -ItemType Directory -Force -Path $Out)
$Ytdlp = Join-Path $Tools 'yt-dlp.exe'
$Ffmpeg = Join-Path $Tools 'ffmpeg.exe'
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Set-St([string]$Stage, [double]$Pct, [hashtable]$Extra) {
  $o = @{ stage = $Stage; pct = [math]::Round($Pct, 1); t = [DateTimeOffset]::Now.ToUnixTimeMilliseconds() }
  if ($Extra) { foreach ($k in $Extra.Keys) { $o[$k] = $Extra[$k] } }
  $tmp = $Status + '.tmp'
  [IO.File]::WriteAllText($tmp, (ConvertTo-Json -InputObject $o -Compress), $Utf8)
  Move-Item -LiteralPath $tmp -Destination $Status -Force
}
function Get-Download([string]$From, [string]$To, [string]$Stage) {
  $req = [Net.HttpWebRequest]::Create($From); $req.UserAgent = 'ATFA194'; $req.AllowAutoRedirect = $true
  $res = $req.GetResponse(); $len = [double]$res.ContentLength
  $in = $res.GetResponseStream(); $part = $To + '.part'; $fs = [IO.File]::Create($part)
  try {
    $buf = New-Object byte[] 262144; $got = 0.0; $last = [DateTime]::Now
    while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
      $fs.Write($buf, 0, $n); $got += $n
      if (([DateTime]::Now - $last).TotalMilliseconds -gt 500) { $last = [DateTime]::Now; $p = 0; if ($len -gt 0) { $p = 100 * $got / $len }; Set-St $Stage $p @{ mb = [math]::Round($got / 1MB) } }
    }
  } finally { $fs.Close(); $in.Close(); $res.Close() }
  if ($len -gt 0 -and (Get-Item -LiteralPath $part).Length -ne $len) { Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue; throw 'La descarga quedo incompleta (revisa la conexion e intenta de nuevo)' }
  Move-Item -LiteralPath $part -Destination $To -Force
}

try {
  if ($Url -notmatch '^https://(www\.|m\.|music\.)?(youtube\.com|youtu\.be)/') { throw 'El link no es de YouTube' }
  $YtUrl = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe'
  function Test-Ytdlp {
    if (-not (Test-Path -LiteralPath $Ytdlp)) { return $false }
    if ((Get-Item -LiteralPath $Ytdlp).Length -lt 5MB) { return $false }
    try {
      $t = New-Object Diagnostics.ProcessStartInfo; $t.FileName = $Ytdlp; $t.Arguments = '--version'; $t.UseShellExecute = $false; $t.CreateNoWindow = $true
      $t.RedirectStandardOutput = $true; $t.RedirectStandardError = $true
      $pt = [Diagnostics.Process]::Start($t); $o = $pt.StandardOutput.ReadToEndAsync(); $e2 = $pt.StandardError.ReadToEndAsync()
      if (-not $pt.WaitForExit(90000)) { try { $pt.Kill() } catch { }; return $false }
      return ($pt.ExitCode -eq 0 -and ([string]$o.Result) -match '\d{4}\.\d')
    } catch { return $false }
  }
  function Get-Ytdlp {
    Set-St 'tool' 0 $null
    Remove-Item -LiteralPath $Ytdlp -Force -ErrorAction SilentlyContinue
    Get-Download $YtUrl $Ytdlp 'tool'
  }
  if (-not (Test-Ytdlp)) {
    Get-Ytdlp
    if (-not (Test-Ytdlp)) { Start-Sleep -Seconds 3; Get-Ytdlp }
    if (-not (Test-Ytdlp)) { throw 'El descargador (yt-dlp.exe) no arranca. Puede que el antivirus lo este bloqueando: revisa Windows Defender > Historial de proteccion y permitilo.' }
  }
  if ($Q -gt 360 -and -not (Test-Path -LiteralPath $Ffmpeg)) {
    Set-St 'ffmpeg' 0 $null
    $zip = Join-Path $Tools 'ffmpeg.zip'
    Get-Download 'https://github.com/yt-dlp/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip' $zip 'ffmpeg'
    Set-St 'ffmpeg' 100 $null
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
      $e = $z.Entries | Where-Object { $_.FullName -like '*/bin/ffmpeg.exe' } | Select-Object -First 1
      if (-not $e) { throw 'No se encontro ffmpeg.exe en la descarga' }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $Ffmpeg, $true)
    } finally { $z.Dispose() }
    Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
  }
  if ($Q -le 360) { $fmt = '18/b[ext=mp4][height<=480]/b[ext=mp4]/b' }
  else { $fmt = "bv*[vcodec^=avc1][height<=$Q]+ba[ext=m4a]/bv*[vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4][height<=$Q]/b[ext=mp4]/b" }
  $id = ''; if ($Url -match '(?:youtu\.be/|[?&]v=|/(?:embed|shorts|live)/)([\w-]{11})') { $id = $Matches[1] }
  $tpl = Join-Path $Out '%(title).70B [%(id)s].%(ext)s'

  $runYt = {
    param([string[]]$A)
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Ytdlp; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.Arguments = ($A | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
    $pr = [Diagnostics.Process]::Start($psi)
    $errTask = $pr.StandardError.ReadToEndAsync()
    $part = 0; $stage = 'video'
    while ($null -ne ($line = $pr.StandardOutput.ReadLine())) {
      if ($line -match '\[download\] Destination:') { $part++; if ($part -ge 2) { $stage = 'audio' } }
      elseif ($line -match '\[Merger\]|\[VideoConvertor\]|\[FixupM') { Set-St 'merge' 100 $null }
      elseif ($line -match '\[download\]\s+([\d\.]+)%') { Set-St $stage ([double]$Matches[1]) $null }
    }
    $pr.WaitForExit()
    return @{ code = $pr.ExitCode; err = $errTask.Result }
  }
  $args1 = @('--no-playlist', '--no-write-subs', '--no-write-auto-subs', '--no-embed-subs', '--newline', '--no-mtime', '--windows-filenames', '--no-part', '-f', $fmt, '--merge-output-format', 'mp4', '-o', $tpl)
  if (Test-Path -LiteralPath $Ffmpeg) { $args1 += @('--ffmpeg-location', $Ffmpeg) }
  $args1 += $Url
  Set-St 'video' 0 $null
  $r = & $runYt $args1
  if ($r.code -ne 0) {
    # YouTube cambia seguido: actualizar yt-dlp y probar otra vez
    Set-St 'update' 0 $null
    try { Get-Ytdlp } catch { }
    if (-not (Test-Ytdlp)) { throw 'No se pudo actualizar el descargador (yt-dlp.exe)' }
    Set-St 'video' 0 $null
    $r = & $runYt $args1
  }
  if ($r.code -ne 0) {
    $msg = ([string]$r.err).Trim(); $l = ($msg -split "`n" | Where-Object { $_ -match 'ERROR' } | Select-Object -Last 1); if ($l) { $msg = $l.Trim() }
    if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) }
    throw $msg
  }
  $f = Get-ChildItem -LiteralPath $Out -File | Where-Object { $_.Name.Contains('[' + $id + ']') -and $_.Extension -in @('.mp4', '.webm', '.mkv', '.m4v') } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $f) { throw 'No se encontro el archivo descargado' }
  Set-St 'done' 100 @{ path = $f.FullName; name = $f.Name; size = $f.Length; mtime = [DateTimeOffset]::new($f.LastWriteTimeUtc).ToUnixTimeMilliseconds() }
} catch {
  Set-St 'error' 0 @{ error = [string]$_.Exception.Message }
}
