#Requires -Version 7.3
param([ValidatePattern('\A(?:HEAD|[a-f0-9]{40})\z')][string]$Revision='HEAD')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-noalloc-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-13-noalloc-editor
$p=Assert-Phase8NoallocInventory $archive $repo
$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $archive raw.manifest.json)))
$prefix='docs/performance/2026-12-13-noalloc-editor/'
$bytes=Read-Phase8GitBytes $repo @('archive','--format=tar',$Revision,'--',$prefix.TrimEnd('/')) 'Committed noalloc archive unavailable'
$reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($bytes,$false),$false)
$files=@();$hashes=@{}
try{while($null-ne ($entry=$reader.GetNextEntry())){
 if($entry.EntryType-notin @([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){continue}
 if(-not $entry.Name.StartsWith($prefix,[StringComparison]::Ordinal)){throw 'Committed evidence escaped archive prefix'}
 $key=$entry.Name.Substring($prefix.Length)
 if($key-cin @(Get-Phase8NoallocDerived)){continue}
 if($hashes.ContainsKey($key)){throw 'Committed evidence duplicate file'}
 $buffer=[IO.MemoryStream]::new();if($null-ne $entry.DataStream){$entry.DataStream.CopyTo($buffer)}
 $files+=@($key);$hashes[$key]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($buffer.ToArray()));$buffer.Dispose()
}}finally{$reader.Dispose()}
Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
"PASS:all $($files.Count) original raw Git blobs match sealed bytes at $Revision"
