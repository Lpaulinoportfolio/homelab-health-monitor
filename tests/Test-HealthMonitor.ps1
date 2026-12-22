#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'HealthMonitor.psm1') -Force
function Assert-Equal($actual, $expected, [string]$label) {
    if ($actual -ne $expected) { throw "FAIL: $label (expected $expected; got $actual)" }
    Write-Host "PASS: $label"
}
# Synthetic fixtures: no live Docker engine or Windows management queries needed.
$fixture = @(
    'running|Up 2 hours (healthy)', 'running|Up 3 hours (unhealthy)',
    'running|Up 2 minutes (health: starting)', 'running|Up 5 minutes',
    'exited|Exited (0) 2 days ago', 'created|Created'
)
$r = Convert-DockerLines -Lines $fixture
Assert-Equal $r.total 6 'container total'
Assert-Equal $r.running 4 'running count'
Assert-Equal $r.healthy 1 'healthy count'
Assert-Equal $r.unhealthy 1 'unhealthy count'
Assert-Equal $r.starting 1 'starting count'
Assert-Equal $r.no_health_status 1 'no health status count'
Assert-Equal $r.exited 1 'exited count'
Assert-Equal $r.other 1 'other state count'
Assert-Equal ((Convert-DockerLines -Lines @()).total) 0 'empty listing'
$rejected = $false
try { Convert-DockerLines -Lines @('invalid|unexpected') | Out-Null } catch { $rejected = $true }
Assert-Equal $rejected $true 'malformed listing rejected'
Assert-Equal (Get-StorageLevel 9.9) 'critical' 'below 10 percent'
Assert-Equal (Get-StorageLevel 10) 'warning' '10 percent boundary'
Assert-Equal (Get-StorageLevel 19.9) 'warning' 'below 20 percent'
Assert-Equal (Get-StorageLevel 20) 'ok' '20 percent boundary'
$rejected = $false
try { Convert-DockerLines -Lines @('running') | Out-Null } catch { $rejected = $true }
Assert-Equal $rejected $true 'recognized state without separator rejected'
$rejected = $false
try { Convert-DockerLines -Lines @('running|') | Out-Null } catch { $rejected = $true }
Assert-Equal $rejected $true 'recognized state without status rejected'

$m = Convert-MemoryObservation -TotalKiB 1048576 -FreeKiB $null
Assert-Equal $m.status 'unknown' 'null free memory is unknown'
Assert-Equal $m.memory_used_percent $null 'null free memory does not imply full usage'
Assert-Equal ((Convert-MemoryObservation -TotalKiB $null -FreeKiB 0).status) 'unknown' 'null total memory is unknown'
Assert-Equal ((Convert-MemoryObservation -TotalKiB 1048576 -FreeKiB 0).memory_used_percent) 100 'genuine zero free memory'
Assert-Equal ((Convert-MemoryObservation -TotalKiB 1048576 -FreeKiB 524288).memory_used_percent) 50 'valid memory use'
Assert-Equal ((Convert-MemoryObservation -TotalKiB 100 -FreeKiB 101).reason) 'memory_values_invalid' 'impossible memory range'

$c = Convert-CpuObservation -QuerySucceeded $false
Assert-Equal $c.reason 'cpu_query_failed' 'CPU query failure distinguished'
Assert-Equal $c.cpu_load_percent $null 'CPU query failure never reported as zero'
$c = Convert-CpuObservation -Samples @($null)
Assert-Equal $c.reason 'cpu_load_samples_missing_or_invalid' 'missing CPU sample distinguished'
$c = Convert-CpuObservation -Samples @(0, 50)
Assert-Equal $c.cpu_load_percent 25 'zero CPU sample is included in mean'
$c = Convert-CpuObservation -Samples @(50, $null, 101)
Assert-Equal $c.status 'partial' 'incomplete CPU coverage'
Assert-Equal $c.valid_samples 1 'valid CPU sample count'
Assert-Equal $c.sample_count 3 'total CPU sample count'

$valid = [pscustomobject]@{ Size = 1000000000; FreeSpace = 150000000 }
$invalid = [pscustomobject]@{ Size = 1000000000; FreeSpace = $null }
$d = Convert-StorageObservations -Volumes @($valid, $invalid)
Assert-Equal $d.status 'partial' 'mixed disk rows flagged'
Assert-Equal $d.rows_returned 2 'disk rows returned'
Assert-Equal $d.valid_rows 1 'valid disk rows counted'
Assert-Equal $d.invalid_rows 1 'invalid disk rows counted'
Assert-Equal $d.volumes[0].level 'warning' 'valid disk threshold retained'
Assert-Equal ((Convert-StorageObservations -Volumes @()).reason) 'no_fixed_disk_rows' 'empty disk listing distinguished'
Assert-Equal ((Convert-StorageObservations -Volumes @($invalid)).status) 'unknown' 'all invalid disks unknown'
Assert-Equal ((Convert-StorageObservations -Volumes @($valid)).status) 'observed' 'complete valid disk coverage'

Write-Host 'All 37 synthetic assertions passed.'
