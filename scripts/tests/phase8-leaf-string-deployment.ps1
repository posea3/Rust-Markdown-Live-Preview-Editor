#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-leaf-string.ps1)
$build=Join-Path $repo target/phase-08-leaf-string/builds/diagnosis/baseline
foreach($kind in 'native-control','native'){
 Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo target/phase-08-leaf-string/deployment-model) {param($scratch)
  $r=Initialize-Phase8LeafStringSymbols $build $kind $scratch
  if([IO.Path]::GetFileName($r.pdb)-cne 'leaf_string_native.pdb'-or -not(Test-Path -LiteralPath $r.pdb)-or [IO.Path]::GetFileName($r.binary)-cne 'consumer_native.exe'){throw 'PE CodeView symbol filename lost during renamed deployment'}
  if(-not [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($r.binary)).Contains('leaf_string_native.pdb')){throw 'Expected embedded PDB basename differs'}
  $identity=Get-Phase8StackPdbIdentity ([IO.File]::ReadAllBytes($r.binary)) ([IO.File]::ReadAllBytes($r.pdb))
  if($r.identity-cne $identity-or (Get-FileHash $r.pdb).Hash-cne (Get-FileHash (Join-Path $build ($kind+'.pdb'))).Hash){throw 'Deployment changed original PDB identity/bytes'}
 }
}
'PASS: original PE PDB basename and matched control/labelled GUID survive renamed producer deployment'
