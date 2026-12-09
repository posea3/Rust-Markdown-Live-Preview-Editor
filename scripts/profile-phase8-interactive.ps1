# Observe a manually operated, disposable IME-lab process. No global input
# injection or IME settings changes, and no document or typed text is collected.
[CmdletBinding()]
param(
    [ValidateSet('mixed-100kb', 'mixed-1mb')]
    [string]$Fixture = 'mixed-100kb',
    [string]$Executable,
    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'This memory sampler is for Windows.' }
if (-not $Executable) {
    $Executable = Join-Path $PSScriptRoot 'mdedit-ime-lab.exe'
    if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        $Executable = Join-Path $PSScriptRoot '../target/release/mdedit-ime-lab.exe'
    }
}
$exe = (Resolve-Path -LiteralPath $Executable).ProviderPath
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path ([IO.Path]::GetTempPath()) ('mdedit-interactive-' + [Guid]::NewGuid().ToString('N'))
}
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $output) { throw "Report directory already exists: $output" }
New-Item -Path $output -ItemType Directory | Out-Null
$trace = Join-Path $output 'latency.csv'
$process = New-Object System.Diagnostics.Process
$process.StartInfo.FileName = $exe
$process.StartInfo.WorkingDirectory = $output
$process.StartInfo.UseShellExecute = $false
foreach ($flag in @(
    'MDEDIT_NATIVE_PIPE', 'MDEDIT_LATENCY_TRACE', 'MDEDIT_IME_TRACE',
    'MDEDIT_LIVE_PREVIEW_TRACE', 'MDEDIT_LIVE_PREVIEW_ACCEPTANCE', 'MDEDIT_TRACE_FILE',
    'MDEDIT_IMAGE_READY_DELAY_MS'
)) {
    $process.StartInfo.EnvironmentVariables.Remove($flag)
}
$process.StartInfo.EnvironmentVariables['MDEDIT_INTERACTIVE_TRACE'] = $trace
$process.StartInfo.EnvironmentVariables['MDEDIT_INTERACTIVE_FIXTURE'] = $Fixture

$start = [DateTimeOffset]::UtcNow
$peakResident = 0L
$sampledResident = 0L
$sampledPrivate = 0L
$samples = 0
$lastCpuMs = $null
try {
    if (-not $process.Start()) { throw 'The IME lab did not start.' }
    Write-Host 'Operate the fixture in the lab window, then close the window normally to finish.'
    while (-not $process.WaitForExit(200)) {
        try {
            $process.Refresh()
            if ($process.HasExited) { break }
            $resident = $process.WorkingSet64
            $reportedPeak = $process.PeakWorkingSet64
            $privateBytes = $process.PrivateMemorySize64
            $lastCpuMs = $process.TotalProcessorTime.TotalMilliseconds
        } catch [InvalidOperationException] {
            if ($process.HasExited) { break }
            throw
        }
        $samples += 1
        $peakResident = [Math]::Max($peakResident, $reportedPeak)
        $sampledResident = [Math]::Max($sampledResident, $resident)
        $sampledPrivate = [Math]::Max($sampledPrivate, $privateBytes)
    }
    $code = $process.ExitCode
} finally {
    $process.Dispose()
}
$traceWritten = (Test-Path -LiteralPath $trace -PathType Leaf) -and
    ((Get-Item -LiteralPath $trace).Length -gt 0) -and
    ((Get-Content -LiteralPath $trace -Tail 1) -match '^# complete rows=\d+$')
$report = [ordered]@{
    fixture = $Fixture
    start_utc = $start.ToString('o')
    end_utc = [DateTimeOffset]::UtcNow.ToString('o')
    binary_sha256 = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    exit_code = $code
    trace_written = $traceWritten
    cadence_ms = 200
    live_samples = $samples
    peak_working_set_from_live_api_bytes = $(if ($samples) { $peakResident } else { $null })
    max_sampled_working_set_bytes = $(if ($samples) { $sampledResident } else { $null })
    max_sampled_private_commit_bytes = $(if ($samples) { $sampledPrivate } else { $null })
    process_cpu_at_last_live_sample_ms = $lastCpuMs
}
$report | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $output 'process.json') -Encoding utf8
if ($code -ne 0 -or -not $traceWritten) {
    throw "The capture did not complete (exit $code). Inspect the output at $output"
}
Write-Host "Results: $output"
