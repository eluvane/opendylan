Garbage collection and C callbacks
==================================

This page describes the POSIX LLVM runtime with the Boehm-Demers-Weiser
collector (BDWGC). The HARP/MPS runtime uses its own root and thread
registration paths. The implementation details below refer to source paths
in the Open Dylan checkout.

Object and memory ownership
---------------------------

Keep a live Dylan reference to an object for as long as foreign code needs
it. For an object passed as C user data, pair ``register-c-dylan-object``
with ``unregister-c-dylan-object``. Registration keeps a strong reference
in Dylan's handle table. Pass the exported ``<C-dylan-object>`` to C as an
opaque ``void *`` token. Keep the registration until C has completed all
uses of the token, including callbacks already in progress. For synchronous
calls, pair registration and release with a ``cleanup`` clause. For an
asynchronous registration, first stop new callbacks and wait for pending
callbacks to finish. A released handle slot can be reused. See
``sources/lib/c-ffi/c-utility-classes.dylan`` and the
:doc:`/library-reference/c-ffi/index`.

Serialize access to the register, unregister, export, and import operations
if more than one thread uses them. The implementation updates shared tables
and reference counts without locking. The handle table uses ``#f`` for a
vacant slot. Use a Dylan holder object when passing ``#f`` as user data.

For foreign buffers, keep the allocation valid until its last user
finishes. Follow the foreign API's ownership and release protocol when
wrapping the pointer in Dylan. For Dylan objects, use the handle API or
an ordinary live Dylan reference to establish reachability. The LLVM
``primitive-pin-object`` currently returns its input and
``primitive-unpin-object`` has an empty body. See
``sources/dfmc/llvm-back-end/llvm-primitives-alloc.dylan``.

Roots and thread entry
----------------------

BDWGC scans registered thread stacks and traced allocations. The runtime
uses ``GC_MALLOC`` for traced objects and ``GC_MALLOC_ATOMIC`` for leaf
storage. Keep references that protect live objects in scanned storage.
The legacy ``MMRegisterRoot*`` and ``MMRoot*`` functions in
``sources/lib/run-time/boehm-collector.c`` are stubs that return success.
In the MPS collector, ``dylan_mm_register_thread`` registers the
thread and creates a stack root through MPS. See
``sources/lib/run-time/mps-collector.c``.

The initial LLVM thread calls ``GC_INIT`` in ``_Init_Run_Time``. Threads
created through Dylan take the runtime's ``pthread_create`` path, built
with ``GC_THREADS`` and the BDWGC header for pthread redirection. The Dylan
trampoline installs exception handlers and initializes thread-local state.
It registers the thread environment block (TEB) with ``GC_add_roots`` and
removes that range with ``GC_remove_roots`` on normal thread exit. TEB root
registration covers Dylan thread-local references. Collector thread
registration covers the thread stack. The Boehm
``dylan_mm_register_thread`` compatibility function only resets the old
allocation counter. See ``sources/lib/run-time/Makefile.in``,
``llvm-runtime-init.c``, ``llvm-posix-threads.c``, and ``boehm-collector.c``.

An LLVM ``C-callable-wrapper`` marshals arguments and results and enters
the Dylan function using the C calling convention. Invoke it on a thread
with both collector registration and initialized Dylan thread state.
BDWGC's pthread redirection can register a foreign thread's stack. Route
callbacks from foreign threads to a Dylan-managed thread unless the
embedding supplies and verifies a platform-specific entry path. Handle Dylan
conditions on the Dylan side and return failures using the callback's C
protocol. Arrange for C code to return normally across active Dylan frames
so their cleanup runs. See ``sources/dfmc/c-ffi/c-function-macro.dylan`` and
``sources/dfmc/llvm-back-end/llvm-emit-code.dylan``.

Synchronization and collection measurements
-------------------------------------------

Use the ordering rules of the Threads module for shared state. On returning
successfully from ``wait-for``, the effects through the other thread's
release of the same synchronization object are visible. A notification
wait releases and reacquires its associated lock. Recheck the protected
predicate after waking. See :doc:`/library-reference/dylan/threads`.

BDWGC enqueues objects for Dylan finalization. Dylan runs finalizers when
it drains that queue, so use explicit cleanup for timely release of foreign
resources. The queue's ``CONDITIONAL_UPDATE`` uses compare-and-swap on
GCC-compatible compilers. The fallback for other C compilers warns and
performs a non-atomic update. Concurrency checks must use a toolchain with
the atomic path. See ``sources/lib/run-time/boehm-collector.c`` and
:doc:`/library-reference/dylan/finalization`.

The LLVM ``primitive-allocation-count`` reads a per-thread byte counter.
Use a delta over a known interval to measure allocation. In a BDWGC build,
``primitive-mps-committed`` reports ``GC_get_heap_size()``. This is the
collector heap size, including space that can be reused. Retained live
bytes require a separate measurement. ``primitive-mps-collect`` requests
``GC_gcollect()``. The BDWGC implementation of
``primitive-mps-collection-stats`` returns false. Use collector-level
timing to measure pauses. See
``sources/dfmc/llvm-back-end/llvm-primitives-alloc.dylan`` and
``sources/lib/run-time/boehm-collector.c``.
