#Requires -Version 7.3
param([string]$ScratchRoot='target/phase-08-edit-source-costs')
$ErrorActionPreference='Stop'
if(-not $IsWindows){Write-Output 'SKIP Windows process runner framing regression';return}
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root=Join-Path $repo ($ScratchRoot+'/framing-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root|Out-Null
# Synthetic transport worker replays already validated wire fields. It never
# executes editor work and AllowDirty excludes its output from formal evidence.
Copy-Item -LiteralPath (Join-Path $repo docs/performance/2026-12-04-edit-source-cpu/control-10kb-baseline/stdout.log) -Destination (Join-Path $root template.log)
@'
use std::{io::{self, BufRead, Write}, time::{Duration, Instant}};
fn main() {
 let args:Vec<String>=std::env::args().collect();
 let run=args.windows(2).find(|w| w[0]=="--run-id").unwrap()[1].clone();
 let mut output=io::stdout().lock();let mut input=io::stdin().lock();
 for original in include_str!("template.log").lines() {
  let mut p:Vec<String>=original.split(',').map(str::to_owned).collect();p[2]=run.clone();
  if p[0]=="HELLO" {p[3]=std::process::id().to_string();}
  let line=p.join(",");
  if p[0]=="DONE" && !cfg!(terminated) {write!(output,"{line}").unwrap();output.flush().unwrap();continue;}
  writeln!(output,"{line}").unwrap();output.flush().unwrap();
  if p[0]=="BEGIN" || p[0]=="END" {
   let mut ack=String::new();input.read_line(&mut ack).unwrap();
   if p[0]=="BEGIN" && (p[5]=="control_busy" || p[5]=="edit_total") {
    let duration=if p[5]=="control_busy" {150}else{20};let start=Instant::now();
    while start.elapsed()<Duration::from_millis(duration) {std::hint::black_box(start.elapsed());}
   }
  }
 }
}
'@|Set-Content -LiteralPath (Join-Path $root worker.rs)
foreach($mode in @('terminated','unterminated')){
 $binary=Join-Path $root ($mode+'.exe');$argsList=@((Join-Path $root worker.rs),'--edition=2024','-o',$binary)
 if($mode-ceq 'terminated'){$argsList+= @('--cfg','terminated')}
 & rustc @argsList *> (Join-Path $root ($mode+'-build.log'));if($LASTEXITCODE){throw 'Framing worker compilation failed'}
 $log=Join-Path $root ($mode+'.log')
 & (Get-Command pwsh).Source -NoProfile -File (Join-Path $repo scripts/profile-phase8-edit-costs.ps1) -Binary $binary -Directory (Join-Path $root $mode) -Fixture mixed-10kb -Role total -Policy baseline -Measurement cpu -Samples 3 -Warmups 1 -AllowDirty *> $log
 if($mode-ceq 'terminated'){
  if($LASTEXITCODE-ne 0){throw ('Terminated synthetic worker failed: '+(Get-Content $log -Raw))}
 }elseif($LASTEXITCODE-eq 0-or (Get-Content $log -Raw)-notlike '*unterminated*'){throw 'Runner accepted or misclassified an unterminated final DONE'}
}
Write-Output 'PASS: 2 actual Windows process runner framing cases'
# The expected failing native child leaves LASTEXITCODE=1 when this script is
# invoked directly by GitHub's pwsh wrapper. Return the test verdict explicitly.
exit 0
