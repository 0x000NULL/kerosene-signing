# Looks inside a Kerosene-Installer.exe without running it: the version it says it is, and the programs in the Kerosene ZIPs it carries.
#   ./inspect-installer.ps1 -File Kerosene-Installer.exe -Sha256 <hash> -Version 1.0.0
param([Parameter(Mandatory)][string]$File, [Parameter(Mandatory)][string]$Sha256, [Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = 'Stop'
$f = Get-Item -LiteralPath $File
$h = (Get-FileHash $f).Hash.ToLower()
if ($h -ne $Sha256) { throw "$($f.Name) is $h, the build made $Sha256" }
$i = $f.VersionInfo
if ($i.ProductName -ne 'Kerosene Installer' -or $i.ProductVersion -ne $Version) { throw "the EXE says '$($i.ProductName) $($i.ProductVersion)', not Kerosene Installer $Version" }

# SDL's own release of SDL3.dll isn't signed. This is 3.4.22's (SDL3-3.4.22-win32-x64.zip). A new version of it has to be added here by its hash.
# The two WebView2 files draw the installer's window. They're Microsoft's, from the NuGet package Microsoft.Web.WebView2 1.0.4370.26.
$known = @{
  'SDL3.dll' = @('6cffcf8abea2d0368ac7685e1e9bdf02a4f8d02bc33f623801f5898de70c9aa1')
  'Microsoft.Web.WebView2.Core.dll' = @('43319abb99f77a74cc7e05c987e8e3dc9029bfd95bb2bbb9eef61c4976998313')
  'WebView2Loader.dll' = @('37996d81f0f3a13e93549f74f722fce25d70b00e93e4a470c34b75d7231bfd1d')
}
# Kerosene.asi may be unsigned, but only inside a ZIP that is one of its version's files on github.com/ACDevkit/Kerosene/releases.
function Test-Released([string]$Asi, [byte[]]$Zip) {
  $v = (Get-Item -LiteralPath $Asi).VersionInfo.ProductVersion
  if ($v -cnotmatch '^\d{1,5}\.\d{1,5}\.\d{1,5}(-[a-z]+)?$') { return $false }
  $sums = Invoke-RestMethod "https://github.com/ACDevkit/Kerosene/releases/download/v$v/Kerosene-$v-SHA256SUMS.txt" -MaximumRetryCount 3 -RetryIntervalSec 5
  $sha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Zip)).ToLower()
  "$sums" -cmatch "(?m)^$sha  Kerosene-"
}
$programs = '.exe', '.dll', '.asi', '.sys', '.com', '.scr', '.msi', '.ocx', '.cpl', '.node'
$tmp = Join-Path ([IO.Path]::GetTempPath()) "inspect-$PID"
New-Item -ItemType Directory -Force $tmp | Out-Null
$bad = @(); $seen = 0; $zips = 0
$pe = [Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($f.FullName))
try {
  $md = [Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
  $data = $pe.GetSectionData($pe.PEHeaders.CorHeader.ResourcesDirectory.RelativeVirtualAddress)
  foreach ($r in $md.ManifestResources) {
    $res = $md.GetManifestResource($r); $name = $md.GetString($res.Name)
    if (-not $res.Implementation.IsNil) { $bad += "${name}: kept outside the EXE"; continue }
    $size = $data.GetReader([int]$res.Offset, 4).ReadInt32()
    $bytes = $data.GetReader([int]$res.Offset + 4, $size).ReadBytes($size)
    if ($size -ge 2 -and $bytes[0] -eq 0x4D -and $bytes[1] -eq 0x5A) {
      # The resource's name can have the project's name in front, so only the hash counts here
      $sha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLower()
      if (($known.Values | ForEach-Object { $_ }) -contains $sha) { "ok   ${name}: known, $sha" } else { $bad += "${name}: a program of its own, $sha" }
      continue
    }
    if ($size -lt 4 -or $bytes[0] -ne 0x50 -or $bytes[1] -ne 0x4B) { continue }
    $zips++
    $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($bytes))
    foreach ($e in $zip.Entries | Where-Object Name) {
      $s = $e.Open(); $m = [IO.MemoryStream]::new(); $s.CopyTo($m); $s.Dispose(); $b = $m.ToArray()
      $ext = [IO.Path]::GetExtension($e.Name)
      $isPe = $b.Length -ge 2 -and $b[0] -eq 0x4D -and $b[1] -eq 0x5A
      if ($b.Length -ge 2 -and $b[0] -eq 0x50 -and $b[1] -eq 0x4B) { $bad += "$name/$($e.FullName): a ZIP inside the ZIP"; continue }
      if (-not $isPe -and $ext -notin $programs) { continue }
      $seen++
      $sha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($b)).ToLower()
      if ($known[$e.Name] -contains $sha) { "ok   $name/$($e.FullName): known, $sha"; continue }
      $p = Join-Path $tmp "$seen.dll"; [IO.File]::WriteAllBytes($p, $b)
      $sig = Get-AuthenticodeSignature -LiteralPath $p
      if ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.Subject -like 'CN=Ethan Aldrich,*') { "ok   $name/$($e.FullName): signed" }
      elseif ($sig.Status -eq 'NotSigned' -and $e.FullName -eq 'mods/Kerosene.asi' -and (Test-Released $p $bytes)) { "ok   $name/$($e.FullName): not signed, from Kerosene's own release, $sha" }
      else { $bad += "$name/$($e.FullName): $($sig.Status), $sha" }
    }
  }
} finally { $pe.Dispose(); Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if (-not $zips) { $bad += 'no Kerosene ZIP found in the EXE' }
if ($bad) { $bad | ForEach-Object { "NOT  $_" }; throw "$($bad.Count) not allowed inside the installer. Every program in it has to be signed, except the Kerosene.asi in a published Kerosene release." }
"$seen programs in $zips ZIPs, all signed, known or from a Kerosene release"
