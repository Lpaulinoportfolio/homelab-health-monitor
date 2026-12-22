# Changelog

## v0.2 — revised, unsigned draft

- Reject missing or invalid memory measurements before converting them to numeric values. A real zero-free measurement remains valid.
- Separate CPU and memory collection/status. Differentiate CPU query failure from missing/invalid load samples; mark mixed coverage partial.
- Preserve counts of returned, valid and invalid disk rows. Mark mixed rows partial and empty/all-invalid responses unknown.
- Clarify Docker parser behavior and reject a recognized state without separator/status.
- Retain the original 14 test assertions and add 23 edge-case assertions (37 total).
- Document the required trusted-publisher signing gate and preserve v0.1's reported blocked test record.

Schema changes: 1.0 → 1.1; CPU/memory values now live under separate host objects. No dashboard or other client has been released against the earlier schema.

No v0.2 runtime tests, signatures or live collection have been completed.
