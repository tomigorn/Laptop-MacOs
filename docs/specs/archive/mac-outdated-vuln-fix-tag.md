# mac-outdated: tag vulnerabilities by released fix

## Goal
Each `brew vulnerabilities` row says whether a fixed version has been released, so you can tell at a glance whether you can act on it or only wait. The check takes no longer than it does today. Built in 1.11.0.

## Done-list
- [x] `check_vulns` runs `brew vulns --json` and `brew vulns --fix-available --json` in parallel. Verify: test (both calls in the call log), then a real run takes about as long as before (around 30 s, not 60 s).
- [x] Tag per package, from the count of its findings that the `--fix-available` result lists:
  - none: `ffmpeg 9.1: 4 unknown · no fix released yet`
  - some: `libx 1.0: 2 high, 1 medium · 1 has a fix released` (`N have a fix released` for more than one)
  - all: `libx 1.0: 1 high · fix released`
  Verify: test with fixtures for all three cases.
- [x] If only the `--fix-available` call fails, the rows show without a tag, and the details line adds `· fix status unknown`. Verify: test.
- [x] Everything else stays as is: progress `N notes`, the details line, not counted as outdated, exit code 0, `could not check` when the main call fails. Verify: existing tests pass.
- [x] Both modes: plain check and the `--install` step. Verify: test, then the owner runs `mac-outdated` (no admin needed).
- [x] Docs: `software-updates/software-updates.md` (vulnerabilities row/example). Verify: read through.
- [x] Version 1.11.0, tag `mac-outdated-1.11.0`; `mac-outdated --version` shows it. Verify: real command.

## Untouched
- The severity counts and their order, the row sorting, the patched-by-formula filter.
- Other sources, the summary, `By hand` (notes still don't go there).

## Decisions
- 2026-12-10: a fix counts as released by brew's own logic (`--fix-available`), not by guessing from `fixed_versions`. The JSON lacks the OSV range types brew uses.
- 2026-12-10: the second call runs in parallel because it costs about 30 s by itself (measured 29.6 s and 32.6 s).
- 2026-12-10: wording as in the done-list, with a count for the mixed case. A released fix that brew has packaged already shows under `brew` as outdated, so the tag gives no extra hint.
