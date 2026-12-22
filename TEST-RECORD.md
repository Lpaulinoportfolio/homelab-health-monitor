# Test record — revised v0.2, pending

## Historical result: v0.1 (December 22, 2026, 15:53 EST)

| Check | Reported result |
| --- | --- |
| Environment | Windows, PowerShell Core 7.7.0 |
| AST parser | PASS: zero errors across all three PowerShell files |
| Synthetic assertion execution | BLOCKED before first assertion: 0 passed, 0 failed, 14 unexecuted |
| Live collection | Not run; no JSON produced |
| Reported cause | RemoteSigned effective policy, downloaded files unsigned with Internet zone metadata |
| Operational changes | None reported |

No monitor correctness or current server health can be inferred from this refusal.

## v0.2 test gate

| Field | Result |
| --- | --- |
| Parser checks | Pending |
| Approved publisher and signature validity, all 3 files | Pending |
| Synthetic unit assertions (37) | Not run |
| Read-only server snapshot | Not run |
| Comparison with December 22 audit | Pending |
| JSON privacy review | Pending |
| Failures / unknown observations | Pending |
| Changes to operational infrastructure | None intended; verify after testing |

The effective policy and existing trust are to remain unchanged. No unblocking, no privilege elevation, and no changing trust stores. Stop if an approved already-trusted publisher is unavailable.
