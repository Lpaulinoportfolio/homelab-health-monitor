#Requires -Version 5.1
[CmdletBinding()]
param(
    [string[]]$ServiceNames = @(),
    [string[]]$TaskNames = @(),
    [string]$BackupFile = '',
    [string]$OutputPath = ''
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'HealthMonitor.psm1') -Force
$snapshot = Get-HomeLabSnapshot -ServiceNames $ServiceNames -TaskNames $TaskNames -BackupFile $BackupFile
$json = $snapshot | ConvertTo-Json -Depth 8
if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
    # Never overwrite a pre-existing file. The chosen output folder must exist.
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    $stream = [System.IO.File]::Open($path, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally { $stream.Dispose() }
}
$json
