function Assert-Phase8LatencyRuntime {
 param([version]$PowerShellVersion=$PSVersionTable.PSVersion,[bool]$TarReaderAvailable=($null-ne ('System.Formats.Tar.TarReader'-as [type])))
 if($PowerShellVersion-lt [version]'7.3'){throw 'Phase8 archive audit requires PowerShell 7.3 or later (.NET 7+).'}
 if(-not $TarReaderAvailable){throw 'Phase8 archive audit requires TarReader from .NET 7 or later.'}
}
Assert-Phase8LatencyRuntime
. (Join-Path $PSScriptRoot 'phase8-evidence-identities.ps1')
function Get-Phase8LatencyToolFiles {
 @('scripts/build-phase8-parse-latency.ps1','scripts/profile-phase8-parse-latency.ps1','scripts/extract-phase8-parse-latency.ps1','scripts/phase8-parse-latency-models.ps1','scripts/phase8-parse-latency-identities.ps1','scripts/phase8-constructor-latency.ps1','scripts/tests/phase8-constructor-latency.ps1','scripts/tests/phase8-parse-latency.ps1','scripts/tests/phase8-parse-latency-models.ps1','scripts/tests/phase8-parse-latency-eol.ps1','scripts/tests/phase8-parse-latency-audit.ps1','scripts/profile-phase8.ps1','scripts/phase8-csv-records.ps1','scripts/phase8-evidence-identities.ps1','scripts/extract-phase8-allocations.ps1','docs/performance/2026-12-01-parse-latency/audit-evidence.ps1')
}
function Get-Phase8LatencyGitTree([string]$Repository,[string]$Revision){
 if($Revision-cnotmatch '^[a-f0-9]{40}$'){throw 'Invalid latency source revision'}
 $bytes=Read-Phase8GitBytes $Repository @('archive','--format=tar',$Revision) 'Historical latency source unavailable; fetch full history'
 $stream=[IO.MemoryStream]::new($bytes,$false);$reader=[System.Formats.Tar.TarReader]::new($stream,$false);$result=@{}
 try{while($null-ne ($entry=$reader.GetNextEntry())){if($null-eq $entry.DataStream){continue};$buffer=[IO.MemoryStream]::new();try{$entry.DataStream.CopyTo($buffer);$result[$entry.Name]=$buffer.ToArray()}finally{$buffer.Dispose()}}}finally{$reader.Dispose();$stream.Dispose()}
 return $result
}
function Get-Phase8LatencySyntax([string]$Current,[string]$Old,[string]$Policy){
 $hint='                SyntaxKind::Paragraph if child.kind() == SyntaxKind::DisplayMath => 1,'+"`n"
 switch -CaseSensitive ($Policy){
  old{return $Old}
  canonical{return $Current.Replace($hint,'')}
  math{return $Old.Replace('            let first_capacity = match self.kind {'+"`n",'            let first_capacity = match self.kind {'+"`n"+$hint)}
  current{return $Current}
  inline{return $Current.Replace('    pub(crate) fn push_child(',"    #[inline]`n    pub(crate) fn push_child(")}
  outline{
   $start=$Current.IndexOf('    pub(crate) fn push_child(');$last="        self.children.push(child);`n    }";$end=$Current.IndexOf($last,$start)+$last.Length
   $block=$Current.Substring($start,$end-$start);$hints=[regex]::Match($block,'(?s)            let first_capacity = match self.kind \{.*?            };').Value.Replace('child.kind()','first_child').Replace('            ','        ')
   if(-not $hints){throw 'Outline hints missing'}
   $replacement="    #[inline]`n    pub(crate) fn push_child(&mut self, child: SyntaxNode) {`n        if self.children.capacity() == 0 {`n            self.reserve_first_child(child.kind());`n        }`n        self.children.push(child);`n    }`n`n    #[inline(never)]`n    fn reserve_first_child(&mut self, first_child: SyntaxKind) {`n$hints`n        self.children.reserve_exact(first_capacity);`n    }"
   return $Current.Substring(0,$start)+$replacement+$Current.Substring($end)
  }
  default{throw 'Unknown latency syntax policy'}
 }
}
function Test-Phase8LatencySource([string]$Directory,[string]$Repository,$Environment){
 $tree=Get-Phase8LatencyGitTree $Repository $Environment.source_commit
 $namesBytes=Read-Phase8GitBytes $Repository @('ls-tree','-r','--name-only',$Environment.source_commit,'--','Cargo.toml','crates/mdedit-core','crates/mdedit-markdown','vendor/pulldown-cmark','examples/ime-lab/examples/phase8_profile.rs','examples/ime-lab/Cargo.toml','crates/mdedit-live') 'Source inventory unavailable'
 $names=@(([Text.Encoding]::UTF8.GetString($namesBytes)-split '\r?\n')|Where-Object {$_-and $_-cne 'crates/mdedit-markdown/src/syntax.rs'-and $_-notmatch '(^|/)(tests|fixtures)/|\.md$|\.lock$|^vendor/pulldown-cmark/(benches|examples)/'})
 if((Compare-Object @($names|Sort-Object) @($Environment.source_sha256.Keys|Sort-Object))){throw 'Latency source inventory differs'}
 foreach($name in $names){Assert-Phase8Identity $Environment.source_sha256[$name] $tree[$name] "Latency source pin differs: $name"}
 Assert-Phase8Identity $Environment.recipe_sha256 $tree['scripts/build-phase8-parse-latency.ps1'] 'Latency recipe source differs'
 $lock=[IO.File]::ReadAllBytes((Join-Path $Directory 'Cargo.lock.snapshot'));if((Get-FileHash (Join-Path $Directory 'Cargo.lock.snapshot')).Hash-cne $Environment.lock_sha256){throw 'Latency lock differs'}
 if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($tree['docs/performance/2026-12-01-parse-latency/Cargo.lock.snapshot']))-cne $Environment.lock_sha256){throw 'Historical latency lock differs'}
 $oldBytes=Read-Phase8GitBytes $Repository @('cat-file','blob',($Environment.reference_syntax_commit+':crates/mdedit-markdown/src/syntax.rs')) 'Reference syntax unavailable'
 $utf8=[Text.UTF8Encoding]::new($false,$true);$current=$utf8.GetString($tree['crates/mdedit-markdown/src/syntax.rs']).Replace("`r`n","`n");$old=$utf8.GetString($oldBytes).Replace("`r`n","`n")
 foreach($policy in @('old','canonical','math','current')){$identity=$Environment.policies[$policy];if($identity.source_path-cne $Environment.source_path){throw 'Counterfactual source path differs'};Assert-Phase8Identity $identity.syntax_sha256 ($utf8.GetBytes((Get-Phase8LatencySyntax $current $old $policy))) 'Counterfactual syntax differs'}
 [pscustomobject]@{tree=$tree;current=$current;old=$old;source_pins=$names.Count+6}
}
