#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-noalloc.ps1)
. (Join-Path $PSScriptRoot phase8-native-provenance.ps1)
function Get-Phase8EditorMemoryCargoArguments {param($Recipe,[string]$ManifestPath,[string]$TargetDirectory)
 $a=@('build','--release','--offline','--locked','--message-format=json-render-diagnostics','--manifest-path',$ManifestPath,'--target-dir',$TargetDirectory,'-p','mdedit-ime-lab','--bin','mdedit-ime-lab','--no-default-features','--features','native-host-profiling','--target',$Recipe.target,'--config',('build.rustc='+($Recipe.compiler_executable.Replace('\','/')|ConvertTo-Json -Compress)))
 foreach($key in $Recipe.settings.Keys){$a+=@('--config',('profile.release.'+$key.Replace('_','-')+'='+($Recipe.settings[$key]|ConvertTo-Json -Compress)))};$a
}
function Get-Phase8EditorMemoryArtifact {param([string[]]$Lines,$Build)
 if($Build.debug-is [bool]-or [string]$Build.debug-cne '0'){throw 'Editor memory ordinary debug recipe differs'}
 Assert-Phase8StackFreshBuild $Build
 if($Build.recipe.compiler_executable-cnotmatch '\A[A-Za-z]:[\\/].+\.exe\z'){throw 'Editor native compiler path differs'}
 $argsRecorded=@($Build.cargo_arguments);$paths=@()
 foreach($name in '--manifest-path','--target-dir'){
  $at=[Array]::IndexOf($argsRecorded,$name)
  if($at-lt 0-or $at+1-ge $argsRecorded.Count-or @($argsRecorded|Where-Object {$_-ceq $name}).Count-ne 1){throw 'Editor native build path argument differs'}
  $paths+=@(ConvertTo-Phase8ConsumerRecordedPath $argsRecorded[$at+1])
 }
 $expected=@(Get-Phase8EditorMemoryCargoArguments $Build.recipe $argsRecorded[[Array]::IndexOf($argsRecorded,'--manifest-path')+1] $argsRecorded[[Array]::IndexOf($argsRecorded,'--target-dir')+1])
 if($argsRecorded.Count-ne $expected.Count){throw 'Editor native exact command coverage differs'}
 for($i=0;$i-lt $expected.Count;$i++){if($argsRecorded[$i]-isnot [string]-or $argsRecorded[$i]-cne $expected[$i]){throw 'Editor native exact command differs'}}
 if(-not $paths[0].EndsWith('/Cargo.toml',[StringComparison]::Ordinal)){throw 'Editor native root manifest differs'}
 $root=$paths[0].Substring(0,$paths[0].Length-11)
 $rows=@($Lines|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
 $finished=@($rows|Where-Object reason -CEQ build-finished)
 if($finished.Count-ne 1-or $rows[-1].reason-cne 'build-finished'-or $finished[0].success-isnot [bool]-or -not $finished[0].success){throw 'Editor native terminal Cargo success differs'}
 $producer=$null
 foreach($entry in @(@('mdedit-ime-lab','examples/ime-lab','mdedit-ime-lab','bin','0.1.0'),@('mdedit-markdown','crates/mdedit-markdown','mdedit_markdown','lib','0.1.0'),@('mdedit-core','crates/mdedit-core','mdedit_core','lib','0.1.0'),@('pulldown-cmark','vendor/pulldown-cmark','pulldown_cmark','lib','0.13.6'))){
  $artifacts=@($rows|Where-Object {$_.reason-ceq 'compiler-artifact'-and $_.target.name-ceq $entry[2]})
  if($artifacts.Count-ne 1){throw 'Editor native original artifact membership differs'};$r=$artifacts[0];$owner=$root+'/'+$entry[1];$native=$entry[2]-ceq 'mdedit-ime-lab'
  $packagePattern='\Apath\+(file:.*)#(?:'+[regex]::Escape($entry[0])+'@)?'+[regex]::Escape($entry[4])+'\z'
  if($r.package_id-cnotmatch $packagePattern){throw 'Editor native original package differs'}
  $packagePath=ConvertTo-Phase8ConsumerRecordedPath ([Uri]$Matches[1]).LocalPath
  $tail=if($native){'/src/main.rs'}else{'/src/lib.rs'}
  if($packagePath-cne $owner-or (ConvertTo-Phase8ConsumerRecordedPath $r.manifest_path)-cne ($owner+'/Cargo.toml')-or (ConvertTo-Phase8ConsumerRecordedPath $r.target.src_path)-cne ($owner+$tail)-or (@($r.target.kind)-join ',')-cne $entry[3]){throw 'Editor native original source/target differs'}
  $features=if($native){'native-host-profiling'}else{''}
  if((@($r.features|Sort-Object)-join ',')-cne $features-or $r.profile.debuginfo-is [bool]-or [string]$r.profile.debuginfo-cne '0'-or [string]$r.profile.opt_level-cne '3'){throw 'Editor native exact feature/debug/optimization differs'}
  foreach($flag in 'overflow_checks','debug_assertions','test'){if($r.profile.$flag-isnot [bool]-or $r.profile.$flag){throw 'Editor native ordinary profile differs'}}
  if($native){$producer=$r}
 }
 $executable=$paths[1]+'/'+$Build.recipe.target+'/release/mdedit-ime-lab.exe'
 if((ConvertTo-Phase8ConsumerRecordedPath $producer.executable)-cne $executable){throw 'Editor native original executable differs'}
 [string]$producer.executable
}
function Read-Phase8EditorMemoryBuild {param([string]$Repository,[string]$Manifest,[string]$DiagnosticBaseline,[string]$Candidate)
 $repo=[IO.Path]::GetFullPath($Repository);$b=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json -AsHashtable
 $runtime=Get-Phase8NoallocRuntime $b.variant native-editor $DiagnosticBaseline $Candidate
 Assert-Phase8StackFreshBuild $b
 if($b.kind-cne 'native-editor'-or $b.features-cne 'native-host-profiling'-or $b.runtime_commit-cne $runtime-or $b.source_commit-cne $runtime-or $b.debug-ne 0-or $b.overlay_sha256.Count-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Editor native frozen build differs'}
 Assert-Phase8GrowthCopyBuildController $repo $b.controller_commit ((git -C $repo rev-parse HEAD).Trim()) $runtime
 $pins=Get-Phase8StackRuntimePins $repo $runtime
 if(Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object)){throw 'Editor native source membership differs'}
 foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Editor native original source bytes differ'}}
 $parent=Split-Path $Manifest -Parent;$binary=Join-Path $parent native-editor.exe
 if((Get-FileHash -LiteralPath $binary).Hash-cne $b.binary_sha256){throw 'Editor native binary hash differs'}
 $null=Get-Phase8EditorMemoryArtifact ([IO.File]::ReadAllLines((Join-Path $parent native-editor-cargo.jsonl))) $b
 Assert-Phase8NativeProducerProtocol -Build $b -Protocol 6 -Repository $repo
 $b
}
