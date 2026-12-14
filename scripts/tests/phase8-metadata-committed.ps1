#Requires -Version 7.3
param([ValidatePattern('\A(?:HEAD|[a-f0-9]{40})\z')][string]$Revision='HEAD')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-14-metadata-cpu
$p=Assert-Phase8MetadataInventory $archive $repo
$m=ConvertFrom-Phase8SecondpassRawManifest ([IO.File]::ReadAllText((Join-Path $archive raw.manifest.json)))
$prefix='docs/performance/2026-12-14-metadata-cpu/'
$bytes=Read-Phase8GitBytes $repo @('archive','--format=tar',$Revision,'--',$prefix.TrimEnd('/')) 'Committed metadata archive unavailable'
$reader=[System.Formats.Tar.TarReader]::new([IO.MemoryStream]::new($bytes,$false),$false);$files=@();$hashes=@{}
try{while($null-ne($entry=$reader.GetNextEntry())){
 if($entry.EntryType-notin@([System.Formats.Tar.TarEntryType]::RegularFile,[System.Formats.Tar.TarEntryType]::V7RegularFile)){continue}
 if(-not$entry.Name.StartsWith($prefix,[StringComparison]::Ordinal)){throw 'Committed metadata escaped archive prefix'}
 $key=$entry.Name.Substring($prefix.Length);if($key-cin@(Get-Phase8MetadataDerived)){continue};if($hashes.ContainsKey($key)){throw 'Committed metadata duplicate file'}
 $buffer=[IO.MemoryStream]::new();if($null-ne$entry.DataStream){$entry.DataStream.CopyTo($buffer)}
 $files+=@($key);$hashes[$key]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($buffer.ToArray()));$buffer.Dispose()
}}finally{$reader.Dispose()}
Assert-Phase8SecondpassFileIdentity $files $m $p $hashes
"PASS:all $($files.Count) metadata original raw Git blobs match sealed bytes at $Revision"
