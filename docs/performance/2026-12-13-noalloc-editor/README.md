# Windows storage and actual editor evidence

**Decision: reject E; production restored exactly to D.**
The [report](../../phase-08-noalloc-editor.md) and
[method](../../phase-08-noalloc-editor-method.md) explain the prospectively fixed
study. It retains 170 attempts / 169 valid workloads, including 17 diagnoses,
152 comparisons and 40 actual editor processes. One pre-handshake native
failure is preserved with its original error/source/closed lifetime.

All nine resource budgets and 72 primary editor bounds pass. Metadata requested
bytes fall without extra requests, but 10MB parse/constructor median paired CPU
increases +0.5068%/+0.4193%, with only 1/3 nonworse cycles each. The fixed CPU
condition fails; no speedup or overall process-memory reduction is claimed.

The sealed inventory covers **1,857 original files**. Derived tables contain
3,351 deltas, all 752 increases, 432 request-scope rows and 616 memory points.
Working/private values are point observations; private peak and GPU VRAM are
not measured. END precedes fresh-reference validation; FRAME/RESET memory is
after it and stays separate. Controls and stages remain diagnostic.

The original empty `checks/archive.log` is a staging-start snapshot, not a
successful finalization log. `checks/staging-failure.log` preserves that failed
finalization. The Decimal formatting repair and hash-equal unsealed-stage
resume changed no benchmark value or original measurement file.

```powershell
./docs/performance/2026-12-13-noalloc-editor/audit-evidence.ps1
```

Replay independently validates raw membership/hashes, original Git source and
tool identity, artifact/recipe/lock proofs, all attempt lifetimes and source/
event/tree/present/reset/mapping proofs. Old native CPU extraction runs only in
guarded owned copies; original success outputs remain unchanged. Derived tables
and the decision must exactly match recomputation. Prior eight archives and
their 9,750 original raw files remain preserved.
