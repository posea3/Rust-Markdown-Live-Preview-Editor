if($null-eq ('Phase8NativeFixture'-as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'phase8-native-models.cs')}
function Get-Phase8NativeFixture([string]$Name){[Phase8NativeFixture]::Get($Name)}
