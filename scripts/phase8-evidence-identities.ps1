# Shared by the Slice08 audit. Read Git blobs without PowerShell's native
# stdout text conversion; checkout CRLF must not invalidate capture identities.
function Get-Phase8IdentityHashes([byte[]]$Bytes){
 $utf8=[Text.UTF8Encoding]::new($false,$true)
 $canonical=$utf8.GetString($Bytes).Replace("`r`n","`n")
 foreach($text in @($canonical,$canonical.Replace("`n","`r`n"))){
  $sha=[Security.Cryptography.SHA256]::Create()
  try{[BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($text))).Replace('-','')}finally{$sha.Dispose()}
 }
}
function Read-Phase8GitBytes([string]$Repository,[string[]]$Arguments,[string]$Failure){
 $info=[Diagnostics.ProcessStartInfo]::new()
 $info.FileName=(Get-Command git -CommandType Application|Select-Object -First 1).Source
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true
 $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 foreach($argument in (@('-C',$Repository)+$Arguments)){$info.ArgumentList.Add($argument)}
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 $buffer=[IO.MemoryStream]::new()
 try{
  if(-not $process.Start()){throw $Failure}
  $process.StandardOutput.BaseStream.CopyTo($buffer)
  $errorText=$process.StandardError.ReadToEnd();$process.WaitForExit()
  if($process.ExitCode-ne 0){throw ($Failure+'; '+$errorText.Trim())}
  return ,($buffer.ToArray())
 }finally{$buffer.Dispose();$process.Dispose()}
}
function Assert-Phase8Identity($Pin,[byte[]]$Bytes,[string]$Failure){
 if($null-eq $Pin-or [string]$Pin-notmatch '^[a-fA-F0-9]{64}$'-or ([string]$Pin).ToUpperInvariant()-cnotin @(Get-Phase8IdentityHashes $Bytes)){throw $Failure}
}
function Test-Phase8EvidenceIdentities([string]$Directory,[string]$Repository,$Environment){
 $sourceFiles=@(
  'Cargo.lock','examples/ime-lab/examples/phase8_profile.rs',
  'crates/mdedit-markdown/examples/support/phase8_fixture.rs','scripts/profile-phase8.ps1',
  'scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1',
  'scripts/phase8-csv-records.ps1','crates/mdedit-core/src/document.rs',
  'vendor/pulldown-cmark/src/firstpass.rs','vendor/pulldown-cmark/src/tree.rs',
  'vendor/pulldown-cmark/src/parse.rs','vendor/pulldown-cmark/src/mdedit_allocations.rs',
  'crates/mdedit-markdown/src/pulldown/allocation.rs'
 )
 $tools=@(
  'scripts/extract-phase8-init-allocations.ps1','scripts/tests/phase8-init-allocation-extraction.ps1',
  'scripts/tests/phase8-init-allocation-audit.ps1',
  'docs/performance/2026-11-29-parser-init-allocations/audit-evidence.ps1',
  'scripts/phase8-csv-records.ps1','scripts/phase8-evidence-identities.ps1',
  'scripts/tests/phase8-init-allocation-eol.ps1','scripts/extract-phase8-allocations.ps1'
 )
 $sourceCount=0;$toolCount=0
 if(@($Environment.variants.Keys).Count-ne 2-or (Compare-Object @($Environment.variants.Keys|Sort-Object) @('after','before'))){throw 'Captured source identity differs: variant inventory'}
 foreach($variant in @('before','after')){
  $identity=$Environment.variants[$variant];$revision=[string]$identity.source_commit
  if($revision-cnotmatch '^[a-f0-9]{40}$'){throw 'Captured source identity differs: revision'}
  $null=Read-Phase8GitBytes $Repository @('cat-file','-e',($revision+'^{commit}')) ("Historical source commit unavailable: $revision; fetch full history (CI fetch-depth:0)")
  if(@($identity.source_sha256.Keys).Count-ne $sourceFiles.Count-or (Compare-Object @($identity.source_sha256.Keys|Sort-Object) @($sourceFiles|Sort-Object))){throw 'Captured source identity differs: file inventory'}
  foreach($file in $sourceFiles){
   # Root lock is intentionally untracked; its exact snapshot is committed
   # at both measured revisions. No package version may silently change.
   $blob=if($file-eq 'Cargo.lock'){'docs/performance/2026-11-29-parser-init-allocations/Cargo.lock.snapshot'}else{$file}
   $bytes=Read-Phase8GitBytes $Repository @('cat-file','blob',($revision+':'+$blob)) ("Historical source blob unavailable: $revision/$blob")
   Assert-Phase8Identity $identity.source_sha256[$file] $bytes ("Captured source identity differs: $variant/$file")
   $sourceCount++
  }
 }
 $validation=Get-Content (Join-Path $Directory 'validation.json') -Raw|ConvertFrom-Json -AsHashtable
 if(@($validation.tool_sha256.Keys).Count-ne $tools.Count-or (Compare-Object @($validation.tool_sha256.Keys|Sort-Object) @($tools|Sort-Object))){throw 'Validation tool identity differs: file inventory'}
 foreach($file in $tools){
  $path=Join-Path $Repository $file
  if(-not (Test-Path -LiteralPath $path -PathType Leaf)){throw ("Validation tool identity differs: missing $file")}
  Assert-Phase8Identity $validation.tool_sha256[$file] ([IO.File]::ReadAllBytes($path)) ("Validation tool identity differs: $file")
  $toolCount++
 }
 [pscustomobject]@{sources=$sourceCount;tools=$toolCount}
}
