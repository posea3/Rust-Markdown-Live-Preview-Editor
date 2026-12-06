#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-stack-cpu.ps1)
function Put32($bytes,$offset,$value){[BitConverter]::GetBytes([uint32]$value).CopyTo($bytes,$offset)}
$pe=[byte[]]::new(1024);$pdb=[byte[]]::new(2560)
[Text.Encoding]::ASCII.GetBytes("MZ").CopyTo($pe,0);Put32 $pe 60 128
[Text.Encoding]::ASCII.GetBytes("PE`0`0").CopyTo($pe,128);[BitConverter]::GetBytes([uint16]1).CopyTo($pe,134);[BitConverter]::GetBytes([uint16]240).CopyTo($pe,148);[BitConverter]::GetBytes([uint16]0x20b).CopyTo($pe,152)
Put32 $pe 312 4096;Put32 $pe 316 28;Put32 $pe 404 4096;Put32 $pe 408 512;Put32 $pe 412 512
Put32 $pe 524 2;Put32 $pe 528 32;Put32 $pe 536 600
[Text.Encoding]::ASCII.GetBytes('RSDS').CopyTo($pe,600);$guid=[guid]'01234567-89ab-cdef-0123-456789abcdef';$guid.ToByteArray().CopyTo($pe,604);Put32 $pe 620 1
[Text.Encoding]::ASCII.GetBytes("Microsoft C/C++ MSF 7.00`r`n$([char]26)DS`0`0`0").CopyTo($pdb,0)
Put32 $pdb 32 512;Put32 $pdb 40 5;Put32 $pdb 44 16;Put32 $pdb 52 2;Put32 $pdb 1024 3
Put32 $pdb 1536 2;Put32 $pdb 1540 0;Put32 $pdb 1544 28;Put32 $pdb 1548 4
Put32 $pdb 2056 1;$guid.ToByteArray().CopyTo($pdb,2060)
$r=Get-Phase8StackPdbIdentity $pe $pdb;if($r-cne '0123456789ABCDEF0123456789ABCDEF-1'){throw 'PDB identity differs'};$cases=1
foreach($fault in 'age','guid','signature','directory'){$bad=[byte[]]$pdb.Clone();switch($fault){age{Put32 $bad 2056 2}guid{$bad[2060]=0}signature{$bad[0]=0}directory{Put32 $bad 1548 99}};$failed=$false;try{Get-Phase8StackPdbIdentity $pe $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw "Accepted $fault"};$cases++}
"PASS: $cases PE/PDB identity cases"
