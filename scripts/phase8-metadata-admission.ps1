#Requires -Version 7.3
function Assert-Phase8MetadataAdmissionDirectory {param([string]$Repository,[string]$Directory)
 $path=Assert-Phase8DiagnosticScratchRoot $Repository $Directory
 $own=[IO.Path]::GetFullPath((Join-Path $Repository target/phase-08-metadata-cpu))
 if(-not$path.StartsWith($own+[IO.Path]::DirectorySeparatorChar,(Get-Phase8DiagnosticScratchComparison))){throw 'Metadata admission directory escaped task root'}
 if(Test-Path -LiteralPath $path){foreach($item in Get-ChildItem -LiteralPath $path -Force){if($item.PSIsContainer-or $item.Attributes-band[IO.FileAttributes]::ReparsePoint){throw 'Metadata admission has a linked/nested child'}}}
 $path
}
function Write-Phase8MetadataAdmissionJson {param([string]$Path,$Record)
 $temp=$Path+'.tmp-'+[guid]::NewGuid().ToString('N')
 [IO.File]::WriteAllText($temp,($Record|ConvertTo-Json -Depth 5))
 [IO.File]::Move($temp,$Path,$true)
}
function Read-Phase8MetadataAdmission {param([string]$Path)
 $text=[IO.File]::ReadAllText($Path);$doc=[Text.Json.JsonDocument]::Parse($text)
 try{
  $keys=@($doc.RootElement.EnumerateObject()|ForEach-Object Name)
  $expected=@('schema','run_id','pending','process_started','pid','process_creation_100ns','process_exit_100ns','exit_available')
  if($keys.Count-ne8-or (Compare-Object -CaseSensitive @($keys|Sort-Object) @($expected|Sort-Object))){throw 'Metadata admission member/duplicate differs'}
 }finally{$doc.Dispose()}
 $r=$text|ConvertFrom-Json -AsHashtable
 if(($r.schema-isnot[int]-and$r.schema-isnot[long])-or$r.schema-ne1-or$r.run_id-cnotmatch'\A[a-f0-9]{32}\z'-or (Split-Path $Path -Leaf)-cne($r.run_id+'.json')-or$r.pending-isnot[bool]-or$r.process_started-isnot[bool]-or$r.exit_available-isnot[bool]-or($r.pid-isnot[int]-and$r.pid-isnot[long])-or$r.pid-lt0-or$r.process_creation_100ns-isnot[string]-or$r.process_exit_100ns-isnot[string]){throw 'Metadata admission identity/type differs'}
 $null=ConvertTo-Phase8EditCostNumber $r.process_creation_100ns;$null=ConvertTo-Phase8EditCostNumber $r.process_exit_100ns
 $r
}
function Get-Phase8MetadataAdmissionObservation {param([long]$Creation,[long]$ObservedCreation,[bool]$Exited,[bool]$Windows=$IsWindows)
 # Formal collection is Windows64. Cross-process Unix StartTime conversions
 # are not proof that a present PID belongs to another lifetime. Fail closed
 # there until GetProcessById itself establishes absence.
 if($Windows){if($ObservedCreation-ne$Creation){return 'pid-reused'};if($Exited){return 'observed-exit'}}
 ''
}
function Assert-Phase8MetadataAdmission {param([string]$Repository,[string]$Directory,[IO.FileStream]$CaptureLease)
 if($null-eq$CaptureLease){throw 'Metadata admission requires capture lease'};$null=Use-Phase8GrowthCopyCapture $Repository $CaptureLease
 $dir=Assert-Phase8MetadataAdmissionDirectory $Repository $Directory
 if(-not(Test-Path -LiteralPath $dir)){return}
 foreach($file in Get-ChildItem -LiteralPath $dir -File -Filter '*.json'){
  if($file.Name-cmatch'\A[a-f0-9]{32}\.json\.resolved\.json\z'){
   if(-not(Test-Path -LiteralPath $file.FullName.Substring(0,$file.FullName.Length-14))){throw 'Metadata orphaned admission resolution'};continue
  }
  $r=Read-Phase8MetadataAdmission $file.FullName;$creation=[long]$r.process_creation_100ns;$exit=[long]$r.process_exit_100ns
  if(-not$r.process_started){
   if($r.pid-ne0-or$creation-ne0-or$exit-ne0-or$r.exit_available){throw 'Metadata unlaunched admission invented lifetime'}
   if($r.pending){throw 'Metadata prior launch reservation is unresolved'};continue
  }
  if($r.pid-le0-or$creation-le0){throw 'Metadata launched admission identity is unresolved'}
  if($r.exit_available){if($r.pending-or$exit-le$creation){throw 'Metadata closed admission lifetime differs'};continue}
  if($exit-ne0){throw 'Metadata unresolved admission invented exit'}
  $resolution=$file.FullName+'.resolved.json';$hash=(Get-FileHash -LiteralPath $file.FullName).Hash
  if(Test-Path -LiteralPath $resolution){
   $proof=Get-Content -LiteralPath $resolution -Raw|ConvertFrom-Json -AsHashtable
   if($proof.schema-ne1-or$proof.run_id-cne$r.run_id-or$proof.pid-ne$r.pid-or$proof.process_creation_100ns-cne$r.process_creation_100ns-or$proof.record_sha256-cne$hash-or$proof.observation-cnotin@('pid-absent','pid-reused','observed-exit')){throw 'Metadata admission resolution identity differs'}
   if(-not$IsWindows-and$proof.observation-cne'pid-absent'){throw 'Metadata non-Windows admission requires observed PID absence'}
   if($proof.observed_creation_100ns-isnot[string]){throw 'Metadata resolution observation type differs'}
   $observed=ConvertTo-Phase8EditCostNumber $proof.observed_creation_100ns
   if(($proof.observation-ceq'pid-absent'-and$observed-ne0)-or($proof.observation-ceq'pid-reused'-and($observed-le0-or$observed-eq$creation))-or($proof.observation-ceq'observed-exit'-and$observed-ne$creation)){throw 'Metadata resolution PID/birth observation differs'}
   continue
  }
  $p=$null;$observation='';$observedCreation=0L
  try{$p=[Diagnostics.Process]::GetProcessById([int]$r.pid)}catch [ArgumentException]{$observation='pid-absent'}
  if($null-ne$p){
   try{
    $observedCreation=$p.StartTime.ToUniversalTime().ToFileTimeUtc()
    $observation=Get-Phase8MetadataAdmissionObservation $creation $observedCreation $p.HasExited
   }catch{throw ('Metadata prior process identity cannot be resolved: '+$_.Exception.Message)}finally{$p.Dispose()}
  }
  if(-not$observation){throw ('Metadata prior PID/creation remains active: '+$r.pid+'/'+$creation)}
  # Observation closes admission only. Never invent or rewrite the old exit time.
  Write-Phase8MetadataAdmissionJson $resolution ([ordered]@{schema=1;run_id=$r.run_id;pid=$r.pid;process_creation_100ns=$r.process_creation_100ns;record_sha256=$hash;observation=$observation;observed_creation_100ns=[string]$observedCreation;observed_utc=[DateTimeOffset]::UtcNow.ToString('o')})
 }
}
function New-Phase8MetadataAdmission {param([string]$Repository,[string]$Directory,[string]$RunId,[IO.FileStream]$CaptureLease)
 if($RunId-cnotmatch'\A[a-f0-9]{32}\z'){throw 'Metadata admission run ID differs'}
 Assert-Phase8MetadataAdmission $Repository $Directory $CaptureLease
 $dir=Assert-Phase8MetadataAdmissionDirectory $Repository $Directory;[IO.Directory]::CreateDirectory($dir)|Out-Null
 $path=Join-Path $dir ($RunId+'.json');if(Test-Path -LiteralPath $path){throw 'Metadata admission run already exists'}
 Write-Phase8MetadataAdmissionJson $path ([ordered]@{schema=1;run_id=$RunId;pending=$true;process_started=$false;pid=0;process_creation_100ns='0';process_exit_100ns='0';exit_available=$false})
 $path
}
function Save-Phase8MetadataAdmission {param([string]$Repository,[string]$Path,$ProcessRecord,[bool]$Pending,[IO.FileStream]$CaptureLease)
 if($null-eq$CaptureLease){throw 'Metadata admission update requires capture lease'};$null=Use-Phase8GrowthCopyCapture $Repository $CaptureLease
 $null=Assert-Phase8MetadataAdmissionDirectory $Repository (Split-Path $Path -Parent)
 $old=Read-Phase8MetadataAdmission $Path
 if($old.run_id-cne$ProcessRecord.run_id){throw 'Metadata admission update run differs'}
 $record=[ordered]@{schema=1;run_id=$old.run_id;pending=$Pending;process_started=[bool]$ProcessRecord.process_started;pid=[int]$ProcessRecord.pid;process_creation_100ns=[string]$ProcessRecord.process_creation_100ns;process_exit_100ns=[string]$ProcessRecord.process_exit_100ns;exit_available=[bool]$ProcessRecord.exit_available}
 Write-Phase8MetadataAdmissionJson $Path $record
}
