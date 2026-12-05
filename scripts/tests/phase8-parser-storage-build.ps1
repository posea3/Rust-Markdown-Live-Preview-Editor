#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$own=Join-Path $repo ('target/phase-08-parser-storage-costs/build-review-'+[guid]::NewGuid().ToString('N'))
$fixture=Join-Path $own repository;$scripts=Join-Path $fixture scripts;$foreign=Join-Path $own caller
New-Item -ItemType Directory $scripts,$foreign|Out-Null
Copy-Item -LiteralPath (Join-Path $repo scripts/build-phase8-parser-storage-diagnostics.ps1) -Destination $scripts
Set-Content (Join-Path $fixture Cargo.toml) '[workspace]'
Set-Content (Join-Path $fixture Cargo.lock) '# build-routing fixture'
$binary=Join-Path $own artifact.exe;Set-Content $binary 'build-routing artifact'
# Substitute external source/registry/Cargo services; execute the actual builder
# entry point from a foreign CWD, including both successful and failing Cargo.
@'
function Get-Phase8EditCostSourcePins { param($Repository,$Commit) @{fixture=('A'*64)} }
function Read-Phase8GitBytes { param($Repository,$Arguments,$Message) ,[IO.File]::ReadAllBytes((Join-Path $Repository scripts/build-phase8-parser-storage-diagnostics.ps1)) }
function Get-Phase8IdentityHashes { param([byte[]]$Bytes) [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)) }
function Assert-Phase8Identity { param($Expected,[byte[]]$Bytes,$Message) if($Expected-cne (Get-Phase8IdentityHashes $Bytes)){throw $Message} }
'@|Set-Content (Join-Path $scripts phase8-edit-costs-provenance.ps1)
function git { if('rev-parse'-cin $args){'1'*40};$global:LASTEXITCODE=0 }
function rustc { 'rustc build-routing fixture' }
function Get-ItemPropertyValue { param($LiteralPath,$Name) 'build-routing CPU' }
$invocations=[Collections.Generic.List[object]]::new();$failCargo=$false
function cargo {
 $arguments=@($args);$invocations.Add([pscustomobject]@{cwd=$PWD.ProviderPath;arguments=$arguments})
 if($PWD.ProviderPath-cne $fixture){throw 'Parser storage Cargo used the foreign caller working directory'}
 $at=[array]::IndexOf($arguments,'--manifest-path')
 if($at-lt 0-or $arguments[$at+1]-cne (Join-Path $fixture Cargo.toml)){throw 'Parser storage Cargo did not bind its repository manifest'}
 if($failCargo){throw 'intentional Cargo failure'}
 $detail='--features'-cin $arguments
 foreach($name in 'phase8_profile','mdedit_core','mdedit_markdown','pulldown_cmark'){
  $features=@();if($detail){$features=switch($name){phase8_profile{@('allocation-profiling','parse-allocation-profiling')}mdedit_markdown{@('parse-allocation-profiling')}pulldown_cmark{@('mdedit-allocation-profiling')}default{@()}}}
  @{reason='compiler-artifact';target=@{name=$name;kind=@($(if($name-ceq 'phase8_profile'){'example'}else{'lib'}))};profile=@{opt_level='3';test=$false;debug_assertions=$false};features=@($features);executable=$(if($name-ceq 'phase8_profile'){$binary}else{$null})}|ConvertTo-Json -Depth 6 -Compress
 }
 @{reason='build-finished';success=$true}|ConvertTo-Json -Compress;$global:LASTEXITCODE=0
}
$initial=$PWD.ProviderPath
try{
 Set-Location -LiteralPath $foreign
 & (Join-Path $scripts build-phase8-parser-storage-diagnostics.ps1) -Directory output|Out-Null
 if($invocations.Count-ne 2-or $PWD.ProviderPath-cne $foreign){throw 'Parser storage successful build did not restore caller location'}
 $failCargo=$true;$failure=$null
 try{& (Join-Path $scripts build-phase8-parser-storage-diagnostics.ps1) -Directory failed|Out-Null}catch{$failure=$_.Exception.Message}
 if($failure-cne 'intentional Cargo failure'-or $PWD.ProviderPath-cne $foreign){throw 'Parser storage failed build did not restore caller location'}
}finally{Set-Location -LiteralPath $initial}
'PASS: parser storage builder binds repository CWD/manifest and restores caller after success/failure'
