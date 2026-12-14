#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-metadata-cpu.ps1)
$root=Join-Path $repo ('target/phase-08-metadata-cpu/tests/source-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
$head=(git -C $repo rev-parse HEAD).Trim()
$archive=Get-Phase8StackSourceArchive $repo $head
$actual=Expand-Phase8MetadataSource $archive (Join-Path $root valid)
$expected=Get-Phase8StackRuntimePins $repo $head
if(Compare-Object -CaseSensitive @($actual.Keys|Sort-Object) @($expected.Keys|Sort-Object)){throw 'Extracted source membership differs'}
foreach($key in $expected.Keys){if($actual[$key]-cne$expected[$key]-or (Get-FileHash -LiteralPath (Join-Path (Join-Path $root valid) $key)).Hash-cne$expected[$key]){throw 'Extracted source byte identity differs'}}
$passed=1
foreach($name in @('../escape.txt','nested/../../escape.txt','/absolute.txt','C:\absolute.txt','safe.txt')){
 $memory=[IO.MemoryStream]::new()
 $writer=[System.Formats.Tar.TarWriter]::new($memory,[System.Formats.Tar.TarEntryFormat]::Pax,$true)
 $kind=if($name-ceq'safe.txt'){[System.Formats.Tar.TarEntryType]::SymbolicLink}else{[System.Formats.Tar.TarEntryType]::RegularFile}
 $entry=[System.Formats.Tar.PaxTarEntry]::new($kind,$name)
 if($kind-eq[System.Formats.Tar.TarEntryType]::SymbolicLink){$entry.LinkName='../escape.txt'}else{$entry.DataStream=[IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes('payload'))}
 $writer.WriteEntry($entry);$writer.Dispose();$bytes=$memory.ToArray();$memory.Dispose()
 $caught=$false
 try{$null=Expand-Phase8MetadataSource $bytes (Join-Path $root ('bad-'+$passed))}catch{$caught=$true}
 if(-not$caught){throw 'Unsafe runtime source admitted: '+$name}
 $passed++
}
if(Test-Path -LiteralPath (Join-Path $root escape.txt)){throw 'Archive wrote outside destination'}
"Metadata actual source/PAX/boundary models: $passed passed"
