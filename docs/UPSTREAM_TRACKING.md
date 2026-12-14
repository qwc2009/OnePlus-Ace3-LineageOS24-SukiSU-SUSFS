# SukiSU-Nova Upstream Tracking

This design keeps the approved kernel baseline immutable while allowing
subsequent upstream updates to be tested without silently changing the
production dependency.

## Refs and baseline

- Production kernel integration remains pinned to
  `builtin-new` commit `5a3ec4145059ed2c4f22c70a16a28a616e104c33`.
- Poll the official `builtin` branch on a weekly schedule. Manual dispatch can
  inspect either `builtin` or `builtin-new` to capture the pinned integration
  line's current CI evidence as well. Record the full branch SHA, commit
  metadata, and matching Actions runs/check-runs.
- A missing or unsuccessful upstream CI result is recorded as such; it must
  never be represented as a successful upstream validation.

The initial production and tracking refs are stored in
[`locks/sukisu.json`](../locks/sukisu.json). The scheduled
`.github/workflows/sukisu-upstream-watch.yml` runs weekly and can also be
started manually for either official branch. When it sees a different SHA, it
creates `upstream/sukisu-<branch>-<12-char-sha>` and a draft PR containing the candidate
lock/report. It verifies the candidate branch changes only
`locks/sukisu-candidate.json` and that the formal `locks/sukisu.json` stays
unchanged. The production pin is not modified and the draft candidate PR cannot
auto-promote. Each run also uploads the upstream commit, workflow-run, and
check-run evidence.

## Candidate isolation and validation

1. When a monitored branch advances, create a repository branch named
   `upstream/sukisu-<branch>-<12-char-sha>` and write a candidate lock/report
   there. Do not edit the production lock.
2. Build the candidate in that isolated branch using the exact candidate SHA
   and the currently pinned LineageOS kernel, device-tree, and module sources.
   The build must not use a floating branch ref after candidate creation.
3. Require passing checks for builtin integration (`CONFIG_KSU=y`, no LKM),
   manager signature and interface compatibility, clean application and
   compilation of the exact SUSFS patch, the final `.config`, DTB/DTBO outputs,
   kernel image, and all required external modules.
4. Preserve full logs, source/patch/compiler SHAs, `.config`, image digests, and
   test results as candidate artifacts. Any missing proof fails closed and
   leaves the production pin unchanged.
5. Only after candidate validation succeeds, open a separate promotion PR that
   changes the production lock and records the prior pin in version history.
   Promotion is reviewable and never flashes a device.

## Rollback

Keep every promoted lock change in Git history and retain an immutable
per-version source/build report. Roll back by reverting the promotion commit or
restoring the previous lock revision, then rebuild from that exact lock. Never
overwrite candidate evidence or move a tag to simulate rollback.

## Current limitation

The current repository does not yet have the verified SUSFS SHA or exact Clang
prebuilt SHA required to execute the candidate build gate. The audit is
recorded in [SOURCE_AUDIT.md](SOURCE_AUDIT.md). The dependency verifier checks
the fixed commit objects, not whether the current upstream branch heads equal
those lock SHAs. Until the missing dependencies are resolved and a formal build
executor is reviewed and enabled, candidate branches are evidence records only
and must not be promoted.
