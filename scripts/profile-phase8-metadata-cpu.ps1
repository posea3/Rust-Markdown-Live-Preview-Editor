#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildManifest,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$DiagnosticBaseline,[string]$CandidateCommit='',
 [string]$Fixture='mixed-1mb',[string]$Route='assemble',[ValidateRange(1,1024)][int]$Iterations=64,[IO.FileStream]$CaptureLease,
 [string]$ExpectedVariant='',[string]$ExpectedKind='',[string]$ExpectedManifestSha256='')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-metadata-run.ps1)
$lease=Use-Phase8GrowthCopyCapture $repo $CaptureLease
try{
 if(-not$IsWindows-or [IntPtr]::Size-ne8-or @(git -C $repo status --porcelain -uno).Count){throw 'Metadata capture requires clean Windows64'}
 $controller=(git -C $repo rev-parse HEAD).Trim()
 $admission=Join-Path $repo target/phase-08-metadata-cpu/admission
 Assert-Phase8MetadataAdmission $repo $admission $lease.stream
 $build=Assert-Phase8MetadataBuild $repo $BuildManifest $DiagnosticBaseline $CandidateCommit
 $manifestHash=(Get-FileHash -LiteralPath $BuildManifest).Hash
 if($ExpectedVariant-or$ExpectedKind-or$ExpectedManifestSha256){
  if(-not$ExpectedVariant-or -not$ExpectedKind-or $ExpectedManifestSha256-cnotmatch'\A[A-F0-9]{64}\z'-or $manifestHash-cne$ExpectedManifestSha256){throw 'Metadata scheduled manifest identity differs'}
  Assert-Phase8MetadataSlotBuild $build @{variant=$ExpectedVariant;kind=$ExpectedKind} $DiagnosticBaseline $CandidateCommit
 }
 $mode=Assert-Phase8MetadataWork $build.kind $Fixture $Route $Iterations
 $out=Assert-Phase8MetadataOutput $repo $Directory
 $paths=@(Get-Phase8MetadataTools $repo)
 $tracked=@(git -C $repo ls-files --error-unmatch -- @paths)
 if($LASTEXITCODE-or (Compare-Object -CaseSensitive @($paths|Sort-Object) @($tracked|Sort-Object))){throw 'Metadata collector must be committed at the current clean head'}
 $tools=@{};foreach($key in $paths){$tools[$key]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $repo $key))))[0]}
 [IO.Directory]::CreateDirectory($out)|Out-Null
 $temp=Join-Path $out child-temp;[IO.Directory]::CreateDirectory($temp)|Out-Null
 $run=[guid]::NewGuid().ToString('N');$binary=Join-Path (Split-Path $BuildManifest -Parent) ($build.kind+'.exe')
 $capture=[ordered]@{schema=1;protocol=1;collector_version='metadata-cpu-v1';powershell_version=$PSVersionTable.PSVersion.ToString();formal=$true;run_id=$run;pid=0;fixture=$Fixture;route=$Route;policy='optimized';iterations=$Iterations;warmups=(Get-Phase8MetadataWarmups $build.kind);mode=$mode;kind=$build.kind;variant=$build.variant;source_commit=$build.runtime_commit;controller_commit=$controller;build_controller_commit=$build.controller_commit;build_manifest_sha256=(Get-FileHash -LiteralPath $BuildManifest).Hash;binary_sha256=$build.binary_sha256;tool_sha256=$tools;validation_directory=$out;started_utc=[DateTimeOffset]::UtcNow.ToString('o');source_dirty=$false}
 $capture|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $out capture.json)
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$binary;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
 $info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.Environment.Clear();$info.Environment['SystemRoot']=$env:SystemRoot;$info.Environment['PATH']=Join-Path $env:SystemRoot System32
 $info.Environment['TEMP']=$temp;$info.Environment['TMP']=$temp;$info.Environment['MDEDIT_COPY_RUN_ID']=$run
 $childArguments=if($build.kind-ceq'metadata-requests'){@($Fixture,'optimized','1')}else{@($Fixture,$Route,'optimized',[string]$Iterations)}
 foreach($a in $childArguments){$info.ArgumentList.Add($a)}
 $process=Invoke-Phase8MetadataProcess $info $out $run 90 $admission $lease.stream
 $capture.pid=$process.pid;$capture|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $out capture.json)
 if((git -C $repo rev-parse HEAD).Trim()-cne$controller-or @(git -C $repo status --porcelain -uno).Count-or (Get-FileHash -LiteralPath $binary).Hash-cne$build.binary_sha256-or (Get-FileHash -LiteralPath $BuildManifest).Hash-cne$manifestHash){throw 'Metadata source/artifact/manifest changed during capture'}
 if($process.status-cne'completed'){throw ('Metadata failed attempt retained: '+$process.error)}
 try{
  $result=Read-Phase8MetadataWorkload $out
  @{schema=1;valid=$true;run_id=$run}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $out verification.json)
 }catch{
  $message=$_.Exception.Message
  @{schema=1;valid=$false;run_id=$run;error=$message;failure_identity=(Get-Phase8MetadataFailureIdentity $message $out)}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $out verification.json)
  throw
 }
 $result|ConvertTo-Json -Depth 12|Set-Content -LiteralPath (Join-Path $out result.json)
 "Captured metadata $($build.variant)/$($build.kind)/$Fixture/$Route/$run"
}finally{if($lease.owned){$lease.stream.Dispose()}}
