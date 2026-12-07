# Open Dylan technical assessment and development roadmap

This independent engineering proposal assesses the compiler, runtime, libraries, and
tools as of 7 December 2026. Open Dylan has not adopted it as a project roadmap.
The findings come from source, specifications, project history, and discussions.
They have not been verified by building the compiler or running tests.

## Contents

- [1. Findings and first priority](#1-findings-and-first-priority)
- [2. Architecture and constraints](#2-architecture-and-constraints)
- [3. Findings by subsystem](#3-findings-by-subsystem)
- [4. Priorities and trade-offs](#4-priorities-and-trade-offs)
- [5. Implementation stages and backlog](#5-implementation-stages-and-backlog)
- [6. Verification criteria](#6-verification-criteria)
- [7. First task: C aggregate metadata](#7-first-task-c-aggregate-metadata)
- [8. Sources and study limitations](#8-sources-and-study-limitations)

## 1. Findings and first priority

Start with the size and alignment of C structs and unions. Issue #1845 reports
that `size-of` and `alignment-of` can return zero when no field accessor has been
used. The source suggests a cause, and the C-FFI suite already marks `bug-134` as
`expected-to-fail` for this issue. A focused fix can preserve the language syntax,
collector, and backend. Recent C-FFI changes make it a natural fit for the work
already underway. See the [proposed fix and test matrix](#7-first-task-c-aggregate-metadata).
[Issue #1845][I1845], [C-FFI tests][CT], [PR #1846][P1846], [PR #1847][P1847]

The next priorities are to verify LLVM code generation, the application binary
interface (ABI), and floating-point semantics. Then make incremental builds and
editor diagnostics reproducible, and protect existing Deft installations from
interrupted updates. Use measured costs and reproducible failures to decide
whether deeper changes to type inference, garbage collection, or compiler
parallelism are warranted.

### 1.1. Revisions reviewed

| Repository and branch | Commit reviewed | Date (UTC) |
| --- | --- | --- |
| `dylan-lang/opendylan`, `master` | [`bc8cd2de9`][REV] | 2026-11-13 |
| `dylan-lang/lsp-dylan`, `master` | [`0cb7e0f2`][LSPREV] | 2026-09-01 |
| `dylan-lang/deft`, `main` | [`fc2be901`][DEFTREV] | 2026-02-19 |

The commit links give the full SHAs verified through the GitHub branch API. Source
citations in the evidence register use those revisions. Issue, pull request (PR),
and published documentation status reflects the study date.

The latest stable release found was **2026.2**, published in July 2026. The newer
`master` revision reviewed adds LLVM gcov instrumentation. Use the release
listing to confirm what shipped. [Open Dylan commit][REV], [2026.2 release notes][REL], [Published releases][RELEASES]

### 1.2. Existing capabilities

- **LLVM toolchain.** The release script pins LLVM **22.1.8** and BDWGC **8.2.12**.
  Assess proposed upgrades against those versions. [Release script][BAT]
- **Apple Silicon.** The `aarch64-darwin` target is in the source, and support
  shipped in 2026.2. Check the extent of coverage and test for regressions.
  [2026.2 release notes][REL], [LLVM targets][TARGET]
- **Incremental compilation.** The compiler already tracks dependencies, persists
  models, and can retract them. Start with invalidation and consistency in the
  existing system. [Compiler orchestration][WORLD]
- **Optimizing frontend.** SSA conversion, constant folding, inlining, common
  subexpression elimination (CSE), and dynamic-extent analysis already exist.
  Measure the passes and explain their decisions before adding new ones. [Optimizer source][OPT]
- **Threads and synchronization.** Dylan already has OS threads, locks,
  notifications, and thread-local state. [Thread support guide][THREADS], [LLVM thread primitives][TLV]
- **Coverage and C-FFI bitfields.** LLVM gcov instrumentation and bitfield code
  generation landed in November 2026. Use them in verification. [PR #1848][P1848], [PR #1847][P1847]
- **Editor and package tools.** Improve `lsp-dylan` and Deft in their existing
  projects. [lsp-dylan README][LSPREADME], [Deft README][DEFTREADME]

### 1.3. Upstream changes and proposals

The C-FFI test suite was modernized in October 2026, ahead of the November
bitfield and coverage changes. Release 2026.2 also updated calling conventions,
dispatch, byte storage, and the thread safety of system functions. This record
supports a series of focused PRs. Resources for a multiyear overhaul remain
unconfirmed. [2026.2 release notes][REL], [PR #1846][P1846], [PR #1847][P1847], [PR #1848][P1848]

The Dylan Enhancement Proposal (DEP) index lists Single File Libraries and
Multiple Value Assignment as Draft. Type-Safe Limited Collections is also Draft
in the main table and absent from the separate table of open proposals. Use the
DEP process for changes to the language contract. Draft status leaves
implementation and delivery unconfirmed. [DEP index][DEP]

The open PRs reviewed cover the Numbers redesign (#1006), failed `inline-only`
requests (#838), and the MPS build on Windows (#1481). PR #838 records concern
about warning volume, which favors opt-in optimizer diagnostics. The material
reviewed identifies individual efforts. It establishes no shared budget, owners,
or approved delivery plan. [PR #1006][P1006], [PR #838][P838], [PR #1481][P1481]

## 2. Architecture and constraints

### 2.1. Language semantics to preserve

Dylan combines a dynamic object model, generic functions with multiple dispatch,
optional type declarations, macros, and native compilation. Types are values.
The language includes classes, singletons, unions, and limited types, and allows
programs to run without mandatory static proofs. [Dylan Reference Manual][DRM], [Compiler Hacker's Guide][HG]

Multiple inheritance and C3 linearization are part of the language contract.
DEP 3 is Final. Preserve generic dispatch and method interaction when improving
checks, representations, or tools. [DEP index][DEP]

Sealing limits where code can extend a definition. These limits let the compiler
specialize calls when it can prove that a generic function or domain is closed.
Open functions must remain extensible. [Sealing reference][SEAL]

Mandatory static typing and Rust-style ownership are outside this proposal.
Changes to observable semantics require separate discussion. Restoring an existing
contract can usually proceed as a local fix.

### 2.2. Compilation pipeline and subsystem boundaries

The main path in `ensure-library-compiled` in `world.dylan` is shown below.
DFM represents computations and values. [Compiler orchestration][WORLD]

```text
Source code and definitions
  → Evaluate, complete, and check models
  → Convert to DFM
  → Check bindings
  → Infer types
  → Optimize DFM
  → Prepare heaps and generate backend code
  → Produce object code, link, and save the database
```

By the time LLVM receives the program, DFMC has modeled Dylan objects, types,
calls, environments, and dependencies and substantially transformed the code.
Diagnose frontend defects in those stages. [Compiler orchestration][WORLD], [Typist inference][TYPE], [Optimizer source][OPT]

DOOD stores namespaces, definitions, models, code, and debug information.
`world.dylan` can retract models and recompile from scratch while interactive
contexts still refer to older models. Parallel compilation needs a way to control
access to this mutable object graph before passes can run concurrently. [Compiler orchestration][WORLD]

The LLVM backend creates one module per compilation record, supplies the target
triple and data layout, emits objects and code, and clears some temporary state.
The POSIX Jam pipeline handles LLVM `.bc` files, C backend `.c` files, and HARP
objects separately. The configured C and LLVM tools handle later build and link
steps. Test DFM to LLVM IR and LLVM IR to executable code as separate optimization
boundaries. [LLVM emission][EMIT], [POSIX Jam rules][JAM], [Release script][BAT]

### 2.3. Choosing a response

- **Implementation defect.** If lazy initialization leaves a fully defined
  aggregate with a zero size, reproduce it and fix the local metadata lifecycle.
  [Issue #1845][I1845], [Designator model][C1], [Aggregate layout initialization][C2]
- **Architectural constraint.** The compiler, persisted database, and interactive
  contexts share mutable models. Define generations, snapshots, and invalidation
  before attempting parallelism. [Compiler orchestration][WORLD]
- **Proof limit.** Optimizing an open call to a single method requires proof.
  Improve analysis and diagnostics, and preserve a correct fallback. [Sealing reference][SEAL], [Optimizer source][OPT]
- **Specification question.** New rules for limited collections, assignment, or
  visibility under concurrency belong in the DEP process, with compatibility
  addressed explicitly. [DEP index][DEP]
- **Missing measurements.** Measure GC pauses and compiler pass costs before
  choosing a performance target.

## 3. Findings by subsystem

Source observations refer to the revisions reviewed. Issue and PR reports
describe behavior the study did not reproduce. Proposed changes and verification
criteria apply to future work.

### 3.1. C-FFI layout and ABI correctness

In the designator model, size and alignment start at zero. For aggregates,
`assure-raw-type-info` creates the raw layout lazily and fills in those fields.
The `&class` machinery ties the compiler getters `^size-of` and `^alignment-of`
to compile-time evaluation. A metadata read can therefore fold before layout
runs. Issue #1845 reports zero constants when no accessor was used, and `bug-134`
cites it as an expected failure. Reproduce the failure before patching.
[Designator model][C1], [Aggregate layout initialization][C2], [Model-object macros][MODEL], [Issue #1845][I1845], [C-FFI tests][CT]

`offsets.dylan` computes size, alignment, offsets, and bitfield placement. The
default packing is 8. The size and alignment helpers fall back to 4 when a raw
value is non-integer and to 1 when the raw type is absent. Check these paths
against C before adding types or targets. The study found no verified layout
defect for ordinary structs on supported ABIs. [Layout and offsets][C4]

The aggregate specialization of `initialize-raw-type` leaves `initialized?`
and `back-end` unset, unlike the scalar path. The readiness check can therefore
repeat calculations. The performance impact is unmeasured. In addition,
`assure-raw-type-info` publishes raw type information before completing the size
calculation. An exception in a later step could expose partial state. Investigate
both paths independently of a layout algorithm rewrite. [Layout and offsets][C4], [Aggregate layout initialization][C2]

**Proposed work.** Fix the metadata lifecycle in #1845 first. Expand the C oracle
in `c-struct.c` and `c-struct-tests.dylan` to cover `sizeof`, alignment, ordinary
field offsets, arrays, nesting, packing, and bitfield round trips. Compare
bitfields through C and Dylan accessors because `offsetof` cannot address a
bitfield. Use the target C toolchain as the independent oracle. [C test helpers][CC], [C-FFI tests][CT]

The first fix excludes by-value aggregate calling ABI, new calling conventions,
changes to default packing, `long double`, union reinterpretation rules, and a
general Clang-based binding generator. Each needs its own contract and test
matrix.

### 3.2. LLVM floating-point behavior

The backend uses ordinary LLVM floating-point operations and marks their
descriptors stateless and side-effect-free. The runtime enables floating-point
traps on applicable platforms. These layers need to agree on which effects can
be observed beyond the numeric result. [LLVM floating-point primitives][FP], [Runtime floating-point exceptions][FENV]

Issue #1606 reports an exception after LLVM combined divisions. A maintainer
reported verifying a fix with `strictfp`. That report predates this review,
which did not test LLVM 22 with the candidate compiler. LLVM distinguishes
ordinary and constrained operations and cautions against mixing them within a
function without accounting for exception behavior. A flag alone leaves frontend
transformations and the full lowering path unchecked.
[Issue #1606][I1606], [Maintainer's verification report][FPCOMMENT], [LLVM floating-point reference][LLVMFP]

**Proposed work.** Specify the behavior Dylan expects for invalid operations,
division by zero, overflow, underflow, conversions, NaN, and signed zero. State
which requirements apply across platforms. Reproduce #1606 and check primitive
descriptors, constant folding, libm attributes, inlining, and LLVM lowering.
The strict path must preserve observable conditions and cleanup. Document any
less strict mode as an explicit choice.

The affected components include `llvm-primitives-float.dylan`,
`llvm-exceptions.c`, emission of function and call attributes, and numeric
tests. The proposed check is the same documented contract at different
optimization levels on x86-64 and AArch64. Require bit-for-bit libm identity
only where the contract promises it.

### 3.3. Type inference, representation, and dispatch

Typist represents unions, function values, and multiple return values. For a
callable singleton, the path reviewed often obtains the result from its
signature without analyzing its body. An unknown callable widens to a general
result type. `make` and limited collection operations get special treatment.
Identify where inference loses precision and measure the cost. [Typist inference][TYPE]

The issues reviewed report different problems. A limited integer and mutable
closure can lead to incompatible LLVM representations (#1815). Sample argument
validation in `sorted-applicable-methods` may fail outside Dylan's normal error
mechanism (#1843). The scope of exception clauses may diverge from the language
specification (#1750). Investigate representation, validation, and conformance
independently. [Issue #1815][I1815], [Issue #1843][I1843], [Issue #1750][I1750]

**Proposed work.** Test union, singleton, and limited values across closures,
multiple return values, generic dispatch, and C-FFI. Check that invalid argument
counts and types produce the specified diagnostic without an internal compiler
error or invalid memory access. Record whether each test covers a Dylan Reference
Manual (DRM) requirement, an Open Dylan extension, or backend-specific behavior.

Improve precision where the compiler has evidence such as a known method
result, branch-specific type information, a preserved range, or proof of a
sealed domain. Analysis limits and widening must leave a correct runtime
fallback. An opt-in strict mode could add diagnostics while preserving dynamic
programs by default.

### 3.4. Optimizer diagnostics and measurements

The optimizer uses a worklist and repeats passes. Its worklist processing and
reoptimization budgets are 10,000 and 50, respectively. It reports reaching a
limit through tracing and already performs inlining, CSE, dynamic-extent
analysis, and closure transformations. Measure the cost and frequency of hitting
the limits before changing them. [Optimizer source][OPT]

**Proposed work.** Add opt-in structured trace events for retained generic calls,
skipped inlining, type precision loss, boxing, and exhausted budgets. Each event
should carry a source location, pass identifier, and stable reason code.
Differentiate a transformation proved invalid from one the optimizer could not
prove valid within its budget. PR #838 covers `inline-only` diagnostics, and the
historical IDE includes dispatch visualization. Add machine-readable filters
for the CLI and LSP without enabling new warnings by default. [PR #838][P838], [Compiler Hacker's Guide][HG]

Record time and nodes processed per pass, requeue frequency, boxing and dispatch
counts in hot paths, code size, and clean and incremental build times. Start with
compiler bootstrap, the C-FFI suite, and a small program with multimethods and
collections. Choose a focused change when those measurements show a repeatable
bottleneck or missed optimization. Higher iteration caps or more aggressive
inlining can increase compile time and code size.

### 3.5. Source snapshots and build invalidation

`flat-file-source-records.dylan` uses the modification time as a unique file ID
and caches file contents. It reads the header separately and can reopen the
file. Issue #1804 describes how the check for file changes affects editing.
Removing the check would leave the risk of mixing revisions unresolved.
[Flat-file source records][SOURCE], [Issue #1804][I1804]

**Proposed work.**

- **Source snapshots.** Give each compilation generation a consistent set of
  bytes, headers, and source locations. Diagnostics, macro expansion, and LSP
  refer to that generation. After an edit, start a new generation or mark the
  result stale. Audit existing cache and read paths first.
- **Build identity.** Identify the inputs that govern reuse, including compiler
  and runtime ABI, backend, target, compilation mode, relevant flags, library
  interfaces, sources, and external headers. Compare them with what DOOD and Jam
  already track. Add missing dependencies to the fingerprints. When a fingerprint
  is incompatible, rebuild and explain why. Issue #626 gives another case to
  investigate. The extent of existing checks remains open. [Compiler orchestration][WORLD], [POSIX Jam rules][JAM], [Issue #626][I626]

Compare program behavior and diagnostics from clean and incremental builds
after changing a body, signature, macro, sealed domain, or C aggregate.
Byte-for-byte equality may be affected by debug paths and other data with no
semantic effect.

Content-addressed storage can affect the persisted model schema and build time.
Start with snapshots and invalidation tests. Change the database format only
when required, with an explicit version and a safe way to discard stale data.

### 3.6. LSP capabilities and document versions

In the revision reviewed, `initialize` advertises `workspaceSymbolProvider`,
and `workspace/symbol` returns a dummy symbol with a fixed local URI. A focused
tooling PR can withdraw the capability until it is ready or implement it using
real project bindings. Add a protocol test that rules out dummy data. [LSP handlers][LSP]

The `didSave` handler calls the build directly with linking disabled. The README
lists diagnostics, hover, and navigation. The study did not run the server to
verify its wider scheduling model. [LSP handlers][LSP], [lsp-dylan README][LSPREADME]

**Proposed work.** Adapt the existing compiler and environment API to version
diagnostics, cancel or discard stale results, coalesce save requests, and define
a project lifecycle. Diagnostics for unsaved buffers depend on
[source snapshots](#35-source-snapshots-and-build-invalidation). Resolve
completion and references through module and library bindings and generic
methods. Isolate compiler sessions before allowing concurrent projects or
workspace roots to access shared mutable models.

Check that each advertised capability works and older diagnostics cannot replace
newer results. Cover cancellation, closing and reopening documents, and two
libraries with identically named bindings. Establish a baseline on a named
workspace before setting a latency target.

### 3.7. Runtime, GC, and concurrency

The runtime integrates BDWGC with separate traced and atomic allocation paths.
The release script enables POSIX threads and parallel marking. The historical
MPS/HARP implementation is also present. [BDWGC integration][GC], [Release script][BAT], [Build instructions][BUILD]

Audit C callbacks, objects retained by foreign code, foreign threads,
finalization, and exceptions across the language boundary. The
`boehm-collector.c` excerpt reviewed does not establish the full foreign-thread
registration path. Trace entry and exit paths and force garbage collection (GC)
in tests before drawing conclusions about the no-op wrapper. [BDWGC integration][GC], [LLVM thread primitives][TLV]

For an unrecognized C compiler, `boehm-collector.c` warns and uses a non-atomic
`CONDITIONAL_UPDATE` fallback. Its use in supported builds remains unverified.
Make the atomicity requirement explicit by providing a verifiable implementation
or rejecting unsupported configurations. [BDWGC integration][GC]

**Proposed order.**

1. Document ownership, rooting, and foreign-thread contracts. Keep test objects
   alive across C and Dylan calls, including failure paths.
2. Measure the allocation rate, retained heap, and pauses using existing
   counters. Add instrumentation where required.
3. Check guarantees for locks, notifications, and thread-local state, and
   verify atomic operations on each backend. State the documented happens-before
   relationships.
4. Consider bounded tasks, cancellation, and structured concurrency at the
   library level once GC roots, blocking FFI calls, and data races are covered.
   New `async` syntax would leave these runtime constraints unresolved.

Replacing the GC would affect roots, relocation, stack maps, interior pointers,
and C-FFI. A moving or precise collector needs a measured benefit, a separate
prototype, and evidence that C interoperability is preserved.

### 3.8. Standard library contracts

Release 2026.2 changed byte storage, I/O dispatch, and system functions. Account
for those changes when using older benchmarks. The stream code reviewed includes
both wrappers and specialized implementations. [2026.2 release notes][REL], [Stream convenience operations][IO], [Wrapper streams][IOWRAP]

**Proposed work.** Test EOF and default values for `read` and `read-into!`, paths
and locators, filesystem operations, encoding errors, and resource cleanup.
Begin with the scenarios in issues #1715, #1728, and #1744 on selected platforms.
[Issue #1715][I1715], [Issue #1728][I1728], [Issue #1744][I1744]

Run shared contract tests across stream and collection implementations and record
permitted differences. For text, specify bytes, code points, and indices or
positions separately. Preserve byte strings as a valid representation. Document
ambiguities and check dependent packages before introducing compatible helpers.
Changes to the results or types of existing functions need a migration decision.

### 3.9. Transactional installation in Deft

`installed?` treats a nonempty source directory as an installation. The
`cleanup` clause in `install` updates the `current` link even after a download
error, removing the existing link first. Static analysis suggests that a partial
directory can be treated as installed and selected. The study did not verify
these failure paths with network fault injection. [Deft installation code][DEFT]

**Proposed work.** Stage the download in a temporary directory. Verify the
expected commit or content and dependency metadata. Record successful completion
before publishing the version and switching `current`. Coordinate concurrent
installations with a lock, and check rename atomicity and symbolic link behavior
on each OS.

Record the revisions actually fetched and their provenance. Verify a resolved
environment without implicit updates. The current manifest and resolver need
review before proposing a lockfile or other format. The study did not establish
which resolution guarantees Deft already provides.

After an injected failure during download, verification, publication, or
switching versions, the old version must remain accessible and the partial
installation must remain unmarked. A rerun must recover predictably. The study
observed construction of a Git command string. Shell injection remains
unverified because the study did not trace `run-application` or its inputs.

### 3.10. Platform coverage, CI, and development security

The bootstrap workflow builds the compiler and runs `make check` on Ubuntu.
The separate library workflow installs a compiler through `install-opendylan`
and tests on Ubuntu and macOS. That macOS job leaves the candidate compiler
untested. The inactive macOS bootstrap branch downloads and extracts differently
named archives. [Bootstrap workflow][BOOTCI], [Library test workflow][LIBCI]

The LLVM target list is wider than the CI matrix. RISC-V uses the C calling
convention because fastcc interacts with the PLT. The incomplete `op--teb`
affects the Windows LLVM path. The Windows build instructions refer to an older
toolchain. [LLVM targets][TARGET], [LLVM thread primitives][TLV], [Build instructions][BUILD]

**Proposed work.** Publish build, bootstrap, semantic test, FFI, and debugging
status for each `backend × target × collector × compilation mode` combination.
Distinguish target registration from verified support. Start with native LLVM
combinations that have been verified and expand CI coverage as owners and
runners become available.

Prioritize failure diagnostics and toolchain provenance. Cover library
dependency cycles, malformed definitions, recursive macro expansion, and size
and overflow errors at FFI boundaries. Issues #1831, #1832, and #1740 provide
initial cases. Compiler resource limits should stop processing with a
diagnostic. Macro termination is a separate question. [Issue #1831][I1831], [Issue #1832][I1832], [Issue #1740][I1740]

Use coverage instrumentation to locate untested branches and assert the
expected behavior. Start with sanitizers in isolated C runtime and FFI
harnesses where collector compatibility is understood. Apply resource limits to
fuzzing. Treat external code and build scripts as untrusted even when fetched
through a package manager.

## 4. Priorities and trade-offs

### 4.1. Ranked initiatives

The ranking reflects possible severity, strength of evidence, and ease of
verification. Reproducing a floating-point regression or memory corruption could
move that work above P1. The effort scale is relative. **S** is a local fix with
tests, **M** spans related components, and **L** spans subsystems. Upstream fit is
an assessment of reviewability and alignment with existing work. It carries no
delivery date or commitment.

1. **P0. C aggregate metadata readiness (#1845).** Fix incorrect sizes and
   alignments with an existing regression test. S–M, C-FFI frontend. Forcing
   layout too early could trigger a layout cycle or break valid forward
   references. Upstream fit is high because the issue is tracked and the suite
   has a regression case.
2. **P1. Semantic and ABI tests, floating-point contract, and candidate-compiler
   CI.** Catch incorrect code generation and platform regressions. M, compiler,
   backend, and runtime. An incorrect oracle or a change to observable
   floating-point behavior could invalidate the results. Upstream fit is high
   for tests and medium for semantic changes.
3. **P1. Source snapshots and verifiable invalidation.** Improve incremental
   builds and editor reliability. M–L, source records, DFMC, and DOOD. Risks
   include persisted state compatibility and unnecessary rebuilds. Upstream fit
   is medium to high with staged adoption.
4. **P1. LSP capabilities, versioned diagnostics, and project lifecycle.**
   Improve editor behavior. S for capabilities and M for lifecycle. Mixing
   model and document generations could publish stale data. Upstream fit is
   high for focused fixes.
5. **P1. Transactional Deft installation.** Preserve a working environment
   after failures. M, package tooling. Check OS-specific filesystem semantics.
   Upstream fit is high for failure-path fixes.
6. **P2. Structured optimization remarks and benchmarks.** Gather evidence
   for focused performance work. M, Typist, optimizer, and tools. Control
   warning volume and instrumentation overhead. Upstream fit is medium to
   high with opt-in reporting.
7. **P2. GC, FFI, and threading contracts and observability.** Improve callback
   and concurrent program reliability. M–L, runtime and backends. Missing roots
   and incomplete ordering guarantees are the main risks. Upstream fit is medium
   and depends on a runtime reviewer.
8. **P2. Standard library protocol tests and compatible helpers.** Reduce
   inconsistencies in I/O, filesystem, and text operations. M, libraries and
   ecosystem. Protect historical APIs. Upstream fit is high for tests and
   medium for changes.

### 4.2. Lessons from other implementations

- **Rustc** validates incremental results with dependency edges and
  fingerprints. Its query model assumes a particular state structure and
  degree of purity. Start by adapting dependency boundaries to DFMC's mutable
  persisted models and interactive contexts. [Rustc incremental compilation guide][RUST], [Compiler orchestration][WORLD]
- **Julia** governs the visibility of redefined methods through world age.
  Dylan can likewise make the rules for method extensibility explicit when
  optimizing. Any adaptation of world age would have to fit Dylan's library
  and sealing contracts and ahead-of-time compilation. [Julia methods manual][JULIA], [Sealing reference][SEAL]
- **Go** documents happens-before relationships for synchronization. Start by
  checking Dylan's OS-thread and lock guarantees. A documented memory model can
  retain the existing threading design without Go's scheduler or channels.
  [Go memory model][GO], [Thread support guide][THREADS]

Csmith generates C programs that exclude undefined and unspecified behavior
so automated comparisons are meaningful. A Dylan generator would need its own
defined subset and oracle. The LLVM and C backends share the DFMC frontend and
may reproduce the same frontend mistake. Combine backend comparisons, a C ABI
oracle, specification tests, and metamorphic tests that compare clean and
incremental builds. [Csmith paper][CSMITH], [Compiler orchestration][WORLD], [POSIX Jam rules][JAM]

### 4.3. Cross-cutting proposals

These are independent proposals. Similar ideas may exist in the project's
history.

- **ABI witness manifest.** Record sizes, alignments, offsets, calling
  convention probes, and packing from a C oracle for each verified target and
  toolchain. Use the record in release qualification and porting. The target
  ABI specification remains authoritative. Cross-compiles must use target
  layout.
- **Shared generation for sources and results.** Associate source snapshots,
  compiler diagnostics, and LSP publication with one generation token. Keep
  compiler, target, and options in the build identity. Document versioning and
  object code compatibility have different requirements.
- **Transactional boundary tests.** Check intermediate states in interrupted
  installations, aborted compilation, incomplete layout, and stale diagnostics.
  The Deft and C-FFI paths reviewed are starting points. [Deft installation code][DEFT], [Aggregate layout initialization][C2]
- **Capability verification.** Check backend, runtime, and LSP claims against
  tests of working code paths. Mark incomplete capabilities as experimental
  where appropriate. Reserve verified status for tested capabilities.

### 4.4. Projects to defer

Defer an MLIR rewrite, a custom GC, a JIT, mandatory borrow checking, a new build
system, and a new IDE. Windows LLVM x64, WebAssembly, GPU support, and fully
parallel compilation each need a user scenario, a confirmed bottleneck or
constraint, an owner, a maintainable test matrix, and a compatibility plan.
Target availability alone leaves these requirements open.

For syntax and numerics work, start with the existing DEPs, Numbers redesign,
and the trade-offs they document. [DEP index][DEP], [PR #1006][P1006]

## 5. Implementation stages and backlog

The stages depend on verification and carry no calendar commitment. With limited
review capacity, pair one cross-subsystem compiler task with independent
tooling fixes. Avoid concurrent changes to types, GC, IR, and package formats.
Each mergeable step should have a standalone benefit and be reversible.

### Stage A. Reproduce and fix aggregate metadata

Build the reviewed revision, confirm #1845, add isolated metadata-only tests,
and fix the layout lifecycle locally. The inaccurate LSP capability can be
addressed in an independent tooling PR.

**Exit criteria.** The regression passes, existing tests remain effective, and
the report records the configuration and observed results. If the failure does
not reproduce, retain `expected-to-fail` while investigating differences in the
compiler or configuration.

### Stage B. Verify semantic boundaries

Extend the C-oracle tests, reproduce the floating-point and representation
reports, and record coverage. Label CI jobs that use an installed release and
those that exercise the candidate compiler. Fix bootstrap scripts before
expanding the OS and architecture matrix.

**Exit criteria.** Every gating configuration records the compiler SHA, backend,
target, and collector. Boundary tests yield reproducible pass or fail results.
Each known failure has an issue, an owner or area, and a narrowly scoped
exception so the rest of the suite runs.

### Stage C. Verify editing, builds, and installation

Start with immutable source records and clean and incremental build equivalence
tests, then publish versioned LSP diagnostics. Deft installation staging can
proceed independently. Change the DOOD schema or dependency manifest only if
the current formats cannot support the verified requirements.

**Exit criteria.** Edits during a build never mix snapshots. Diagnostic results
correspond to the correct document version. An interrupted installation leaves
the previously working version available. The same documented build and test
procedure applies to a fresh environment and an existing workspace.

### Stage D. Measure optimization and runtime changes

Measure baseline pass, dispatch, and allocation costs. Select one expensive
workload and verify a focused optimization. Experiment with GC or structured
concurrency only after documenting the contracts and securing runtime review
and a stress harness.

**Exit criteria.** Repeated measurements in the same configuration show the
gain, and the results include correctness, code size, and compile cost. Changes
that add complexity need a repeatable benefit to justify upstream review.

### 5.1. Open Dylan backlog

The [aggregate metadata fix](#7-first-task-c-aggregate-metadata) is the first
compiler task. The six independent tasks below apply to revision `bc8cd2de9`.
Their acceptance checks remain to be run.

- [ ] **ODDR-01 (P1). Protect an existing `out.bc` during LLVM tests.**
  The [IR builder tests](sources/lib/llvm/tests/llvm-builder-test.dylan) and
  [assembler tests](sources/lib/llvm/tests/llvm-asm-tests.dylan) write `out.bc`
  in the working directory. The builder tests also delete it in `cleanup`.
  Give each test its own temporary file.

  **Acceptance.** Run two `llvm-test-suite-app` processes from the same directory
  with different `.ll` inputs supplied through `LLVM_TEST`. Each process reads
  its own bitcode. A pre-existing `out.bc` stays byte-for-byte identical, and
  temporary files are removed even if `llvm-dis` fails.

- [ ] **ODDR-02 (P1). Report missing packages before compilation and linking.**
  The `LinkPkgConfigLibraries` and `ObjectPkgConfigCcFlags` rules call
  `pkg-config` with `strip-eol` without checking its exit status. Both are used
  by the GTK build. Use the `exit-status` parameter of `COMMAND`.
  [Build rules](sources/jamfiles/posix-build.jam),
  [GTK build](sources/gtk/gtk-dylan/gtk-dylan.jam),
  [Jam `COMMAND`](sources/lib/jam/jam-shell.dylan)

  **Acceptance.** An unknown required package stops the build and the diagnostic
  names it. A successful `--cflags` call with no output allows the build to
  proceed. Nonempty flags pass through unchanged. A test `.pc` file is sufficient
  to verify these cases without installing GTK.

- [ ] **ODDR-03 (P2). Make Dylan name lookup case-insensitive in LLDB.**
  The mangler returns `KsizeVKd` for `size:dylan:dylan` and `KsizeVdylan` for
  `SIZE:DYLAN:DYLAN`. Compare the module and library recognition rules with DFMC
  and fix the debugger while preserving names in object code.
  [LLDB mangler](tools/lldb/dylan/mangling.py),
  [DFMC mangler](sources/dfmc/mangling/mangling.dylan)

  **Acceptance.** A Python test gets `KsizeVKd` for both spellings. With the
  same library loaded, `dylan-break-gf` finds the same method entry points for
  both spellings. [LLDB command implementation](tools/lldb/dylan/commands.py)

- [ ] **ODDR-04 (P2). Test compact token coordinate boundaries.**
  The DFMC reader stores the column in 12 bits and the line in 16 bits, and uses
  an object when a value exceeds those limits. Add a short ASCII token at column
  boundaries 4095/4096 and line boundaries 65535/65536.
  [Source location representation](sources/dfmc/reader/range-source-locations.dylan),
  [Reader test suite](sources/dfmc/reader/tests/dfmc-reader-test-suite.dylan)

  **Acceptance.** `dfmc-reader-test-suite-app` checks the token start, end,
  and text against the expected coordinates and source slice. One case crosses
  between representations. Preserve the persisted data format.

- [ ] **ODDR-05 (P2). Investigate the expected DUIM rectangle union failure.**
  `ltrb-union-test` is marked `expected-to-fail` and cites #1295. Compare both
  branches of `ltrb-union` against the geometric union for nested rectangles,
  partial overlap, and touching corners. Determine whether the discrepancy is
  in the geometry or the test's representation.
  [DUIM region test](sources/duim/tests/core/regions.dylan),
  [Rectangle arithmetic](sources/duim/geometry/box-arithmetic.dylan)

  **Acceptance.** A point belongs to the result exactly when it belongs to at
  least one input rectangle, including after swapping the arguments or reflecting
  the rectangles. Remove the marker from this test alone once it passes in
  `duim-test-suite-app`.

- [ ] **ODDR-06 (P2). Fix the local contributor guide link.**
  `CONTRIBUTING.rst` points to the missing
  `documentation/hacker-guide/source/index.rst`. Use the correct relative
  link and retain the published link. [Contribution guide](CONTRIBUTING.rst),
  [Hacker's Guide source](documentation/source/hacker-guide/index.rst)

  **Acceptance.** The local guide opens from `CONTRIBUTING.rst` without
  network access, and `git ls-files` lists the path with the same case.

## 6. Verification criteria

| Area | Evidence required |
| --- | --- |
| Correctness | Each new regression fails before the fix and passes after it. Record the runs and configuration. |
| ABI | The agreed probes match the target-native C oracle. List untested combinations. |
| Incremental compilation | The specified edits produce identical semantic results in clean and incremental builds. |
| Diagnostics | Invalid input produces the expected condition or diagnostic at the correct location. An internal compiler error or segfault fails the test. |
| LSP | Each advertised capability has a protocol test. Stale diagnostics never replace current diagnostics. |
| Deft | Each injected failure leaves the previous version available and the partial installation unmarked. |
| Performance | Publish workloads, compiler, options, hardware, repeated measurements, and their spread. |
| Compatibility | Confirm compatibility for semantics, API, ABI, and caches, or document the migration or invalidation policy. |

Combine these checks with direct contract review. Coverage and bootstrap each
exercise only their selected paths. Backend comparisons can miss shared frontend
defects. Sanitizers can miss GC and memory ordering errors.

## 7. First task: C aggregate metadata

### 7.1. Objective and scope

For a fully defined, supported `C-struct` or `C-union`, `size-of` and
`alignment-of` should return the correct values at compile time and runtime,
regardless of file order or field accessor use.

- **Tracking issue** #1845. [Issue #1845][I1845]
- **Base revision** [`bc8cd2de9b623ebb614e5e3566f8d8c8262a561c`][REV].
- **Existing regression test** `bug-134` in the C-FFI suite. [C-FFI tests][CT]

The work covers the layout lifecycle, safe forcing, regression tests, and a
description of the fix. Broader ABI fixes, changes to packing, new C types,
parallel layout construction, and shared model machinery refactoring are outside
scope. Preserve documented zero `size-of` values for the base designators
`<C-void>`, `<C-value>`, and `<C-struct>`. [C-FFI reference][CFFI]

### 7.2. Cause traced through the code

1. Metadata in the compiler model starts at zero and raw type information is
   initially absent. [Designator model][C1]
2. Scalars follow a separate initialization path. Eager aggregate initialization
   could force dependencies before they are defined. [Designator metaclass][C3]
3. `assure-raw-type-info` defers aggregate layout until a later use of the model.
   [Aggregate layout initialization][C2]
4. The `&slot` machinery links compile-time evaluation to `^` getters. An
   ordinary read can see an uninitialized field. [Model-object macros][MODEL]
5. `bug-134` cites #1845 as the reason it is expected to fail. [C-FFI tests][CT]

The working hypothesis is to force layout on a metadata read. Confirm it by
reproducing the failure and tracing model evaluation. The study did not run a
patch.

### 7.3. Implementation invariants

- A metadata read for a complete concrete aggregate returns the computed value.
  If layout cannot be calculated, the compiler issues a diagnostic explaining
  why. An uninitialized zero is invalid.
- Repeated reads return the same values regardless of accessor use.
- Forward declarations remain valid. The existing suite defines `<maximal>`
  before its nested `<minimal>` type. Check this case before considering eager
  calculation in `^initialize-class`. [C-FFI tests][CT]
- Pointer recursion works without requiring the full pointee layout. Cyclic
  by-value nesting cannot yield a fabricated size.
- After an error, subsequent operations must be able to tell that layout is
  incomplete.
- Layout and dependencies belong to the correct target, backend, and model
  generation. Use the target layout for cross-compilation.
- Preserve public runtime slots, API, and ABI. Add persisted fields only if
  the fix depends on them, with a separate compatibility decision.

### 7.4. Proposed design

**Aggregate-specific getters.** Check whether `dfmc-c-ffi` can specialize
`^size-of` and `^alignment-of` on `<&C-struct/union-designator-class>`. Call
`assure-raw-type-info` and read initialized storage through the base accessor.
The evaluator override already points to these getters. Confirm the generated
accessors' dispatch and sealing. Check that forcing and the subsequent storage
read cannot call the same forcing getter recursively. [Model-object macros][MODEL], [Designator model][C1], [Aggregate layout initialization][C2]

**Consistent publication.** In `assure-raw-type-info`, obtain the raw descriptor
and calculate size and alignment locally. Mark the raw type information ready
only after calculation succeeds and the fields can be published together. Check
whether early publication handles valid recursion. If it does, distinguish the
in-progress and ready states locally. Discuss any new persistent runtime field
separately. The proposal targets the current execution model. Thread-safe or
lock-free initialization would require separate design and verification.

**Materialization and serialization.** Trace the runtime class object and
compiler database writer. Account for direct reads of backing storage, and if
one bypasses the getter, force the same layout at a narrow aggregate finalization
or export point. Keep one layout algorithm and preserve forward reference
resolution. Use existing dependency contexts and avoid an unbounded global cache.

**Alternative.** If the getters cannot be specialized and the local finalization
hook cannot enforce readiness, consider a computed slot with private backing
storage. It would affect model representation and possibly the database schema.
A global change to `model-object-macros.dylan` has a wider impact than the FFI
contract requires.

**Separate follow-up.** Count calls to assess the aggregate
`initialize-raw-type` readiness flags. Keep cache and performance work outside
the first PR unless a regression test shows a direct dependency. [Layout and offsets][C4]

### 7.5. Files and responsibilities

- `sources/dfmc/c-ffi/c-struct-macro.dylan` owns the main candidate forcing and
  publication path. [Aggregate layout initialization][C2]
- `sources/dfmc/c-ffi/c-designator-modeling.dylan` defines the slots. Verify
  specialization before considering representation changes. [Designator model][C1]
- `sources/dfmc/c-ffi/c-designator-metaclass.dylan` controls initialization and
  forward pointers. Keep scalar eager initialization specific to scalars unless
  an aggregate use is shown to be safe. [Designator metaclass][C3]
- `sources/dfmc/c-ffi/offsets.dylan` is the place to check nesting, backend
  association, and reentrancy. ABI algorithm changes need separate regression
  cases. [Layout and offsets][C4]
- `sources/dfmc/modeling/model-object-macros.dylan` generates the evaluator and
  accessors. Inspect it to establish dispatch without broadening the patch. [Model-object macros][MODEL]
- `sources/lib/c-ffi/tests/c-struct-tests.dylan` covers `bug-134`, metadata-only
  fixtures, size and alignment, and reads after materialization. Use
  `sources/lib/c-ffi/tests/c-struct.c` for independent size, alignment, and offset
  helpers. [C-FFI tests][CT], [C test helpers][CC]
- Change the C-FFI suite `.lid`, library, registry, or `Makefile.in` only as
  required to register tests or an isolated fixture library. Keep registration
  compatible with the Testworks integration in #1846. [PR #1846][P1846]
- Add a development release note with the corrected behavior, rebuild
  requirement, and known limits.

### 7.6. Test matrix

Isolate metadata-only fixtures from code that uses their accessors and can
calculate layout in advance. Use separate fresh types or compilation scenarios
for `size-of` and `alignment-of`. Reordering assertions inside a fully compiled
function does not isolate the paths.

Compile the C helper with the same target toolchain, ABI, and packing options.
Use a supported alignment mechanism, such as C11 `_Alignof` or an existing
portable wrapper. Dropping support for an older C toolchain needs a separate
decision. Avoid hard-coded LP64 sizes because `long` and pointer widths depend
on the target. Leave bitfield ABI outside this patch and cover it with the
existing round-trip tests.

#### Metadata reads and valid layouts

| Scenario | Expected result |
| --- | --- |
| Fresh struct used only with `size-of` | The compile-time result matches C `sizeof`. |
| Separate fresh type used only with `alignment-of` | The result matches target C alignment without prior forcing by a size query. |
| Union with no accessor references | Size and alignment match C. Separately, `bug-134` checks relative sizes for a union and struct. |
| Top-level constant and runtime class object | Both paths execute and return the same correct values. |
| Struct within a struct or union and an array of aggregates | Sizes, alignments, and ordinary field offsets match C. |
| Forward reference, including `<maximal>` and `<minimal>` | The build succeeds and layout is correct. |
| Pointer to its own type | The layout uses the target pointer representation without a cycle. |

#### Ordering, compatibility, and failure paths

| Scenario | Expected result |
| --- | --- |
| Repeated queries and different file order | Semantic results agree. |
| One library exports a type and another queries it | Values are correct after separate compilation and database loading. |
| Field type change followed by an incremental build | Results match a clean rebuild. |
| Documented zero-sized base designators | Documented zeros are preserved. |
| Incomplete type or cyclic by-value nesting | Layout never reports fabricated success. Use an existing diagnostic if appropriate, or file a separate issue. |

### 7.7. Implementation and verification sequence

1. **Establish the baseline.** Record the SHA, bootstrap compiler version,
   target, backend, GC, and options. Follow the documented build procedure and
   verify that the tests run with the candidate compiler built from the selected
   commit. Confirm the expected failure in #1845 and the status of `bug-134`.
   [Build instructions][BUILD]
2. **Reproduce with isolated tests.** Add metadata-only cases, including
   alignment first and a union. Observe an incorrect value or diagnostic before
   patching. If the problem does not reproduce, check forcing paths, build
   mode, and which compiler ran.
3. **Implement one forcing path.** Publish a consistent result and verify
   forward references and runtime materialization. Keep packing, the numeric
   hierarchy, and shared macros outside the patch.
4. **Expand verification.** Run the C-FFI suite, nested and cross-library
   fixtures, and paired clean and incremental builds. Remove `expected-to-fail`
   from `bug-134` only after it passes reliably. If a separate ABI bug emerges,
   keep a minimal test case and file an issue independently.
5. **Bootstrap and test native targets.** Run the documented bootstrap checks,
   `make check`, and the extended environment suite where applicable. Verify
   at least two native configurations, such as x86-64 Linux and AArch64 macOS
   or Linux. The C backend can add coverage where supported. Use an independent
   C oracle and list untested HARP and Windows combinations. [Build instructions][BUILD]
6. **Prepare the upstream PR.** Document the cause, forcing point,
   before-and-after results, target matrix, and whether API and ABI were
   preserved. Explain how forward references remain valid and why an old
   build with incorrect constants needs a rebuild. Limit ABI claims to
   the behavior fixed.

### 7.8. Completion and stop criteria

The fix is ready when `bug-134` passes without XFAIL, independent metadata-only
tests fail before the patch and pass afterward, the C probes agree, and forward
pointers and class definition order remain valid. Clean, incremental, and
cross-library cases must agree. Include candidate-compiler bootstrap and test
results without new exceptions that obscure failures.

Preserve public metadata and the documented zero values. If a persisted
representation change is needed, make a separate versioning and invalidation
decision. If the getter hook requires broad model changes or breaks valid
forward references, try the local finalization hook. Track separate recursive
type diagnostics independently.

## 8. Sources and study limitations

### 8.1. Material reviewed

The study covered branch heads, recent commits, selected open issues and PRs,
merged PRs, and release notes. The source review focused on C-FFI, compiler
modeling and orchestration, type inference, the optimizer, LLVM targets and
emission, floating-point and thread primitives, allocation, CI, source
records, LSP, and Deft. The pinned source links point to the revisions reviewed.
A source citation identifies the relevant component or path, with no claim of
an exhaustive audit.

The language discussion drew on the DRM, DEPs, and C-FFI reference. The external
comparisons used the Rustc, Julia, Go, and LLVM documentation. The publications
index supplied context for Housel's historical LLVM backend work. The Csmith
authors' abstract supplied the testing methodology. The full research papers
were outside the review scope. [Open Dylan publications][PUBLICATIONS], [Csmith paper][CSMITH]

### 8.2. Verification limits

The study used a remote source review because network restrictions prevented
obtaining a complete checkout. It made no source changes and ran no compiler
builds, programs, benchmarks, or fault-injection tests. Performance, memory
safety, and completeness of type and optimizer correctness remain unverified.

The issue and PR review sampled the archive and did not verify every external
branch or exhaustively check for overlapping proposals. Claims about absent
implementations apply only to the paths examined. Unavailable API data leaves
the existence of other project plans open.

CI files establish configured jobs. The study did not verify all run outcomes
or release qualification. Cache and failure-path findings are from static
analysis pending tests. Standard library and ecosystem work received less
review than C-FFI and DFMC, which limits confidence in the ranking of large
library reforms.

Upstream fit reflects patch size, compatibility, and alignment with recent
work. Maintainers decide acceptance. No acceptance probability, schedule, or
performance outcome was established.

### 8.3. Evidence register

#### Versions, language, and architecture

- [Open Dylan: commit reviewed][REV]
- [lsp-dylan: commit reviewed][LSPREV]
- [Deft: commit reviewed][DEFTREV]
- [Open Dylan 2026.2: release notes][REL]
- [Published GitHub releases][RELEASES]
- [Hacker Guide: DFMC and links to historical design documents][HG]
- [Dylan Reference Manual: Types and Classes Overview][DRM]
- [Dylan Reference Manual: Sealing Overview][SEAL]
- [Dylan Enhancement Proposals: index and status][DEP]
- [C-FFI reference: size-of, alignment-of, pointers, and memory allocation][CFFI]
- [Hacker Guide: Compiler Support for Threads][THREADS]
- [`BUILDING.rst`][BUILD]
- [`build/unix/release-with-batteries.sh`][BAT]
- [`sources/dfmc/management/world.dylan`][WORLD]
- [`sources/dfmc/optimization/optimize.dylan`][OPT]
- [`sources/dfmc/typist/typist-inference.dylan`][TYPE]
- [`sources/dfmc/modeling/model-object-macros.dylan`][MODEL]

#### C-FFI and the aggregate metadata fix

- [`sources/dfmc/c-ffi/c-designator-modeling.dylan`][C1]
- [`sources/dfmc/c-ffi/c-struct-macro.dylan`][C2]
- [`sources/dfmc/c-ffi/c-designator-metaclass.dylan`][C3]
- [`sources/dfmc/c-ffi/offsets.dylan`][C4]
- [`sources/lib/c-ffi/tests/c-struct-tests.dylan`][CT]
- [`sources/lib/c-ffi/tests/c-struct.c`][CC]
- [Issue #1845: C-FFI calculates size-of and alignment-of incorrectly][I1845]
- [PR #1846: C-FFI test suite update and integration][P1846]
- [PR #1847: LLVM FFI bitfield access code generation][P1847]

#### Backend, runtime, builds, and source records

- [`sources/dfmc/llvm-back-end/llvm-targets.dylan`][TARGET]
- [`sources/dfmc/llvm-back-end/llvm-emit.dylan`][EMIT]
- [`sources/dfmc/llvm-back-end/llvm-primitives-float.dylan`][FP]
- [`sources/lib/run-time/llvm-exceptions.c`][FENV]
- [`sources/dfmc/llvm-back-end/llvm-primitives-thread.dylan`][TLV]
- [`sources/lib/run-time/boehm-collector.c`][GC]
- [`sources/jamfiles/posix-build.jam`][JAM]
- [`.github/workflows/bootstrap.yml`][BOOTCI]
- [`.github/workflows/libraries-test-suite.yml`][LIBCI]
- [`sources/lib/source-records/flat-file-source-records.dylan`][SOURCE]
- [PR #1848: LLVM gcov coverage][P1848]

#### Libraries and tools

- [`sources/io/streams/convenience.dylan`][IO]
- [`sources/io/streams/wrapper-stream.dylan`][IOWRAP]
- [lsp-dylan: `sources/handlers.dylan`][LSP]
- [lsp-dylan: `README.md`][LSPREADME]
- [deft: `sources/pacman/install.dylan`][DEFT]
- [deft: `README.md`][DEFTREADME]

#### Discussions and unfinished work

- [Issue #1843: Argument validation for sorted-applicable-methods][I1843]
- [Issue #1832: Internal error when a library definition is missing][I1832]
- [Issue #1831: Recursion when a library uses itself][I1831]
- [Issue #1815: Limited integer representation in a mutable closure][I1815]
- [Issue #1804: Source file changes during compilation or LSP processing][I1804]
- [Issue #1750: Scope of exception clauses][I1750]
- [Issue #1740: Stack overflow in a recursive macro][I1740]
- [Issue #1744: Test coverage for file-system][I1744]
- [Issue #1728: Filesystem and locator contracts][I1728]
- [Issue #1715: EOF contracts for read and read-into!][I1715]
- [Issue #1606: Floating-point exceptions after LLVM optimization][I1606]
- [Maintainer comment on #1606 about verifying strictfp][FPCOMMENT]
- [Issue #626: Incompatible intermediate build products][I626]
- [PR #838: Warnings for failed inline-only requests][P838]
- [PR #1006: Numbers redesign][P1006]
- [PR #1481: MPS build strategy on Windows][P1481]

#### External references and research

- [LLVM Language Reference: constrained floating-point intrinsics][LLVMFP]
- [Rust Compiler Development Guide: incremental compilation][RUST]
- [Julia manual: methods and world age][JULIA]
- [The Go Memory Model][GO]
- [Yang, Chen, Eide, Regehr. Finding and Understanding Bugs in C Compilers. PLDI 2011. DOI 10.1145/1993498.1993532. Authors' research group page][CSMITH]
- [Project publications, including P. Housel, LLVM Code Generation for Open Dylan, ELS 2020, DOI 10.5281/zenodo.3742567][PUBLICATIONS]

[REV]: https://github.com/dylan-lang/opendylan/commit/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c
[REL]: https://opendylan.org/release-notes/2026.2.html
[RELEASES]: https://github.com/dylan-lang/opendylan/releases
[HG]: https://opendylan.org/hacker-guide/compiler/index.html
[DRM]: https://opendylan.org/books/drm/Types_and_Classes_Overview
[SEAL]: https://opendylan.org/books/drm/Sealing_Overview
[DEP]: https://opendylan.org/proposals/
[CFFI]: https://opendylan.org/library-reference/c-ffi/index.html
[THREADS]: https://opendylan.org/hacker-guide/runtime/threads.html
[BUILD]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/BUILDING.rst
[BAT]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/build/unix/release-with-batteries.sh
[WORLD]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/management/world.dylan
[OPT]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/optimization/optimize.dylan
[TYPE]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/typist/typist-inference.dylan
[MODEL]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/modeling/model-object-macros.dylan
[C1]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/c-ffi/c-designator-modeling.dylan
[C2]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/c-ffi/c-struct-macro.dylan
[C3]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/c-ffi/c-designator-metaclass.dylan
[C4]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/c-ffi/offsets.dylan
[CT]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/lib/c-ffi/tests/c-struct-tests.dylan
[CC]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/lib/c-ffi/tests/c-struct.c
[TARGET]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/llvm-back-end/llvm-targets.dylan
[EMIT]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/llvm-back-end/llvm-emit.dylan
[FP]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/llvm-back-end/llvm-primitives-float.dylan
[FENV]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/lib/run-time/llvm-exceptions.c
[TLV]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/dfmc/llvm-back-end/llvm-primitives-thread.dylan
[GC]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/lib/run-time/boehm-collector.c
[JAM]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/jamfiles/posix-build.jam
[BOOTCI]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/.github/workflows/bootstrap.yml
[LIBCI]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/.github/workflows/libraries-test-suite.yml
[SOURCE]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/lib/source-records/flat-file-source-records.dylan
[IO]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/io/streams/convenience.dylan
[IOWRAP]: https://github.com/dylan-lang/opendylan/blob/bc8cd2de9b623ebb614e5e3566f8d8c8262a561c/sources/io/streams/wrapper-stream.dylan
[LSP]: https://github.com/dylan-lang/lsp-dylan/blob/0cb7e0f276c4c419a6c650770871163f97a3bd08/sources/handlers.dylan
[LSPREADME]: https://github.com/dylan-lang/lsp-dylan/blob/0cb7e0f276c4c419a6c650770871163f97a3bd08/README.md
[DEFT]: https://github.com/dylan-lang/deft/blob/fc2be901f6cbc7b414766db8120278a4845f3e0c/sources/pacman/install.dylan
[DEFTREADME]: https://github.com/dylan-lang/deft/blob/fc2be901f6cbc7b414766db8120278a4845f3e0c/README.md
[I1845]: https://github.com/dylan-lang/opendylan/issues/1845
[I1843]: https://github.com/dylan-lang/opendylan/issues/1843
[I1832]: https://github.com/dylan-lang/opendylan/issues/1832
[I1831]: https://github.com/dylan-lang/opendylan/issues/1831
[I1815]: https://github.com/dylan-lang/opendylan/issues/1815
[I1804]: https://github.com/dylan-lang/opendylan/issues/1804
[I1750]: https://github.com/dylan-lang/opendylan/issues/1750
[I1740]: https://github.com/dylan-lang/opendylan/issues/1740
[I1744]: https://github.com/dylan-lang/opendylan/issues/1744
[I1728]: https://github.com/dylan-lang/opendylan/issues/1728
[I1715]: https://github.com/dylan-lang/opendylan/issues/1715
[I1606]: https://github.com/dylan-lang/opendylan/issues/1606
[I626]: https://github.com/dylan-lang/opendylan/issues/626
[P1848]: https://github.com/dylan-lang/opendylan/pull/1848
[P1847]: https://github.com/dylan-lang/opendylan/pull/1847
[P1846]: https://github.com/dylan-lang/opendylan/pull/1846
[P838]: https://github.com/dylan-lang/opendylan/pull/838
[P1006]: https://github.com/dylan-lang/opendylan/pull/1006
[P1481]: https://github.com/dylan-lang/opendylan/pull/1481
[FPCOMMENT]: https://github.com/dylan-lang/opendylan/issues/1606#issuecomment-2143617250
[LLVMFP]: https://llvm.org/docs/LangRef.html#constrained-floating-point-intrinsics
[RUST]: https://rustc-dev-guide.rust-lang.org/queries/incremental-compilation-in-detail.html
[JULIA]: https://docs.julialang.org/en/v1/manual/methods/#Redefining-Methods
[GO]: https://go.dev/ref/mem
[CSMITH]: https://www.flux.utah.edu/paper/yang-pldi11/
[PUBLICATIONS]: https://opendylan.org/documentation/publications.html

[LSPREV]: https://github.com/dylan-lang/lsp-dylan/commit/0cb7e0f276c4c419a6c650770871163f97a3bd08
[DEFTREV]: https://github.com/dylan-lang/deft/commit/fc2be901f6cbc7b414766db8120278a4845f3e0c
