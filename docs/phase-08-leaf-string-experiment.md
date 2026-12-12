# Prospective owned metadata inlining experiment

Instrumentation baseline Dca87b2e13c956f327f7ac1007f2785cba0e013e1 supplies21
completed diagnoses before candidate selection:6 native control/labelled,9
allocator fixtures and6 dedicated String/metadata CPU routes. No failure,retry or
exclusion occurs. All6 native profiles have zero unresolved application weight.

The post-call String boundary is visible: metadata-dense Borrowed String has
0.1614942s of0.5902363 tagged residence (27.36%), versus0.2694603s leaf metadata.
Mixed1MB Boxed movement has0.0020327s;10MB has zero observed sampled weight.
The latter is not zero CPU. All9 fixtures have zero Inlined leaf inputs, so
synthetic ownership tests do not imply Inlined performance coverage.

Direct baseline kernel CPU per leaf is14.1613/14.1603ns for mixed1MB/10MB Boxed
conversion, versus106.2097/113.2824ns for metadata construction. Metadata-dense
Borrowed conversion is58.59375ns and metadata109.375ns. Kernels include loop and
output-store costs, have different fixed batches and do not establish an exact
exclusive CPU decomposition of a complete build. CPU timer quantization and
single-process variation remain; repeated comparison is needed.

ONE candidate, chosen after diagnosis: expose the existing owned metadata
classification/boxing body and CommonMetadata classifier to callers through
inlining across the pinned16 codegen units, using a private owned-storage
helper. This allows constant metadata variants to fold classification and avoid
temporary/call overhead. Retain the native with_metadata label boundary. No
public ownership/layout, allocation count, child Vec representation, String
conversion, canonical empty/scalar value or getter behavior changes. CPU may
already be optimized or code size may regress; the fixed gate decides.

Freeze BEFORE candidate code:194 comparison captures in order:48 feature-free
ordinary CPU,14 controls,36 resource profiles,18 requests,72 direct CPU and6
native. Direct CPU uses3 ABBA cycles per3fixtures x2routes; String1024/128/16
and metadata512/64/8. Ordinary parse16/constructor32,warmup1; native16/1/8.
Together with21 diagnoses there are215 intended valid runs. Preserve every
additional actual failed/rejected/retried/excluded occurrence and exact lifetime.

Acceptance remains >=3% median paired ordinary parse CPU reduction at BOTH mixed
sizes and>=2/3 favorable cycles, constructor median nonregression and>=2/3 wins,
and all9 independent semantic/source/request/retained/storage budgets
nonincreasing. Direct kernels,native and scopes are diagnostic and never
override the complete-parse gate. Keep every metric and positive delta. No
pooling,second candidate or threshold change. Restore rejected runtime and
candidate-only test exactly to D, retaining E in Git.
