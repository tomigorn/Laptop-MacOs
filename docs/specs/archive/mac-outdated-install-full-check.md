# mac-outdated: --install checks every source and counts as a check

## Goal
`mac-outdated --install` covers every source a plain `mac-outdated` checks, and writes the last-check stamp when nothing failed. The greeting's `software not checked for N days` stops showing after a clean `--install`.

## Done-list
- [x] `--install` runs four check-only steps after `Apps to open`, in this order: `brew taps`, `brew vulnerabilities`, `Install scripts`, `xxh remote binaries`. Each gets its own bar and result word like the other steps. Verify: test with fixtures, then a real run by the owner (✋, needs admin).
- [x] The step results reuse the plain check's wording: `up to date`, `N notes`, `N outdated`, `check failed`. Verify: test.
- [x] Their findings show in the step block in the same form as the plain check's detail section, e.g. the xxh rows and the hint `bump the pin in terminal/remote-binaries.conf, then terminal/install.sh --refresh-remote`. Verify: test.
- [x] A finding goes into `By hand` as one line, e.g. `xxh remote binaries: 3 outdated: terminal/install.sh --refresh-remote`. Notes only (vulnerabilities) don't go there. Verify: test.
- [x] A finding is not a failure: the summary stays `✓ nothing failed` and the exit code stays 0. Verify: test.
- [x] A check-only step that fails (e.g. GitHub unreachable for xxh, `brew tap` failing) shows `check failed` in red, counts as failed in the summary and makes the exit code 1. Verify: test.
- [x] The stamp `~/.local/state/mac-outdated/last-check` is written when the summary shows `✓ nothing failed`. Verify: test.
- [x] No stamp is written when any step failed, when admin ran out (`skipped (admin …)`), or after Ctrl-C. Verify: test.
- [x] Plain `mac-outdated` behaves as before, stamp rule included. Verify: existing tests still pass.
- [x] Docs: `software-updates/software-updates.md` (the `--install` steps, the stamp row in the files table, the greeting line), `--help` text, completions if they list steps. Verify: read through.
- [x] Version 1.10.0, tag `mac-outdated-1.10.0`; `mac-outdated --version` shows it. Verify: real command.

## Untouched
- The existing install steps, their order and wording.
- The plain check's output and exit codes.
- The greeting (`fish_greeting.fish`): same 7-day rule, same text.

## Decisions
- 2026-12-07: `--install` covers all sources. The four check-only ones run as extra steps at the end, not a full check before or after the installs: no source is checked twice, and the vulnerabilities reflect the state after the brew upgrade.
- 2026-12-07: the stamp is written only when nothing failed (same as the green `✓ nothing failed`). Admin expiry, a failed step, a failed check or Ctrl-C leave it alone, so the greeting keeps reminding.
