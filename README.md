# Home Lab Health Monitor (v0.2)

A read-only PowerShell monitoring utility for the documented Windows home lab. Its purpose is to collect a sanitized point-in-time snapshot without changing services, Docker workloads, schedules, firewall settings or backup jobs.

**Status: Development preview — 37/37 synthetic assertions passed in Windows GitHub Actions.** Source parsing and synthetic fixtures passed on December 22, 2026 ([successful workflow run](https://github.com/Lpaulinoportfolio/homelab-health-monitor/actions/runs/51170578515)). Live collection on the target Windows host remains blocked by its signing gate; no current JSON snapshot exists. See [the validation record](TEST-RECORD.md) for the evidence and limitations.

## What it reports

- CPU load estimate from Windows processor metadata; memory usage based on OS-visible memory.
- Fixed logical disk capacity, anonymous volume identifiers and proposed free-space levels.
- Docker container state and health-status counts (no container names, images, ports or environment variables).
- Counts of reported network adapters and those up (not connectivity or throughput tests).
- Optional selected Windows services and scheduled task last-result metadata; IDs correspond to argument order, not names.
- Optional single backup artifact's modification age and nonempty status; not restore integrity.

Schema 1.1 separates memory and CPU status under `host.memory` and `host.cpu`. Missing values are unknown; incomplete CPU samples and invalid disk rows are reported as partial coverage, and empty or wholly invalid disk results are unknown. Storage levels are initial design defaults: warning below 20% free and critical below 10% free. These are configurable in source, not claims about appropriate thresholds for every workload. Anonymous volume order is based on drive-letter ordering at collection time; do not treat it as a stable storage identifier across hardware changes.

The script intentionally distinguishes unknown or unavailable queries from healthy results. It does not test application reachability, media playback, remote routing, restoration or security.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7 on Windows with Windows management cmdlets available.
- Docker CLI and the local Windows Docker Engine named pipe accessible if Docker metrics are desired. The monitor explicitly targets that local pipe, not the selected remote Docker context. If this host uses a different named pipe, the query may return unknown until the local endpoint is verified. A failed or timed-out CLI query yields unknown, not zero containers. Only the short-lived CLI query started by the monitor may be terminated at timeout.
- No administrator elevation required by design; denied queries appear as unknown.
- No packages or network access required by the monitor itself.

## First local test

1. Extract the ZIP into a new folder on the Windows server.
2. Review the script and module before executing. Do not disable execution policy or bypass organizational security controls.
3. Open PowerShell in the extracted folder.
4. Check that all three source files parse without running the monitor:

```powershell
$files = 'Get-HomeLabHealth.ps1','HealthMonitor.psm1','tests/Test-HealthMonitor.ps1'
foreach ($file in $files) {
    $tokens = $null
    $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $PWD $file), [ref]$tokens, [ref]$errors
    ) | Out-Null
    if ($errors.Count -gt 0) { $errors; throw "Parse failed: $file" }
}
```

5. **Signing gate.** The target host requires signatures on downloaded scripts/modules. Ask an authorized publisher already trusted on that host to review and sign all three executable files: `HealthMonitor.psm1`, `Get-HomeLabHealth.ps1`, and `tests/Test-HealthMonitor.ps1`. Verify each Authenticode signature and confirm the signer is the approved, already-trusted publisher. Do not change execution policy, remove zone information, install trust anchors, or bypass the gate. If no approved signer is available, stop; no live collection is authorized. Use the PowerShell Core session whose effective policy allows trusted signed scripts; Windows PowerShell reported Restricted and isn't the chosen runtime.

6. Only after the signing gate is satisfied, run the synthetic unit checks (expected 37 assertions):

```powershell
.\tests\Test-HealthMonitor.ps1
```

7. Only if every synthetic assertion passes, run the baseline collection; by default it prints JSON only:

```powershell
.\Get-HomeLabHealth.ps1
```

To deliberately save a sanitized snapshot to a **new** file in the current directory:

```powershell
.\Get-HomeLabHealth.ps1 -OutputPath .\health-snapshot.json
```

The output file must not already exist. No other files or settings are written.

Optional additional checks: choose actual approved local service/task names and a single backup file path on the server. Keep arguments private; output uses anonymous IDs and omits the path.

```powershell
.\Get-HomeLabHealth.ps1 -ServiceNames @('ExampleService')
```

Task and backup options are available as `-TaskNames` and `-BackupFile`. Omitted selections are not checked. Use exact, unique task names; ambiguous results are unknown. Use a single **local** artifact path, not a directory, UNC path or remote share.

If execution is blocked, stop and ask the machine owner and authorized signing publisher; do not bypass the restriction. If a query is unavailable, preserve its unknown status instead of elevating privileges solely for this project.

## Portfolio evidence

After the test succeeds, record the date, PowerShell version, pass/fail count, sanitized output, observed differences from the December 22 audit, and limitations. Redact command arguments, raw error details, paths and screenshots before sharing.

This version polls once on demand. It does not schedule itself, generate a live dashboard, send alerts, or implement automated remediation. Those features are deliberately reserved for subsequent tested iterations.

## File layout

- `Get-HomeLabHealth.ps1`: entry point and optional non-overwriting JSON output.
- `HealthMonitor.psm1`: local collection and pure helper functions.
- `tests/Test-HealthMonitor.ps1`: dependency-free synthetic assertions.
- `TEST-RECORD.md`: CI evidence and target-host validation record.
