# Corrected Slice 16 reservation-only refresh reuse experiment

The corrected complete experiment is captured after the final review's composition-error cache invalidation fix. Its producer and outcomes are kept separate from the [first complete experiment](../2026-12-03-refresh-reuse/README.md). No individual process is selectively replaced and no producers are pooled.

The shared canonical auditor is `../2026-12-03-refresh-reuse/audit-evidence.ps1`; pass this directory with `-Directory`. Archive-wide Git attributes preserve captured bytes across Windows and Unix checkouts. Measurement results and validation are filled after the frozen corrected producer completes the full 12-process schedule.
