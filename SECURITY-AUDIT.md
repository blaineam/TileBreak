# Security Audit

- **Last audit:** 2026-12-09 (AI-assisted, Claude, iterative loop)
- **Audited commit:** 8a78647 (branch sec-audit-2026-12 base)
- **Result:** clean after 2 passes (fixes unbuilt; see QA list)
- **Method:** see AUDIT-PROMPT.md template (checklist + fix-until-clean loop)

## Surface
Offline single-player game plus a Tether cross-play lobby (HTTPS relay, peer messages). No custom URL schemes, no WebViews, no Keychain use, no ATS exceptions, single entitlement (Game Center). No CI workflows in repo (Xcode Cloud only).

## Findings fixed
| # | Severity | Area | Summary | Fix commit |
|---|----------|------|---------|------------|
| 1 | Medium | Multiplayer wire input | `Int(Double)` on peer-supplied JSON numbers trapped on huge values (remote crash of any lobby member); now `Int(exactly:)` | see git log |
| 2 | Low | Snapshot restore | `UInt64(negative)` for `last_match_ms` and truncating NSNumber ints in `restore(json:)` could crash on a hostile host snapshot; now range-checked | see git log |

## Accepted risks (do not re-raise)
- Relay URL (workers.dev) is a public endpoint by design, not a secret.
- Co-op guests trust the host's snapshot (host is authoritative by design; state hash verifies replays).

## Owner action required
- None blocking. Optional: add a private security contact; Tools/setup_game_center.sh interpolates env vars into an inline Python heredoc (owner-run local script only, not exploitable remotely).

## History
| Date | Commit | Passes | Result |
|------|--------|--------|--------|
| 2026-12-09 | see git log | 2 | clean, 2 fixes |
