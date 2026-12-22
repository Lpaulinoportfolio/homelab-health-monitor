Set-StrictMode -Version Latest

function Get-StorageLevel {
    param([double]$FreePercent)
    if ($FreePercent -lt 10) { return 'critical' }
    if ($FreePercent -lt 20) { return 'warning' }
    return 'ok'
}

function Convert-DockerLines {
    param([AllowEmptyCollection()][string[]]$Lines = @())
    $r = [ordered]@{
        total = 0; running = 0; exited = 0; other = 0
        healthy = 0; unhealthy = 0; starting = 0; no_health_status = 0
    }
    foreach ($line in $Lines) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $parts = $line -split '\|', 2
        # Reject malformed output rather than making up a container state.
        if ($parts.Count -ne 2 -or $parts[0] -notmatch '^(created|restarting|running|removing|paused|exited|dead)$' -or [string]::IsNullOrWhiteSpace($parts[1])) {
            throw 'Unexpected Docker listing format.'
        }
        $r.total++
        switch ($parts[0]) {
            'running' {
                $r.running++
                if ($parts[1] -match '\(healthy\)') { $r.healthy++ }
                elseif ($parts[1] -match '\(unhealthy\)') { $r.unhealthy++ }
                elseif ($parts[1] -match '\(health: starting\)') { $r.starting++ }
                else { $r.no_health_status++ }
            }
            'exited' { $r.exited++ }
            default { $r.other++ }
        }
    }
    [pscustomobject]$r
}


function Convert-MemoryObservation {
    param([AllowNull()]$TotalKiB, [AllowNull()]$FreeKiB)
    $unknown = [ordered]@{ status = 'unknown'; reason = 'memory_values_missing'; total_memory_gib = $null; memory_used_percent = $null }
    if ($null -eq $TotalKiB -or $null -eq $FreeKiB -or
        ($TotalKiB -is [string] -and [string]::IsNullOrWhiteSpace($TotalKiB)) -or
        ($FreeKiB -is [string] -and [string]::IsNullOrWhiteSpace($FreeKiB))) {
        return [pscustomobject]$unknown
    }
    try {
        $total = [double]$TotalKiB
        $free = [double]$FreeKiB
        if ([double]::IsNaN($total) -or [double]::IsInfinity($total) -or
            [double]::IsNaN($free) -or [double]::IsInfinity($free) -or
            $total -le 0 -or $free -lt 0 -or $free -gt $total) { throw 'Invalid memory range.' }
        [pscustomobject]@{
            status = 'observed'; reason = $null
            total_memory_gib = [math]::Round($total / 1MB, 2)
            memory_used_percent = [math]::Round(100 * ($total - $free) / $total, 1)
        }
    } catch {
        $unknown.reason = 'memory_values_invalid'
        [pscustomobject]$unknown
    }
}

function Convert-CpuObservation {
    param([AllowNull()][AllowEmptyCollection()][object[]]$Samples = @(), [bool]$QuerySucceeded = $true)
    if (-not $QuerySucceeded) {
        return [pscustomobject]@{ status = 'unknown'; reason = 'cpu_query_failed'; cpu_load_percent = $null; sample_count = 0; valid_samples = 0 }
    }
    $values = @()
    foreach ($raw in $Samples) {
        if ($null -eq $raw -or ($raw -is [string] -and [string]::IsNullOrWhiteSpace($raw))) { continue }
        try {
            $value = [double]$raw
            if (-not [double]::IsNaN($value) -and -not [double]::IsInfinity($value) -and $value -ge 0 -and $value -le 100) {
                $values += $value
            }
        } catch {}
    }
    $count = if ($null -eq $Samples) { 0 } else { $Samples.Count }
    if ($values.Count -eq 0) {
        return [pscustomobject]@{ status = 'unknown'; reason = 'cpu_load_samples_missing_or_invalid'; cpu_load_percent = $null; sample_count = $count; valid_samples = 0 }
    }
    $status = if ($values.Count -eq $count) { 'observed' } else { 'partial' }
    $reason = if ($status -eq 'partial') { 'cpu_load_samples_missing_or_invalid' } else { $null }
    [pscustomobject]@{
        status = $status; reason = $reason
        cpu_load_percent = [math]::Round(($values | Measure-Object -Average).Average, 1)
        sample_count = $count; valid_samples = $values.Count
    }
}

function Convert-StorageObservations {
    param([AllowNull()][AllowEmptyCollection()][object[]]$Volumes = @())
    $rows = @()
    $count = if ($null -eq $Volumes) { 0 } else { $Volumes.Count }
    for ($i = 0; $i -lt $count; $i++) {
        $v = $Volumes[$i]
        if ($null -eq $v) { continue }
        $sizeProperty = $v.PSObject.Properties['Size']
        $freeProperty = $v.PSObject.Properties['FreeSpace']
        if ($null -eq $sizeProperty -or $null -eq $freeProperty) { continue }
        $rawSize = $sizeProperty.Value
        $rawFree = $freeProperty.Value
        if ($null -eq $rawSize -or $null -eq $rawFree -or
            ($rawSize -is [string] -and [string]::IsNullOrWhiteSpace($rawSize)) -or
            ($rawFree -is [string] -and [string]::IsNullOrWhiteSpace($rawFree))) { continue }
        try {
            $size = [double]$rawSize
            $free = [double]$rawFree
            if ([double]::IsNaN($size) -or [double]::IsInfinity($size) -or
                [double]::IsNaN($free) -or [double]::IsInfinity($free) -or
                $size -le 0 -or $free -lt 0 -or $free -gt $size) { continue }
            $pct = 100 * $free / $size
            $rows += [pscustomobject]@{
                volume = ('volume-{0:d2}' -f ($i + 1)); size_gb = [math]::Round($size / 1e9, 2)
                free_gb = [math]::Round($free / 1e9, 2); free_percent = [math]::Round($pct, 1)
                level = Get-StorageLevel -FreePercent $pct
            }
        } catch { continue }
    }
    $invalid = $count - $rows.Count
    $status = if ($rows.Count -eq 0) { 'unknown' } elseif ($invalid -gt 0) { 'partial' } else { 'observed' }
    $reason = if ($count -eq 0) { 'no_fixed_disk_rows' } elseif ($invalid -gt 0) { 'invalid_disk_rows' } else { $null }
    [pscustomobject]@{
        status = $status; reason = $reason; scope = 'fixed_logical_disks'
        rows_returned = $count; valid_rows = $rows.Count; invalid_rows = $invalid
        volumes = $rows
    }
}

function Invoke-DockerStatus {
    param([int]$TimeoutSeconds = 12)
    $process = $null
    try {
        $cmd = Get-Command docker -CommandType Application -ErrorAction Stop | Select-Object -First 1
        $info = New-Object System.Diagnostics.ProcessStartInfo
        $info.FileName = $cmd.Source
        # Explicit local Windows named pipe; never use a remote Docker context.
        $info.Arguments = '--host npipe:////./pipe/docker_engine ps --all --format "{{.State}}|{{.Status}}"'
        $info.UseShellExecute = $false
        [void]$info.EnvironmentVariables.Remove('DOCKER_CONTEXT')
        [void]$info.EnvironmentVariables.Remove('DOCKER_HOST')
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $info
        if (-not $process.Start()) { throw 'Docker CLI failed to start.' }
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            # Terminate only the CLI query this script started, never Docker services.
            try { $process.Kill() } catch {}
            return [pscustomobject]@{ status = 'unknown'; reason = 'docker_query_timeout'; counts = $null }
        }
        if ($process.ExitCode -ne 0) {
            return [pscustomobject]@{ status = 'unknown'; reason = 'docker_cli_failed'; counts = $null }
        }
        $summary = Convert-DockerLines -Lines ($outTask.GetAwaiter().GetResult() -split '\r?\n')
        return [pscustomobject]@{ status = 'observed'; reason = $null; counts = $summary }
    } catch {
        # Never emit raw stderr, command paths, container names, images, or ports.
        return [pscustomobject]@{ status = 'unknown'; reason = 'docker_query_unavailable_or_unexpected'; counts = $null }
    } finally {
        if ($null -ne $process) { $process.Dispose() }
    }
}

function Get-HomeLabSnapshot {
    param(
        [string[]]$ServiceNames = @(),
        [string[]]$TaskNames = @(),
        [string]$BackupFile = ''
    )
    $snapshot = [ordered]@{
        schema_version = '1.1'
        collected_utc = [DateTime]::UtcNow.ToString('o')
        source = 'read_only_local_snapshot'
        host = $null; storage = $null; docker = $null; network = $null
        services = @(); scheduled_tasks = @(); backup_artifact = $null
    }
    # Independent local CIM queries: memory success cannot conceal CPU failure.
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 10 -ErrorAction Stop
        $memory = Convert-MemoryObservation -TotalKiB $os.TotalVisibleMemorySize -FreeKiB $os.FreePhysicalMemory
    } catch {
        $memory = [pscustomobject]@{ status = 'unknown'; reason = 'memory_query_failed'; total_memory_gib = $null; memory_used_percent = $null }
    }
    try {
        $processors = @(Get-CimInstance -ClassName Win32_Processor -OperationTimeoutSec 10 -ErrorAction Stop)
        # Preserve null samples for coverage reporting; avoid premature numeric casts.
        $loads = New-Object 'System.Collections.Generic.List[object]'
        foreach ($processor in $processors) {
            $value = $null
            if ($null -ne $processor) {
                $property = $processor.PSObject.Properties['LoadPercentage']
                if ($null -ne $property) { $value = $property.Value }
            }
            [void]$loads.Add($value)
        }
        $cpu = Convert-CpuObservation -Samples ($loads.ToArray())
    } catch {
        $cpu = Convert-CpuObservation -QuerySucceeded $false
    }
    $hostStatus = if ($memory.status -eq 'observed' -and $cpu.status -eq 'observed') { 'observed' }
        elseif ($memory.status -eq 'unknown' -and $cpu.status -eq 'unknown') { 'unknown' }
        else { 'partial' }
    $snapshot.host = [pscustomobject]@{ status = $hostStatus; memory = $memory; cpu = $cpu }
    try {
        $volumes = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType = 3' -OperationTimeoutSec 10 -ErrorAction Stop |
            Sort-Object DeviceID)
        # Keep all returned rows so invalid/missing values are reflected in coverage.
        $snapshot.storage = Convert-StorageObservations -Volumes $volumes
    } catch {
        $snapshot.storage = [pscustomobject]@{
            status = 'unknown'; reason = 'storage_query_unavailable'; scope = 'fixed_logical_disks'
            rows_returned = $null; valid_rows = $null; invalid_rows = $null; volumes = @()
        }
    }
    $snapshot.docker = Invoke-DockerStatus
    try {
        $adapters = @(Get-NetAdapter -ErrorAction Stop)
        $snapshot.network = [pscustomobject]@{
            status = 'observed'; adapters_reported = $adapters.Count
            up = @($adapters | Where-Object Status -eq 'Up').Count
            other = @($adapters | Where-Object Status -ne 'Up').Count
        }
    } catch {
        $snapshot.network = [pscustomobject]@{ status = 'unknown'; reason = 'adapter_query_unavailable' }
    }
    for ($i = 0; $i -lt $ServiceNames.Count; $i++) {
        $id = 'service-{0:d2}' -f ($i + 1)
        try {
            $match = @(Get-Service -Name $ServiceNames[$i] -ErrorAction Stop | Where-Object Name -eq $ServiceNames[$i])
            if ($match.Count -ne 1) { throw 'Service not uniquely identified.' }
 $snapshot.services += [pscustomobject]@{ id = $id; state = [string]$match[0].Status }
 } catch {
 $snapshot.services += [pscustomobject]@{ id = $id; state = 'unknown' }
        }
    }
    for ($i = 0; $i -lt $TaskNames.Count; $i++) {
 $id = 'task-{0:d2}' -f ($i + 1)
        try {
            $match = @(Get-ScheduledTask -TaskName $TaskNames[$i] -ErrorAction Stop | Where-Object TaskName -eq $TaskNames[$i])
            if ($match.Count -ne 1) { throw 'Task not uniquely identified.' }
 $taskInfo = Get-ScheduledTaskInfo -InputObject $match[0] -ErrorAction Stop
            $last = $taskInfo.LastRunTime
            if ($null -eq $last -or $last.Year -lt 2000 -or $last -gt (Get-Date)) {
 $snapshot.scheduled_tasks += [pscustomobject]@{ id = $id; status = 'unknown'; reason = 'no_valid_last_run' }
 } else {
                $snapshot.scheduled_tasks += [pscustomobject]@{
 id = $id; status = 'observed'; result_code = [long]$taskInfo.LastTaskResult
 last_run_age_hours = [math]::Round(((Get-Date) - $last).TotalHours, 1)
                }
            }
 } catch {
 $snapshot.scheduled_tasks += [pscustomobject]@{ id = $id; status = 'unknown'; reason = 'task_query_unavailable_or_ambiguous' }
        }
    }
    if ([string]::IsNullOrWhiteSpace($BackupFile)) {
 $snapshot.backup_artifact = [pscustomobject]@{ status = 'not_requested' }
 } else {
        try {
            $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupFile)
            # Refuse UNC, provider and mapped-network drive paths.
            if ($fullPath -notmatch '^[A-Za-z]:\\') { throw 'Not a local drive path.' }
 $drive = $fullPath.Substring(0, 2)
 $localDisk = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID = '$drive' AND (DriveType = 2 OR DriveType = 3)" -OperationTimeoutSec 10 -ErrorAction Stop)
            if ($localDisk.Count -ne 1) { throw 'Drive is not confirmed local.' }
            $item = Get-Item -LiteralPath $fullPath -ErrorAction Stop
            if ($item.PSIsContainer -or $item -isnot [System.IO.FileInfo]) { throw 'Not a file.' }
            $age = ([DateTime]::UtcNow - $item.LastWriteTimeUtc).TotalDays
            if ($age -lt 0) { throw 'Future modification timestamp.' }
            $snapshot.backup_artifact = [pscustomobject]@{
 status = 'observed'; nonempty = ($item.Length -gt 0)
 modification_age_days = [math]::Round($age, 2)
 limitation = 'Modification metadata only; backup success and restore integrity unverified.'
            }
 } catch {
 $snapshot.backup_artifact = [pscustomobject]@{ status = 'unknown'; reason = 'artifact_metadata_unavailable' }
        }
    }
    [pscustomobject]$snapshot
}

Export-ModuleMember -Function Get-HomeLabSnapshot, Get-StorageLevel, Convert-DockerLines, Convert-MemoryObservation, Convert-CpuObservation, Convert-StorageObservations
