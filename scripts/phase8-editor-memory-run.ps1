#Requires -Version 7.3
. (Join-Path $PSScriptRoot phase8-editor-memory-build.ps1)
. (Join-Path $PSScriptRoot phase8-editor-memory-replay.ps1)
function Get-Phase8EditorMemoryPipe {param([string]$RunId)
 if($RunId-cnotmatch '\A[a-f0-9]{32}\z'){throw 'Editor memory pipe run identity differs'}
 'mdedit-native-'+$RunId
}
function Get-Phase8EditorMemoryTools {
 @('scripts/profile-phase8-editor-memory.ps1','scripts/phase8-editor-memory-run.ps1','scripts/phase8-editor-memory-build.ps1','scripts/phase8-editor-memory.ps1','scripts/phase8-editor-memory-replay.ps1','scripts/phase8-editor-memory-observer.cs','scripts/phase8-editor-memory-fixture.cs','scripts/phase8-noalloc.ps1','scripts/phase8-noalloc-allocation.ps1','scripts/phase8-leaf-string.ps1','scripts/phase8-leaf-string-shapes.csv','scripts/phase8-child-payload-operations.csv','scripts/phase8-build-drop.ps1','scripts/phase8-consumer.ps1','scripts/phase8-secondpass.ps1','scripts/phase8-secondpass-evidence.ps1','scripts/phase8-owned-payload.ps1','scripts/phase8-stack-cpu.ps1','scripts/phase8-stack-evidence.ps1','scripts/phase8-stack-safety.ps1','scripts/phase8-growth-copy.ps1','scripts/phase8-diagnostic-scratch.ps1','scripts/phase8-evidence-identities.ps1','scripts/extract-phase8-native.ps1','scripts/phase8-native-models.ps1','scripts/phase8-native-models.cs','scripts/phase8-native-provenance.ps1','scripts/phase8-native-preparation.ps1','scripts/phase8-native-anchor-layout.ps1','scripts/phase8-native-refresh-reuse.ps1','scripts/phase8-native-first-refresh.ps1')
}
function Get-Phase8EditorMemoryMedian {param([object[]]$Values)
 $v=@($Values|ForEach-Object {[decimal]$_}|Sort-Object)
 if(-not $v.Count){throw 'Editor median input empty'}
 $mid=[int][Math]::Floor($v.Count/2)
 if($v.Count%2){$v[$mid]}else{($v[$mid-1]+$v[$mid])/2}
}
function Assert-Phase8EditorMemoryRunner {param($Io,$Metadata,$Process,$Hashes)
 $io=$Io;$m=$Metadata;$p=$Process
 if(($io.schema-isnot [int]-and $io.schema-isnot [long])-or $io.schema-ne 1-or $io.run_id-cne $m.run_id-or $io.run_id-cnotmatch '\A[a-f0-9]{32}\z'-or $io.pid-ne $m.pid-or $io.process_creation_100ns-cne $m.process_creation_100ns-or $io.stdout_complete-isnot [bool]-or -not $io.stdout_complete-or $io.stderr_complete-isnot [bool]-or -not $io.stderr_complete-or $io.exit_available-isnot [bool]-or -not $io.exit_available-or $io.exit_code-ne 0-or $io.process_exit_100ns-cne $p.process_exit_100ns-or [string]$io.error){throw 'Editor memory runner streams/lifetime differ'}
 foreach($name in 'stdout','stderr'){if($io.($name+'_sha256')-cnotmatch '\A[A-F0-9]{64}\z'-or $Hashes[$name]-cne $io.($name+'_sha256')){throw 'Editor memory completed stream bytes differ'}}
}
function Read-Phase8EditorMemoryRun {param([string]$Directory,[string]$Repository,[switch]$Publish,[hashtable]$SourceCertificates,[hashtable]$OriginalTools)
 $d=[IO.Path]::GetFullPath($Directory);$repo=[IO.Path]::GetFullPath($Repository)
 # Full Git object IDs are immutable. Measurement files are always read afresh.
 if($null-eq $SourceCertificates){$SourceCertificates=@{}};if($null-eq $OriginalTools){$OriginalTools=@{}}
 $c=Get-Content -LiteralPath (Join-Path $d capture.json) -Raw|ConvertFrom-Json -AsHashtable
 if($c.schema-ne 6-or $c.memory_observer_schema-isnot [long]-and $c.memory_observer_schema-isnot [int]-or $c.memory_observer_schema-ne 1-or $c.kind-cne 'native-editor'-or $c.mode-cne 'cpu-memory'-or $c.policy-cne 'optimized'-or $c.run_id-cnotmatch '\A[a-f0-9]{32}\z'){throw 'Editor memory capture version/identity differs'}
 if($c.formal-isnot [bool]-or -not $c.formal-or $c.source_dirty-isnot [bool]-or $c.source_dirty-or $c.features-cne 'native-host-profiling'-or $c.controller_commit-cnotmatch '\A[a-f0-9]{40}\z'-or $c.source_commit-cnotmatch '\A[a-f0-9]{40}\z'-or $c.variant-cnotin @('baseline','candidate')){throw 'Editor memory capture source/formal identity differs'}
 foreach($field in 'preparation','anchor_layout','refresh_reuse','first_refresh'){if($c.$field-cne $(if($field-ceq 'preparation'){'indexed'}else{'optimized'})){throw 'Editor memory production policy differs'}}
 $toolKeys=@(Get-Phase8EditorMemoryTools)
 if(Compare-Object -CaseSensitive @($toolKeys|Sort-Object) @($c.tool_sha256.Keys|Sort-Object)){throw 'Editor memory original observer membership differs'}
 foreach($key in $toolKeys){$identity=$repo+'|'+$c.controller_commit+':'+$key;if(-not $OriginalTools.ContainsKey($identity)){$OriginalTools[$identity]=Read-Phase8GitBytes $repo @('show',($c.controller_commit+':'+$key)) 'Editor memory original observer source missing'};Assert-Phase8Identity $c.tool_sha256[$key] $OriginalTools[$identity] 'Editor memory original observer bytes differ'}
 $manifest=Join-Path $d build-manifest.json
 if((Get-FileHash -LiteralPath $manifest).Hash-cne $c.build_manifest_sha256){throw 'Editor memory original build manifest hash differs'}
 $b=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json -AsHashtable
 if($b.kind-cne 'native-editor'-or $b.variant-cne $c.variant-or $b.source_commit-cne $c.source_commit-or $b.runtime_commit-cne $c.source_commit-or $b.binary_sha256-cne $c.binary_sha256-or $b.features-cne 'native-host-profiling'-or $b.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'-or $b.overlay_sha256.Count){throw 'Editor memory build/capture binding differs'}
 Assert-Phase8GrowthCopyBuildController $repo $b.controller_commit $c.controller_commit $b.runtime_commit
 $identity=$repo+'|'+$b.runtime_commit
 if(-not $SourceCertificates.ContainsKey($identity)){$SourceCertificates[$identity]=Get-Phase8StackRuntimePins $repo $b.runtime_commit};$pins=$SourceCertificates[$identity]
 if(Compare-Object -CaseSensitive @($pins.Keys|Sort-Object) @($b.source_sha256.Keys|Sort-Object)){throw 'Editor memory runtime source membership differs'}
 foreach($key in $pins.Keys){if($pins[$key]-cne $b.source_sha256[$key]){throw 'Editor memory runtime source bytes differ'}}
 $null=Get-Phase8EditorMemoryArtifact ([IO.File]::ReadAllLines((Join-Path $d native-editor-cargo.jsonl))) $b
 $m=Get-Content -LiteralPath (Join-Path $d metadata.json) -Raw|ConvertFrom-Json -AsHashtable
 foreach($field in 'schema','memory_observer_schema','run_id','source_commit','binary_sha256','fixture','role','samples','warmups','first_refresh','refresh_reuse','anchor_layout','preparation','action'){if([string]$c.$field-cne [string]$m.$field){throw 'Editor memory metadata/capture differs'}}
 $p=Get-Content -LiteralPath (Join-Path $d process.json) -Raw|ConvertFrom-Json -AsHashtable
 $io=Get-Content -LiteralPath (Join-Path $d runner.json) -Raw|ConvertFrom-Json -AsHashtable
 $hashes=@{};foreach($name in 'stdout','stderr'){$hashes[$name]=(Get-FileHash -LiteralPath (Join-Path $d ($name+'.log'))).Hash}
 Assert-Phase8EditorMemoryRunner $io $m $p $hashes
 if($Publish){$cpu=Invoke-Phase8EditorCpuReplay $d $repo -Publish}else{$cpu=Invoke-Phase8EditorCpuReplay $d $repo -VerifyExisting}
 if($cpu.verification.viewport-cne '960|680|4607182418800017408'){throw 'Editor memory fixed viewport/scale differs'}
 $native=@(Import-Csv -LiteralPath (Join-Path $d native.csv));$frames=@(Import-Csv -LiteralPath (Join-Path $d frames.csv))
 $memory=@(Read-Phase8EditorMemoryText ([IO.File]::ReadAllText((Join-Path $d memory.csv))) $m $native $frames $p)
 $samples=@($cpu.intervals|Where-Object {$_.kind-ceq 'sample'-and $_.parent-ceq '0'-and $_.stage-ceq 'edit_total'})
 $startup=@($cpu.intervals|Where-Object {$_.kind-ceq 'startup'-and $_.parent-ceq '0'})
 if($samples.Count-ne $m.samples-or $startup.Count-ne 1){throw 'Editor memory sample/startup intervals differ'}
 $end=@($memory|Where-Object {$_.kind-ceq 'sample'-and $_.point-ceq 'end'});$startupEnd=@($memory|Where-Object {$_.kind-ceq 'startup'-and $_.point-ceq 'end'})
 [pscustomobject][ordered]@{run_id=$c.run_id;variant=$c.variant;kind='native-editor';mode='cpu-memory';fixture=$c.fixture;route=$c.action;role=$c.role;iterations=$c.samples;warmups=$c.warmups;pid=$m.pid;process_creation_100ns=$m.process_creation_100ns;process_exit_100ns=$p.process_exit_100ns;source_digest=$m.source_digest;ui_cpu_ns=(Get-Phase8EditorMemoryMedian $samples.ui_cpu_ns);process_ns=(Get-Phase8EditorMemoryMedian $samples.process_cpu_ns);work_wall_ns=(Get-Phase8EditorMemoryMedian $samples.wall_ns);startup_ui_cpu_ns=[decimal]$startup[0].ui_cpu_ns;startup_process_ns=[decimal]$startup[0].process_cpu_ns;startup_wall_ns=[decimal]$startup[0].wall_ns;lifetime_ui_cpu_ns=100D*[decimal]$p.ui_cpu_100ns;lifetime_process_ns=100D*[decimal]$p.process_cpu_100ns;collector_elapsed_ns=[decimal]$p.elapsed_ms*1000000;observed_peak_working_set_bytes=[decimal]$p.observed_peak_working_set_bytes;sample_end_working_set_bytes=(Get-Phase8EditorMemoryMedian $end.working_set_bytes);sample_end_private_bytes=(Get-Phase8EditorMemoryMedian $end.private_bytes);startup_end_working_set_bytes=$startupEnd[0].working_set_bytes;startup_end_private_bytes=$startupEnd[0].private_bytes;memory=$memory;cpu=$cpu}
}
