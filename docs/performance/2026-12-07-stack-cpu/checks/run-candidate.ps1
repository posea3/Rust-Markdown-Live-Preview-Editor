$ErrorActionPreference='Stop';$own=Join-Path (Get-Location).ProviderPath target/phase-08-stack-cpu-costs
function Run-Cargo([string]$Name,[string[]]$ArgumentList){
 & cargo @ArgumentList *> (Join-Path $own ($Name+'.log'))
 if($LASTEXITCODE){throw "$Name failed; log retained"};"PASS: $Name"
}
@{schema=1;captured_utc=[DateTimeOffset]::UtcNow.ToString('o');os=[Runtime.InteropServices.RuntimeInformation]::OSDescription;framework=[Runtime.InteropServices.RuntimeInformation]::FrameworkDescription;architecture=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString();processors=[Environment]::ProcessorCount;cpu=@(Get-CimInstance Win32_Processor|Select-Object Name,NumberOfCores,NumberOfLogicalProcessors);rustc=@(& rustc -Vv);cargo=@(& cargo -Vv);rustflags=$env:RUSTFLAGS;encoded_rustflags=$env:CARGO_ENCODED_RUSTFLAGS;profile_overrides=@(Get-ChildItem Env:|Where-Object Name -Like CARGO_PROFILE_RELEASE_*|Select-Object Name,Value)}|ConvertTo-Json -Depth 6|Set-Content (Join-Path $own environment.json)
Run-Cargo workspace-test @('test','--offline','--locked','--workspace','--all-targets')
Run-Cargo markdown-all-test @('test','--offline','--locked','-p','mdedit-markdown','--all-targets','--all-features')
Run-Cargo vendor-growth-test @('test','--offline','--locked','--manifest-path','vendor/pulldown-cmark/Cargo.toml','--no-default-features','--features','mdedit-copy-profiling,mdedit-allocation-profiling,mdedit-storage-profiling','--lib')
Run-Cargo workspace-clippy @('clippy','--offline','--locked','--workspace','--all-targets','--','-D','warnings')
Run-Cargo markdown-all-clippy @('clippy','--offline','--locked','-p','mdedit-markdown','--all-targets','--all-features','--','-D','warnings')
foreach($test in 'phase8-stack-cpu','phase8-stack-pdb','phase8-stack-build','phase8-stack-acceptance','phase8-stack-candidate','phase8-diagnostic-case','phase8-diagnostic-scratch'){& (Join-Path (Get-Location).ProviderPath ('scripts/tests/'+$test+'.ps1'))}
git diff --check;if($LASTEXITCODE){throw 'Diff check failed'}
git add -- vendor/pulldown-cmark/src/tree.rs scripts/phase8-stack-cpu.ps1 scripts/build-phase8-stack-cpu.ps1 scripts/profile-phase8-stack-cpu.ps1 scripts/capture-phase8-stack-cpu.ps1 scripts/capture-phase8-stack-allocation.ps1 scripts/tests/phase8-stack-candidate.ps1 docs/phase-08-stack-cpu-costs.md docs/superpowers/plans/2026-12-06-stack-cpu-costs.md
git -c user.name=posea3 -c user.email=170906506+posea3@users.noreply.github.com commit --quiet -m 'Outline rare parser tree reservation for measured CPU experiment'
if($LASTEXITCODE){throw 'Candidate commit failed'};$candidate=(git rev-parse HEAD).Trim();$candidate|Set-Content (Join-Path $own candidate-commit.txt)
Add-Content (Join-Path $own progress.md) ('Candidate frozen '+$candidate+' after full workspace/markdown/vendor tests and Clippy GREEN; fixed CPU24/allocation18 schedules precede measurements.')
& ./scripts/build-phase8-stack-cpu.ps1 -Directory (Join-Path $own candidate-builds) -Variants pr42,candidate -CandidateCommit $candidate -Kinds parse-cpu,parse-allocation *> (Join-Path $own candidate-builds.log)
& ./scripts/capture-phase8-stack-cpu.ps1 -BuildDirectory (Join-Path $own candidate-builds) -Directory (Join-Path $own candidate-cpu) -CandidateCommit $candidate *> (Join-Path $own candidate-cpu.log)
& ./scripts/capture-phase8-stack-allocation.ps1 -BuildDirectory (Join-Path $own candidate-builds) -Directory (Join-Path $own candidate-allocation) -CandidateCommit $candidate *> (Join-Path $own candidate-allocation.log)
'Completed frozen candidate experiment'
