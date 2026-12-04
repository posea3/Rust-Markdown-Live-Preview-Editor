#Requires -Version 7.3
param([string]$CpuEvidence,[string]$AllocationEvidence,[string]$ScratchRoot='target/phase-08-edit-source-costs')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-edit-costs-audit.ps1)
if(-not $CpuEvidence){$CpuEvidence=Join-Path $repo docs/performance/2026-12-04-edit-source-cpu}
if(-not $AllocationEvidence){$AllocationEvidence=Join-Path $repo docs/performance/2026-12-04-edit-source-allocation}
$root=Join-Path $repo ($ScratchRoot+'/publication-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root|Out-Null
$left=Join-Path $root cpu;$right=Join-Path $root allocation
Copy-Item -LiteralPath $CpuEvidence -Destination $left -Recurse -Force;Copy-Item -LiteralPath $AllocationEvidence -Destination $right -Recurse -Force
[IO.File]::WriteAllText((Join-Path $left pair-complete.json),'{"complete":true}')
New-Item -ItemType Directory (Join-Path $left '.verification.json.pending')|Out-Null
$failure=$null;try{Invoke-Phase8EditCostAudit -CpuDirectory $left -AllocationDirectory $right -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
if(-not $failure-or (Test-Path -LiteralPath (Join-Path $left pair-complete.json))){throw 'Initial invalidation failure retained an authoritative pair record'}
Write-Output 'PASS: initial invalidation removes pair authority first'
$interrupted=Join-Path $root interrupted;New-Item -ItemType Directory $interrupted|Out-Null
Copy-Item -LiteralPath $CpuEvidence -Destination (Join-Path $interrupted cpu) -Recurse -Force;Copy-Item -LiteralPath $AllocationEvidence -Destination (Join-Path $interrupted allocation) -Recurse -Force
$worker=Join-Path $root interrupt-worker.ps1
@'
param([string]$Repository,[string]$Directory)
$ErrorActionPreference='Stop'
. (Join-Path $Repository scripts/phase8-edit-costs-audit.ps1)
$script:certificates=0
function Move-Item {
 param([string]$LiteralPath,[string]$Destination)
 Microsoft.PowerShell.Management\Move-Item -LiteralPath $LiteralPath -Destination $Destination
 if((Split-Path $Destination -Leaf)-ceq 'verification.json'){
  $script:certificates++
  if($script:certificates-eq 1){[IO.File]::WriteAllText((Join-Path $Directory reached),'first per-side publication');[Threading.Thread]::Sleep(60000)}
 }
}
$null=Invoke-Phase8EditCostAudit -CpuDirectory (Join-Path $Directory cpu) -AllocationDirectory (Join-Path $Directory allocation) -Repository $Repository
'@|Set-Content -LiteralPath $worker
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=(Get-Command pwsh).Source;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
foreach($argument in @('-NoProfile','-File',$worker,'-Repository',$repo,'-Directory',$interrupted)){$info.ArgumentList.Add($argument)}
$child=[Diagnostics.Process]::new();$child.StartInfo=$info
try{
 if(-not $child.Start()){throw 'Publication interrupt worker did not start'}
 $stdout=$child.StandardOutput.ReadToEndAsync();$stderr=$child.StandardError.ReadToEndAsync();$watch=[Diagnostics.Stopwatch]::StartNew()
 while(-not (Test-Path -LiteralPath (Join-Path $interrupted reached))-and -not $child.HasExited-and $watch.Elapsed.TotalSeconds-lt 45){[Threading.Thread]::Sleep(50)}
 if(-not (Test-Path -LiteralPath (Join-Path $interrupted reached))){if(-not $child.HasExited){$child.Kill($true);$child.WaitForExit()};throw ('Did not reach per-side publication: '+$stderr.GetAwaiter().GetResult())}
 $child.Kill($true);$child.WaitForExit()
 $prepared=Get-Content -LiteralPath (Join-Path $interrupted cpu/verification.json) -Raw|ConvertFrom-Json -AsHashtable
 if((Test-Path -LiteralPath (Join-Path $interrupted cpu/pair-complete.json))-or $prepared.state-cne 'prepared'-or $prepared.authoritative-isnot [bool]-or $prepared.authoritative){throw 'Interrupted single-side output remained authoritative'}
}finally{if(-not $child.HasExited){$child.Kill($true);$child.WaitForExit()};$child.Dispose()}
Write-Output 'PASS: real process interruption after first per-side publication leaves no pair authority'
