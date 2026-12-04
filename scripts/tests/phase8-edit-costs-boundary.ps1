#Requires -Version 7.3
param([string]$ScratchRoot='target/phase-08-edit-source-costs')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
$root=Join-Path $repo ($ScratchRoot+'/boundary-'+[guid]::NewGuid().ToString('N'))
foreach($kind in @('cpu','allocation')){
 $dir=Join-Path $root $kind;New-Item -ItemType Directory $dir -Force|Out-Null
 [IO.File]::WriteAllText((Join-Path $dir '.edit-cost-archive'),('phase8-edit-costs-v1/'+$kind));[IO.File]::WriteAllText((Join-Path $dir verification.json),'preserve')
}
$wrongCase=$repo.ToUpperInvariant();if($wrongCase-ceq $repo){$wrongCase=$repo.ToLowerInvariant()}
$failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory (Join-Path $root cpu) -AllocationDirectory (Join-Path $root allocation) -Repository $wrongCase|Out-Null}catch{$failure=$_.Exception.Message}
foreach($kind in @('cpu','allocation')){if(-not $failure-or -not (Test-Path -LiteralPath (Join-Path $root "$kind/verification.json"))-or [IO.File]::ReadAllText((Join-Path $root "$kind/verification.json"))-cne 'preserve'){throw 'Case-mismatched declared ancestor invalidated sentinels'}}
$cases=1
# OneDrive ancestors can mask the old bug by rejecting an unrelated reparse
# point first. Reproduce the absent matching ancestor in an ordinary temp tree.
$tempBase=if($IsWindows-and (Test-Path -LiteralPath 'C:/Users/Public/Documents/ESTsoft/CreatorTemp')){[IO.Path]::GetFullPath('C:/Users/Public/Documents/ESTsoft/CreatorTemp')}else{[IO.Path]::GetFullPath([IO.Path]::GetTempPath())}
$tempRoot=Join-Path $tempBase ('phase8-boundary-'+[guid]::NewGuid().ToString('N'))
$created=$false
try{
 New-Item -ItemType Directory $tempRoot|Out-Null;$created=$true
 foreach($kind in @('cpu','allocation')){
  $dir=Join-Path $tempRoot ('repo/'+$kind);New-Item -ItemType Directory $dir -Force|Out-Null
  [IO.File]::WriteAllText((Join-Path $dir '.edit-cost-archive'),('phase8-edit-costs-v1/'+$kind));[IO.File]::WriteAllText((Join-Path $dir verification.json),'preserve')
 }
 $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory (Join-Path $tempRoot repo/cpu) -AllocationDirectory (Join-Path $tempRoot repo/allocation) -Repository (Join-Path $tempRoot Repo)|Out-Null}catch{$failure=$_.Exception.Message}
 foreach($kind in @('cpu','allocation')){if(-not $failure-or -not (Test-Path -LiteralPath (Join-Path $tempRoot "repo/$kind/verification.json"))-or [IO.File]::ReadAllText((Join-Path $tempRoot "repo/$kind/verification.json"))-cne 'preserve'){throw 'Absent exact repository ancestor invalidated sentinels'}}
 $cases++
}finally{
 if(-not $tempRoot.StartsWith($tempBase,[StringComparison]::Ordinal)-or (Split-Path $tempRoot -Leaf)-cnotmatch '^phase8-boundary-[a-f0-9]{32}$'){throw 'Test temp cleanup boundary differs'}
 if($created){
  if(@(Get-ChildItem -LiteralPath $tempRoot -Recurse -Force|Where-Object {$_.Attributes-band [IO.FileAttributes]::ReparsePoint}).Count){throw 'Linked test temp cleanup refused'}
  Remove-Item -LiteralPath $tempRoot -Recurse -Force
 }
}
if($IsLinux){
 foreach($checkout in @('Repo','repo')){foreach($kind in @('cpu','allocation')){
  $dir=Join-Path $root ($checkout+'/'+$kind);New-Item -ItemType Directory $dir -Force|Out-Null
  [IO.File]::WriteAllText((Join-Path $dir '.edit-cost-archive'),('phase8-edit-costs-v1/'+$kind));[IO.File]::WriteAllText((Join-Path $dir verification.json),'preserve')
 }}
 $failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory (Join-Path $root repo/cpu) -AllocationDirectory (Join-Path $root repo/allocation) -Repository (Join-Path $root Repo)|Out-Null}catch{$failure=$_.Exception.Message}
 foreach($checkout in @('Repo','repo')){foreach($kind in @('cpu','allocation')){if(-not $failure-or [IO.File]::ReadAllText((Join-Path $root "$checkout/$kind/verification.json"))-cne 'preserve'){throw 'Case-distinct sibling checkout was invalidated'}}};$cases++
}
Write-Output "PASS: $cases exact repository ancestor boundary cases"
