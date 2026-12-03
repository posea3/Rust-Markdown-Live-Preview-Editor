#Requires -Version 7.3
param(
 [Parameter(Mandatory)][string]$Binary,[Parameter(Mandatory)][string]$Directory,[string]$BuildManifest,
 [ValidateSet('mixed-10kb','mixed-100kb','mixed-1mb')][string]$Fixture='mixed-1mb',
 [ValidateSet('total','stages')][string]$Role='total',[ValidateSet('legacy','indexed')][string]$Preparation='indexed',
 [ValidateSet('baseline','optimized')][string]$AnchorLayout='optimized',
 [ValidateSet('baseline','optimized')][string]$RefreshReuse='baseline',
 [ValidateSet('baseline','optimized')][string]$FirstRefresh='baseline',
 [ValidateSet('edit','selection')][string]$Action='edit',
 [ValidateRange(1,10)][int]$Samples=3,[ValidateRange(0,3)][int]$Warmups=1,[switch]$AllowDirty
)
$ErrorActionPreference='Stop'
$Fixture=$Fixture.ToLowerInvariant();$Role=$Role.ToLowerInvariant();$Preparation=$Preparation.ToLowerInvariant()
$AnchorLayout=$AnchorLayout.ToLowerInvariant();$RefreshReuse=$RefreshReuse.ToLowerInvariant()
$FirstRefresh=$FirstRefresh.ToLowerInvariant();$Action=$Action.ToLowerInvariant()
if(-not $PSBoundParameters.ContainsKey('RefreshReuse')){$RefreshReuse='optimized'}
if($Preparation-cne 'indexed'-or $AnchorLayout-cne 'optimized'-or $RefreshReuse-cne 'optimized'){throw 'Native protocol6 requires indexed preparation, optimized anchors and reservation refresh'}
if(-not $IsWindows){throw 'Native CPU observer requires Windows'}
$repo=Split-Path $PSScriptRoot -Parent;$binaryPath=(Resolve-Path -LiteralPath $Binary).ProviderPath
$output=[IO.Path]::GetFullPath($Directory)
if(Test-Path -LiteralPath $output){throw 'Fresh native output directory required'}
$dirty=@(git -C $repo status --porcelain -uno).Count-gt 0
if($dirty-and -not $AllowDirty){throw 'Clean committed native sources required; AllowDirty is for unarchived development smoke tests'}
. (Join-Path $PSScriptRoot 'phase8-native-provenance.ps1')
$source='unbound-development';$manifestHash='';$binaryHash=(Get-FileHash -LiteralPath $binaryPath).Hash
if(-not $AllowDirty){
 if(-not $BuildManifest){throw 'Native formal capture requires a frozen BuildManifest'}
 $build=Read-Phase8NativeBuild $BuildManifest $binaryPath $repo
 Assert-Phase8NativeProducerProtocol -Build $build -Protocol 6 -Repository $repo
 $source=$build.source_commit;$manifestHash=(Get-FileHash -LiteralPath $BuildManifest).Hash
}
New-Item -ItemType Directory -Path $output|Out-Null
if(-not $AllowDirty){Copy-Item -LiteralPath $BuildManifest -Destination (Join-Path $output 'build-manifest.json')}
$run=[guid]::NewGuid().ToString('N');$pipe='mdedit-native-'+$run
$run|Set-Content -LiteralPath (Join-Path $output '.native-profile-run')
if($null-eq ('Phase8NativeObserver'-as [type])){Add-Type -Path @((Join-Path $PSScriptRoot 'phase8-native-models.cs'),(Join-Path $PSScriptRoot 'phase8-native-observer.cs'))}
@{schema=6;preparation=$Preparation;anchor_layout=$AnchorLayout;refresh_reuse=$RefreshReuse;first_refresh=$FirstRefresh;action=$Action;formal=(-not $AllowDirty);build_manifest_sha256=$manifestHash;run_id=$run;source_commit=$source;source_dirty=$dirty;binary_sha256=$binaryHash;fixture=$Fixture;role=$Role;samples=$Samples;warmups=$Warmups;features='native-host-profiling';started_utc=[DateTimeOffset]::UtcNow.ToString('o')}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $output 'capture.json')
$observer=[Phase8NativeObserver]::new($pipe,$output,$run,$Fixture,$Role,$Samples,$Warmups,$binaryHash,$source,$Preparation,$AnchorLayout,$RefreshReuse,$FirstRefresh,$Action,6)
$child=$null;$stdout=$null;$stderr=$null;$outTask=$null;$errTask=$null
try{
 $info=[Diagnostics.ProcessStartInfo]::new($binaryPath);$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.WorkingDirectory=$repo;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 foreach($key in @($info.Environment.Keys)){if($key.StartsWith('MDEDIT_')){$null=$info.Environment.Remove($key)}}
 foreach($pair in @(@('PIPE',$pipe),@('RUN',$run),@('FIXTURE',$Fixture),@('ROLE',$Role),@('PREPARATION',$Preparation),@('ANCHOR_LAYOUT',$AnchorLayout),@('REFRESH_REUSE',$RefreshReuse),@('FIRST_REFRESH',$FirstRefresh),@('ACTION',$Action),@('SAMPLES',[string]$Samples),@('WARMUPS',[string]$Warmups))){$info.Environment['MDEDIT_NATIVE_'+$pair[0]]=$pair[1]}
 $child=[Diagnostics.Process]::Start($info)
 $stdout=[IO.FileStream]::new((Join-Path $output 'stdout.log'),[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read,1,[IO.FileOptions]::WriteThrough);$stderr=[IO.FileStream]::new((Join-Path $output 'stderr.log'),[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read,1,[IO.FileOptions]::WriteThrough)
 $outTask=$child.StandardOutput.BaseStream.CopyToAsync($stdout);$errTask=$child.StandardError.BaseStream.CopyToAsync($stderr)
 $accepted=$observer.Run($child)
}finally{
 if($null-ne $child-and -not $child.HasExited){$child.Kill($true);$child.WaitForExit()}
 try{foreach($task in @($outTask,$errTask)){if($null-ne $task){$null=$task.GetAwaiter().GetResult()}}}finally{
  foreach($stream in @($stdout,$stderr)){if($null-ne $stream){$stream.Dispose()}}
  $observer.Dispose();if($null-ne $child){$child.Dispose()}
 }
}
if($accepted){& (Join-Path $PSScriptRoot 'extract-phase8-native.ps1') -Directory $output -AllowDevelopment:$AllowDirty}else{Get-Content -LiteralPath (Join-Path $output 'process.json')}
