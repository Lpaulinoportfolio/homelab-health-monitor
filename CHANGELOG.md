# Changelog

## v0.2 — revised, unsigned development preview

- Reject missing or invalid memory measurements before converting them to numeric values. A real zero-free measurement remains valid.
- Separate CPU and memory collection/status. Differentiate CPU query failure from missing/invalid load samples; mark mixed coverage partial.
- Preserve counts of returned, valid and invalid disk rows. Mark mixed rows partial and empty/all-invalid responses unknown.
- Clarify Docker parser behavior and reject a recognized state without separator/status.
- Retain the original 14 test assertions and add 23 edge-case assertions (37 total).
- Document the required trusted-publisher signing gate and preserve v0.1's reported blocked test record.
- **Validation:** All 37 synthetic assertions and the source parser checks passed in [Windows GitHub Actions, run #1](https://github.com/Lpaulinoportfolio/homelab-health-monitor/actions/runs/51170578515) on December 22, 2026.

Schema changes: 1.0 → 1.1; CPU/memory values now live under separate host objects. No dashboard or other client has been released against the earlier schema.

Target-host signature validation, local synthetic tests and live collection remain pending. See [TEST-RECORD.md](TEST-RECORD.md).
