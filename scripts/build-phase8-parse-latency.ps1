param([string]$Label='factorial',[string]$Directory='target/phase-08-parse-latency')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent;Set-Location $repo
$workspace=[IO.Path]::GetFullPath((Join-Path $repo $Directory));New-Item -ItemType Directory -Force $workspace|Out-Null
. scripts/phase8-evidence-identities.ps1
$src=Join-Path $workspace 'source';$bins=Join-Path $workspace 'bin';$archive='docs/performance/2026-12-01-parse-latency'
if(Test-Path $src){throw 'Fresh owned source required'}
$head=git rev-parse HEAD;$zip=Join-Path $workspace 'source.zip'
git archive --format=zip --output=$zip HEAD;if($LASTEXITCODE-ne 0){throw 'Archive failed'}
Expand-Archive -LiteralPath $zip -DestinationPath $src
Copy-Item -LiteralPath Cargo.lock -Destination (Join-Path $src 'Cargo.lock')
New-Item -ItemType Directory -Force $bins|Out-Null
$utf8=[Text.UTF8Encoding]::new($false,$true)
$current=$utf8.GetString((Read-Phase8GitBytes $repo @('cat-file','blob',($head+':crates/mdedit-markdown/src/syntax.rs')) 'Current syntax missing')).Replace("`r`n","`n")
$old=$utf8.GetString((Read-Phase8GitBytes $repo @('cat-file','blob','3c9a07168e31936a8b921dcb9b7ba63405edc9aa:crates/mdedit-markdown/src/syntax.rs') 'Old syntax missing')).Replace("`r`n","`n")
$hint='                SyntaxKind::Paragraph if child.kind() == SyntaxKind::DisplayMath => 1,'+"`n"
$policies=@{old=$old;canonical=$current.Replace($hint,'');math=$old.Replace('            let first_capacity = match self.kind {'+"`n",'            let first_capacity = match self.kind {'+"`n"+$hint);current=$current}
if($policies.canonical-ceq $current-or $policies.math-ceq $old){throw 'Counterfactual did not apply'}
$sourceFiles=@(git ls-files -- Cargo.toml crates/mdedit-core crates/mdedit-markdown vendor/pulldown-cmark examples/ime-lab/examples/phase8_profile.rs examples/ime-lab/Cargo.toml crates/mdedit-live)
$sourceFiles=@($sourceFiles|Where-Object {$_-notmatch '(^|/)(tests|fixtures)/|\.md$|\.lock$|^vendor/pulldown-cmark/(benches|examples)/'})
$common=@{};foreach($file in $sourceFiles){if($file-cne 'crates/mdedit-markdown/src/syntax.rs'){$common[$file]=(Get-FileHash -LiteralPath (Join-Path $src $file)).Hash}}
$data=@{recipe_sha256=(Get-FileHash -LiteralPath $PSCommandPath).Hash;source_commit=$head;reference_syntax_commit='3c9a07168e31936a8b921dcb9b7ba63405edc9aa';source_path=$src;source_sha256=$common;lock_sha256=(Get-FileHash Cargo.lock).Hash;rustc=(& rustc -Vv)-join "`n";os=[Environment]::OSVersion.VersionString;cpu=(Get-ItemPropertyValue -LiteralPath 'HKLM:/HARDWARE/DESCRIPTION/System/CentralProcessor/0' -Name ProcessorNameString);logical_processors=[Environment]::ProcessorCount;policies=@{};captured_utc=[DateTimeOffset]::UtcNow.ToString('o')}
foreach($policy in @('old','canonical','math','current')){
 [IO.File]::WriteAllText((Join-Path $src 'crates/mdedit-markdown/src/syntax.rs'),$policies[$policy],$utf8)
 $entry=@{source_path=$src;syntax_sha256=(Get-FileHash (Join-Path $src 'crates/mdedit-markdown/src/syntax.rs')).Hash;binaries=@{}}
 foreach($role in @('normal','stage')){
  $arguments=@('build','--offline','--locked','--release','--manifest-path',(Join-Path $src 'Cargo.toml'),'--target-dir',(Join-Path $repo 'target'),'-p','mdedit-markdown','--example','parse_latency')
  if($role-eq 'stage'){$arguments+=@('--features','streaming-parse-profiling')}
  & cargo @arguments *> (Join-Path $workspace "build-$policy-$role.log");if($LASTEXITCODE-ne 0){Get-Content (Join-Path $workspace "build-$policy-$role.log") -Tail 15;throw 'Kernel build failed'}
  $name="$policy-$role.exe";$path=Join-Path $bins $name;Copy-Item -LiteralPath target/release/examples/parse_latency.exe -Destination $path
  $entry.binaries[$role]=@{file=$name;sha256=(Get-FileHash $path).Hash};Write-Output "Frozen $policy/$role"
 }
 if($policy-in @('old','current')){
  & cargo build --offline --locked --release --manifest-path (Join-Path $src 'Cargo.toml') --target-dir (Join-Path $repo 'target') -p mdedit-ime-lab --example phase8_profile *> (Join-Path $workspace "build-$policy-pipeline.log")
  if($LASTEXITCODE-ne 0){throw 'Pipeline build failed'}
  $name="$policy-pipeline.exe";$path=Join-Path $bins $name;Copy-Item target/release/examples/phase8_profile.exe $path
  $entry.binaries.pipeline=@{file=$name;sha256=(Get-FileHash $path).Hash};Write-Output "Frozen $policy/pipeline"
 }
 $data.policies[$policy]=$entry
}
$data|ConvertTo-Json -Depth 12|Set-Content (Join-Path $archive "environment-$Label.json")
