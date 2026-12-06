$ErrorActionPreference='Stop';$own='target/phase-08-parser-copy-text-costs'
foreach($variant in 'baseline','candidate'){
 $frozen=Join-Path $own ('frozen-ordinary-v3-'+$variant)
 foreach($fixture in 'mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense'){
  & ./scripts/profile-phase8-parser-copy-kernels.ps1 -Binary (Join-Path $frozen cpu.exe) -BuildManifest (Join-Path $frozen cpu-build.json) -Directory (Join-Path $own ('ordinary-'+$variant+'-'+$fixture)) -Fixture $fixture -Route parse -Policy $(if($variant-ceq 'baseline'){'baseline'}else{'optimized'}) -Iterations 16
 }
}
'Completed ordinary12 parser CPU processes'
