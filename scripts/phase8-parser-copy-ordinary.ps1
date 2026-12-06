#Requires -Version 7.3
function Assert-Phase8ParserCopyOrdinaryBuild {
 param($Build,[string]$Repository)
 if($Build.schema-ne 1-or $Build.kernel_kind-cne 'ordinary-parse'-or $Build.mode-cne 'cpu'-or $Build.features-cne ''-or $Build.source_commit-cnotin @('b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3','990c6d87f217169762f51a061abe4400a8ee3942')-or $Build.harness_commit-cnotmatch '^[a-f0-9]{40}$'-or $Build.recipe_path-cne 'scripts/build-phase8-parser-copy-ordinary.ps1'-or $Build.lock_sha256-cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87'){throw 'Parser copy ordinary build identity differs'}
 Assert-Phase8ParserStorageSources $Build $Repository
 $files=@('crates/mdedit-markdown/examples/parser_cpu_profile.rs','scripts/build-phase8-parser-copy-ordinary.ps1','scripts/phase8-parser-copy-ordinary.ps1','scripts/phase8-parser-copy-kernels.ps1','scripts/profile-phase8-parser-copy-kernels.ps1')
 if(Compare-Object -CaseSensitive @($Build.harness_sha256.Keys|Sort-Object) @($files|Sort-Object)){throw 'Parser copy ordinary harness membership differs'}
 foreach($file in $files){$data=Read-Phase8GitBytes $Repository @('show',($Build.harness_commit+':'+$file)) 'Parser copy ordinary harness unavailable';$sha=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data));if($sha-cne $Build.harness_sha256[$file]){throw 'Parser copy ordinary harness source differs'}}
 if($Build.recipe_sha256-cne $Build.harness_sha256[$Build.recipe_path]){throw 'Parser copy ordinary recipe differs'}
}
