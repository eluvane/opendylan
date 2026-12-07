Optimizer tracing
=================

DFMC reports optimizer measurements and decisions through the existing
``*trace-dfm-callback*`` in ``dfmc-flow-graph``. Bind it to a function that reads
a property list, and bind ``*trace-dfm-outputter*`` to a printer such as
``structured-output`` from ``dfmc-debug-back-end``. Bind those variables while
invoking the compiler as usual. The callback is off by default.

Use ``*trace-dfm-library*``, ``*trace-dfm-file*``, and ``*trace-dfm-method*`` to
limit the trace. Each takes a symbol or ``#f`` for all values. For a file, use
the source record name, which is the base name without the extension for a
file-backed source record. A callback can filter the new records by the symbols
in ``type``, ``pass``, and ``reason``.

All three record types include the existing ``library``, ``file``, and
``method`` keys. When the DFM has a source location, the record also contains
``source-file``, ``line``, and ``column`` for the start of that location.
``source-file`` is ``#f`` for an unnamed source record. The original ``file``
and ``method`` identify the compiled lambda. For example, an inlined
computation can have a source record of its own.

Timing and worklist records
---------------------------

``#"optimization-phase"`` records are emitted after each timed phase of a
traced outer lambda. They contain ``elapsed-seconds``, ``elapsed-microseconds``,
and ``allocated-bytes``. The common-dylan timer measures elapsed time, and the
allocation figure is the compiling thread's allocation counter delta. Both
include tracing work done inside the phase.

* ``#"ssa"`` converts assignments to single assignment form.
* ``#"worklist"`` covers dead code removal, constant folding, call analysis,
  inlining, and all reoptimization rounds.
* ``#"cse"`` covers common subexpression elimination and removes unused
  environments.
* ``#"dynamic-extent"`` covers dynamic extent, environment analysis, and the
  checks on optimized computations.
* ``#"prune-closures"`` and ``#"fold-closures"`` prune and fold closures.

``#"optimization-budget"`` records have a ``count`` and a ``budget`` in units
specific to each pass.

* ``#"worklist"`` counts visits to computations in one invocation of the
  worklist. Each visit counts, including repeats. The limit is 10,000 visits.
  ``#"worklist-budget-exhausted"`` means live entries were pending at the
  limit. ``#"worklist-drained"`` means the invocation left no live entries.
* ``#"reoptimization"`` counts rounds of the reoptimization loop after the
  initial worklist pass. The loop can run its first round and up to 50 more.
  ``#"reoptimization-budget-exhausted"`` means the last allowed round had
  work. ``#"reoptimization-drained"`` means a round found no work.

Decision records
----------------

``#"optimization-decision"`` records describe individual decisions. A
computation can be considered more than once. ``count`` and ``budget`` give
the observed depth and its limit for ``#"inlining-depth-limit"``. The values
are ``#f`` for the other decisions.

* ``#"dispatch"`` records reasons that direct method selection stopped.
  ``#"no-applicable-methods"`` means all applicable methods were known and
  the analysis found none. ``#"applicable-methods-not-known"`` means it
  could not prove the set was complete. ``#"method-chain-not-proven"``
  means it could not prove an applicable, ordered chain. The dispatch pass
  also reports ``#"slot-offset-not-fixed"`` for a slot access without a
  proven fixed offset and ``#"accessor-chain-not-upgraded"`` for an
  accessor outside the supported single-method instance slot case.
* ``#"check-calls"`` reports generic targets still present at the
  post-optimization checks. ``#"generic-call-retained"`` is a generic
  call, and ``#"generic-cache-retained"`` is a call through a cache.
* ``#"inlining"`` identifies an unresolved target with
  ``#"no-inline-target"``, or an unsupported call shape or entry point
  with ``#"unsupported-inline-call"`` or ``#"unsupported-inline-entry-point"``.
  It reports ``#"method-not-inlineable"`` when a top-level method's
  policy blocks inlining, ``#"inlining-depth-limit"`` at the depth cap,
  ``#"local-inline-policy"`` when the local function meets neither
  inlining path, and ``#"inline-body-unavailable"`` when copying needs a
  body that could not be obtained.
* ``#"boxing"`` reports ``#"raw-representation-box"`` when the pass
  inserts a conversion from a raw representation to a Dylan value.
* ``#"type-inference"`` reports ``#"general-call-result"`` when Typist
  falls back to its general result estimate for a callable type. A union
  can generate a record for each component that takes this path.
* ``#"worklist"`` reports ``#"reoptimization-enqueued"`` when a
  reoptimization request adds a computation to an existing queue. Count
  these records to measure successful enqueues from that path. An initial
  queue fill and an enqueue already satisfied by a queued computation
  produce no record.

Measuring a change
------------------

Record the compiler revision, target, backend, collector, compilation mode,
options, and workload. Use the same trace filters across repeated samples.
Record clean and incremental build times with tracing disabled to measure
end-to-end cost. Compare correctness and generated code size in the same
configuration. Use the runtime dispatch profiler for executed call counts.
:doc:`/library-reference/dispatch-profiler/index`
