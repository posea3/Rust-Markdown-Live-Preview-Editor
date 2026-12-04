function Get-Phase8NativeSchedule {
 param([ValidateSet(1,2)][int]$Protocol=1)
 foreach($row in @(@('control-10kb-total','mixed-10kb','total',0),@('control-10kb-stages','mixed-10kb','stages',1),@('control-100kb-stages','mixed-100kb','stages',0),@('control-100kb-total','mixed-100kb','total',1))){[pscustomobject]@{cohort=$row[0];fixture=$row[1];role=$row[2];samples=3;warmups=1;block=-1;position=$row[3]}}
 $orders=@(@('total','stages'),@('stages','total'),@('stages','total'),@('total','stages'))
 if($Protocol-eq 1){for($b=0;$b-lt 4;$b++){for($p=0;$p-lt 2;$p++){$role=$orders[$b][$p];[pscustomobject]@{cohort="native-$b-$role";fixture='mixed-1mb';role=$role;samples=3;warmups=1;block=$b;position=$p}}}}
 for($b=0;$b-lt 2;$b++){for($p=0;$p-lt 2;$p++){$role=$orders[$b][$p];[pscustomobject]@{cohort="confirm-$b-$role";fixture='mixed-1mb';role=$role;samples=1;warmups=0;block=$b;position=$p}}}
}
function Get-Phase8NativeRawFiles {
 param([ValidateSet(1,2)][int]$Protocol=1)
 @('capture.json','metadata.json','process.json','native.csv','frames.csv','stderr.log','stdout.log','.native-profile-run')
 if($Protocol-eq 2){@('contexts.csv','build-manifest.json')}
}
function Get-Phase8NativeToolFiles {
 param([ValidateSet(1,2)][int]$Protocol=1)
 @('scripts/build-phase8-native.ps1','scripts/profile-phase8-native.ps1','scripts/phase8-native-models.ps1','scripts/phase8-native-models.cs','scripts/phase8-native-observer.cs','scripts/extract-phase8-native.ps1','scripts/phase8-native-evidence.ps1','scripts/tests/phase8-native.ps1','scripts/tests/phase8-native-smoke.ps1','scripts/tests/phase8-native-audit.ps1','scripts/phase8-parse-latency-identities.ps1','scripts/phase8-evidence-identities.ps1','docs/performance/2026-12-02-native-cpu-wait/audit-evidence.ps1')
 @('scripts/phase8-native-provenance.ps1','scripts/tests/phase8-native-provenance.ps1','docs/performance/2026-12-02-native-cpu-wait/legacy-extract.ps1')
 if($Protocol-eq 2){@('docs/performance/2026-12-02-native-cpu-wait-v2/audit-evidence.ps1','scripts/tests/phase8-native-v2-audit.ps1')}
}
