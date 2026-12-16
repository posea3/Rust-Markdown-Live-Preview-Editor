# Phase 8 CI and archived evidence

The **CI** workflow is the normal product gate. It runs on pull requests and
on pushes to `main`, `feature/**`, and `codex/**`. It keeps the Windows, macOS,
and Ubuntu test jobs and all Cargo checks, including Rust profiling-feature
regressions. It does not run repository PowerShell scripts.

**Phase 8 evidence** preserves the full audit suite, including the original
script arguments, platform conditions, and archive assertions. It runs
automatically when a change touches the evidence workflow, .gitattributes,
scripts/, docs/performance/, or docs/phase-08*.md on the same push
branches or in a pull request. To audit another revision, open
**Actions → Phase 8 evidence → Run workflow** and choose the branch or tag
after the workflow has been added to the default branch.

Cargo build, test, and the editor runtime do not require the archived tools.
Keep the PowerShell scripts and historical evidence at their original paths:
some evidence checks record those paths and content hashes. A green evidence
run validates the archive and its verification tools; it is not a new native
latency benchmark.
