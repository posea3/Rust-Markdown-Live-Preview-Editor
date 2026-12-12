#Requires -Version 7.3
param([switch]$Full)
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-builder-assembly-evidence.ps1)
$archive=Join-Path $repo docs/performance/2026-12-09-builder-assembly
$rows=@(Import-Csv (Join-Path $archive native-hot.csv))
function Assert-HotIdentity([object[]]$Rows){
 if($Rows.Count-ne 80){throw 'Hot symbol coverage differs'}
 $groups=@{}
 foreach($r in $Rows){
  if($r.PSObject.Properties.Name-cnotcontains 'kind'-or $r.PSObject.Properties.Name-cnotcontains 'sequence'){throw 'Native hot row has no kind/sequence identity'}
  if($r.group-cnotin @('diagnosis-native','native')-or [string]$r.sequence-cnotmatch '\A[1-4]\z'){throw 'Native hot occurrence differs'}
  $s=@(Get-Phase8BuilderAssemblySchedule $r.group)[[int]$r.sequence-1]
  foreach($key in 'kind','fixture','variant','route'){if([string]$r.$key-cne [string]$s.$key){throw 'Native hot kind/sequence mapping differs'}}
  $null=ConvertTo-Phase8StackWeight $r.seconds;$key=$r.group+'/'+$r.sequence;$groups[$key]=[int]$groups[$key]+1
 }
 if($groups.Count-ne 8-or @($groups.Values|Where-Object {$_-ne 10}).Count){throw 'Native hot profile grouping differs'}
}
Assert-HotIdentity $rows
Assert-HotIdentity @($rows|Sort-Object name,seconds)
foreach($fault in 'kind','sequence','missing','cross-profile'){
 $copy=@($rows|ForEach-Object {$_.PSObject.Copy()});switch($fault){kind{$copy[0].kind='native'}sequence{$copy[0].sequence=2}missing{$copy[0].PSObject.Properties.Remove('kind')}cross-profile{$copy[0].sequence=4}}
 $failed=$false;try{Assert-HotIdentity $copy}catch{$failed=$true};if(-not $failed){throw "Accepted hot identity $fault"}
}
if($Full){
 $r=Read-Phase8BuilderAssemblyArchive $archive $repo
 Assert-Phase8StackTable @($r.hot) (Join-Path $archive native-hot.csv)
 foreach($name in 'observations','diagnosis','requests','deltas','increases'){Assert-Phase8StackTable @($r.$name) (Join-Path $archive ($name+'.csv'))}
 Assert-Phase8StackTable @($r.native) (Join-Path $archive native.csv);Assert-Phase8StackTable @($r.buckets) (Join-Path $archive native-buckets.csv)
 Assert-Phase8StackVerdict $r.verdict (Join-Path $archive verdict.json)
 if($r.verdict.valid-ne 133-or $r.verdict.native_profiles-ne 8-or $r.verdict.request_profiles-ne 27-or $r.deltas.Count-ne 954-or $r.increases.Count-ne 133-or $r.verdict.candidate_accepted){throw 'Prior builder assembly evidence changed'}
}
'PASS: 6 real hot-row kind/sequence/order/corruption cases; original numeric evidence retained'
