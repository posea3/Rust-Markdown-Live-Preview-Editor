#Requires -Version 7.3
$ErrorActionPreference='Stop';. (Join-Path (Split-Path $PSScriptRoot -Parent) phase8-editor-memory-run.ps1)
$id='0123456789abcdef0123456789abcdef'
if((Get-Phase8EditorMemoryPipe $id)-cne ('mdedit-native-'+$id)){throw 'Unchanged producer pipe identity differs'}
foreach($bad in '',('A'*32),('a'*31),('a'*33)){$failed=$false;try{$null=Get-Phase8EditorMemoryPipe $bad}catch{$failed=$true};if(-not $failed){throw 'Accepted pipe run identity'}}
'PASS:5 unchanged producer pipe/run identities'
