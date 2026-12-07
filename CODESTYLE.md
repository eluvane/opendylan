# Open Dylan coding standard

This standard applies to new and changed Dylan code in this repository, including code written by an agent. It also applies at the boundaries where Dylan meets a build description, compiler back end, runtime, or foreign library. It does not call for restyling the tree.

**Decision order.** Protect correctness, safety and security, and language semantics first. Among choices that meet those requirements, prefer maintainability, Dylan idiom, readability, architectural consistency, testability, measured performance, and finally formatting, in that order. A resource limit or a response deadline promised to a caller is a correctness requirement, not a formatting or speed preference.

The words **MUST**, **MUST NOT**, **SHOULD**, **SHOULD NOT**, and **MAY** have their [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) meanings only when capitalized, as specified by [RFC 8174](https://www.rfc-editor.org/rfc/rfc8174). A MUST is a requirement within its stated scope. Depart from a SHOULD only for an understood reason; explain a consequential departure where the decision will be reviewed.

| Basis | How to read a rule |
| --- | --- |
| **Dylan** | Language semantics from the [Dylan Reference Manual (DRM)](https://opendylan.org/books/drm/). A naming convention in the DRM is not a syntax rule. |
| **Open Dylan** | A documented implementation difference, accepted proposal, library contract, build rule, or established project convention. Do not assume that another Dylan implementation shares it. |
| **Policy** | Engineering guidance of this standard. Unless attributed otherwise, recommendations and review requirements below are policy, not claims about the language or all existing code. |
| **Legacy** | Existing patterns, disputed preferences, and compatibility exceptions. Keep working code and public names stable; age or frequency alone does not justify copying a pattern. |

For language questions, read the DRM together with the documented [language differences](documentation/source/library-reference/language-extensions/language-differences.rst) and the status of the relevant [Dylan Enhancement Proposal (DEP)](documentation/source/proposals/). A draft or withdrawn DEP, such as [DEP 10 on defaulted element syntax](documentation/source/proposals/dep-0010-element-otherwise.rst), is not a requirement. For an existing API, check its declaration, selected implementation, callers, and tests. If these disagree on observable behavior, identify the conflict; do not silently turn one implementation's behavior into a new contract.

**Find a rule:** [Source text](#source-text) · [Libraries and modules](#libraries-and-modules) · [Functions and dispatch](#functions-and-dispatch) · [Values and collections](#values-and-collections) · [Classes and state](#classes-and-state) · [Conditions and resources](#conditions-and-resources) · [Macros](#macros) · [Concurrency](#concurrency) · [Trust and foreign boundaries](#trust-and-foreign-boundaries) · [Architecture and performance](#architecture-and-performance) · [Tests and review](#tests-and-review).

## Source text

### Tokens and expressions

**Dylan.** Names are case-insensitive and can contain punctuation. `end-index` is one name, not a subtraction. Use whitespace around binary operators so the reader sees the intended tokens. `let limit = size(bytes)` introduces a binding; `limit := limit - 1` assigns to it. In an expression `=` compares for equality and `==` compares for identity. `::` declares a type; it does not convert a value. `=>` introduces a result declaration in a signature and a branch body in `case` or `select`. To pass an operator as a function, escape its name, as in `test: \==`.

Use `'x'` for a character, `"x"` for a string, `#"input"` for a symbol value, and `direction:` for a keyword in a call. **Open Dylan convention:** write `direction: #"input"`, not `direction: input:`. The latter can denote the same symbols; it obscures which is the parameter and which is its value. `#(1, 2)` is a literal list; `#[1, 2]` is a literal vector. Use constructors such as `vector(1, 2)` when fresh mutable storage is needed.

Bodies separate constituents with semicolons. A final semicolon does **not** discard the value. Functions normally return the values of the last expression, subject to the result declaration. An early exit is an explicit construct: in `block (done) ... end`, calling `done(value)` exits that block. Do not translate `return`, braces, or a C-style assignment test literally from another language. Use `if` when choosing a value, `when` or `unless` for a guarded action, `select` for alternatives on one selector, and `case` for ordered tests. Handle an unknown alternative according to the input contract; it is not necessarily a successful default.

**Check:** If a whitespace change touches an operator, read the resulting tokens: `used - reserved` and `used-reserved` are different programs. See [DRM: Operators](https://opendylan.org/books/drm/Operators), [Bodies](https://opendylan.org/books/drm/Bodies), and the [reader literal tests](sources/dfmc/reader/tests/literal-test-suite.dylan).

### Names that tell a caller what to expect

Use lower-case words separated by hyphens for new Dylan names. Prefer names from the domain or protocol, not from its current representation. A module has one namespace for classes, functions, macros, and other bindings. A local binding such as `size` can shadow the imported function `size`. Importing two different bindings under the same name is an error.

| Role | Prefer | Distinction |
| --- | --- | --- |
| Type or class | `<source-range>` | Angle brackets are a naming convention, not a type declaration. |
| Named data constant; module variable | `$default-width`; `*current-stream*` | Ordinary function names do not take `$` just because their bindings are constant. Asterisks do not make a variable thread-local. |
| Operation; accessor | `write-record`; `record-size` | Name an operation with a verb; name a property for what it represents. `record.record-size` calls a getter, not a field at a fixed offset. Prefer `close(stream)` to `stream.close` for an action. |
| Predicate | `complete?` | State whether the result is a `<boolean>` or a useful true value. A `?` is not a type check. |
| Possibly destructive variant | `sort!`, `add!` | `!` warns about modification; it does not guarantee identity or mean that every operation with effects has a `!`. For example, `pop` changes a deque. |
| Setter | `record-size-setter` | `record.record-size := n` uses the setter corresponding to `record-size`, with the new value first. `-setter` matters to the language; `set-record-size` is not a substitute. |

Assignment evaluates the new value before evaluating the place. In `items[next-index()] := read-value()`, `read-value()` runs before `next-index()`. If order is important, name the intermediate values rather than relying on visual left-to-right order. See [DRM: Assignment](https://opendylan.org/books/drm/Function_Macros).

A private helper MAY follow a subsystem's `%` convention. `%` does not enforce privacy. A mixin or subclass SHOULD keep the public protocol's vocabulary rather than expose the class that happens to store a slot. Keep external C names, generated names, and established API spellings when their identity matters. See [DRM: Naming conventions](https://opendylan.org/books/drm/Naming_Conventions) and the [project style guide](documentation/source/style-guide/index.rst).

### Layout and comments

**Open Dylan convention.** In new Dylan code, indent a block body by two spaces; do not use tabs. Keep a short signature together. When it no longer reads well, break at the parameter list, keyword group, or result list; align continuation lines so the body is distinct. Separate arguments after commas. Keep `let` close to its first use, without indenting the rest of the body merely because of the binding. Group related definitions and use blank lines to separate independent operations.

```dylan
define function valid-byte-span?
    (offset :: <integer>, count :: <integer>, capacity :: <integer>)
 => (valid? :: <boolean>)
  0 <= offset & offset <= capacity
    & 0 <= count & count <= capacity - offset
end function;
```

Prefer an end word where it helps pair the opening and closing forms. **Legacy:** the style guide records disagreement about repeating the definition name after `end`, signature wrapping, and the old six-character call-wrapping rule. Follow a readable adjacent form; no hard line width, identifier-length cutoff, alignment column, or wholesale change of end words is required. Do not mix an unrelated whitespace sweep into a fix.

Preserve copyright, license, and source headers. Comments SHOULD explain an invariant, non-obvious unit, ownership transfer, or workaround that the code cannot express. “Offsets are bytes in the encoded input” can prevent a defect; “increment offset” beside `offset := offset + 1` cannot. Check the diff for changed tokens as well as indentation. See the [Hacker's Guide](documentation/source/hacker-guide/index.rst) and [Dylan Style Guide](documentation/source/style-guide/index.rst).

## Libraries and modules

**Dylan.** A library is a unit of compilation and dependency; a module is a namespace of bindings. A file is neither. Libraries `use` libraries and export modules; modules `use` modules and export bindings. At either level a `use` can select imports or explicitly re-export them. Module- and library-use graphs must not contain cycles. An import makes an existing binding accessible; it does not make a private copy.

**Open Dylan.** Put the correct `Module:` header in each Dylan source record, separated from its body by a blank line. Library and module declarations normally reside in `dylan-user`; implementations belong to the module that defines or implements the operation. Keep files cohesive by protocol or responsibility, not by a one-class-per-file quota.

- A public interface MUST expose only the bindings it intends clients to use. Trace `use`, `import:`, `export:`, `create`, and re-exports. `create` declares and exports a binding owned by the interface module; an importing implementation module supplies its definition. It does not construct an object. A getter and its setter are separate bindings. Tests are not a reason to export a private helper.
- Prefer a selective import or rename at a real name collision or narrow boundary. A deliberate façade may re-export its protocol. Do not replace that list with `export: all` as a convenience. In [collections](sources/collections/library.dylan), `bit-vector` declares bindings with `create`, while `collections-internals` uses the interface modules. In [io](sources/io/library.dylan), exporting `stream-direction` does not by itself export `stream-direction-setter`.
- Resolve the [registry](documentation/source/getting-started-cli/source-registries.rst) for the actual target. Platform entries take precedence over `generic`. Read the selected [LID](documentation/source/library-reference/lid.rst) and any base LID. `Files:` order determines initialization across source files: **do not alphabetize it**. Keep top-level initialization dependencies explicit; prefer an explicit operation to a new import-time file open, thread, or registration with order-sensitive effects.

**Check:** For a new source file or dependency, trace `registry → LID → Module: → binding → client`. Compare the [Unix io LID](sources/io/unix-io.lid) with the [Win32 io LID](sources/io/win32-io.lid): shared streams and platform accessors are not interchangeable file lists. Check native sources and resource lists as well. Check [`.gitmodules`](.gitmodules) before changing a bundled component. A new cross-library dependency, changed default target, or submodule update is an architectural decision, not a way to silence a missing binding. [DRM: Modules](https://opendylan.org/books/drm/Modules).

## Functions and dispatch

### Choose the extension point deliberately

**Open Dylan** supports `define function` for an operation not intended to be extended as a generic; it has no implicit `next-method` ([accepted DEP 2](documentation/source/proposals/dep-0002-define-function.rst)). Use a local `method` for a callback or a lexical helper when no module binding is needed. Use `define generic` and `define method` when behavior belongs to a protocol. Although a method can implicitly define a generic, a public protocol SHOULD have an explicit generic signature. Before adding a type switch or parallel generic, look for the existing owner of the operation. A `select` on a closed set of wire tags, unlike a switch on the classes of an open hierarchy, need not be a dispatch protocol.

**Dylan.** Dispatch compares specializers on **all required arguments**, not just a receiver. A keyword's type is not a dispatch specializer. `(c == <table>)` specializes on the class object itself; `(t :: <table>)` accepts instances of that class. The [table constructor](sources/dylan/table.dylan) uses the first form to handle `make(<table>)`.

Methods MUST be congruent with their generic: check required argument count and specializers, fixed/rest/keyword calling protocol, mandatory keywords, and result types and counts. A mandatory keyword on a generic is one its methods must recognize, not one the caller must supply. A method's narrower required specializer restricts its applicability; narrowing the generic restricts *all* callers. Two applicable methods can be incomparable: specializing one on `(circle, shape)` and another on `(shape, circle)` does not choose a winner for two circles by source order. Test the intersection or resolve it with an appropriate more-specific method.

An `open` generic permits extension from other libraries subject to sealing rules. A sealed generic restricts where methods can be added; a sealed class restricts where direct subclasses can be defined; a sealed domain constrains extensions for specified argument types. A `define sealed method` adds a method and seals the domain of its specializers, not the entire generic. Explicitly defined classes and generics default to sealed unless declared open. An open class or generic is not an invitation to add a method on someone else's generic for someone else's types. Prefer a specializer your library owns. Do not add `open`, `sealed`, `sideways`, or a sealed domain merely to get past a diagnostic or in anticipation of speed. For example, [streams](sources/io/streams/stream.dylan) deliberately has an open `stream-direction` and a sealed `stream-direction-setter`.

`next-method()` calls the next applicable method with the original arguments; it is not a call to a statically named superclass. In the least-specific applicable method the next-method parameter is `#f`, not a no-op. Supply different arguments only when they preserve the ordered sequence of applicable methods. Open Dylan uses [C3 class precedence (accepted DEP 3)](documentation/source/proposals/dep-0003-c3-linearization.rst); changing superclass order can affect calls without changing a method body. Check a subclass or mixed-specializer call, not just the base case. Sources: [DRM: Method dispatch](https://opendylan.org/books/drm/Method_Dispatch), [parameter lists](https://opendylan.org/books/drm/Parameter_Lists), and [sealed domains](https://opendylan.org/books/drm/Define_Sealed_Domain).

### Specify the whole call

For a public operation, document accepted inputs and units, keyword defaults, result values in order, and conditions, mutation, or ownership visible to callers. Declare the least restrictive types that express the actual protocol. Avoid both a concrete collection type when only iteration is needed and an unrestricted `<object>` where only one kind of input is supported. A result name documents a value; it is not a local variable to assign before returning.

A wrapper MUST preserve the keyword and result contract it advertises. `#rest` on a keyword method can capture keyword/value pairs. `apply` passes the elements of the last sequence as arguments; passing the sequence as one ordinary argument does not. For example, the forwarding methods in [file streams](sources/system/file-system/file-stream.dylan) use `apply(open-file-stream, as(<file-locator>, string), keywords)`, not `open-file-stream(as(<file-locator>, string), keywords)`. Do not mutate a rest sequence on the assumption it is fresh or mutable. Use `#all-keys` for a deliberate open keyword protocol, not to hide misspellings. Duplicate keywords use the leftmost value; inserting a default before forwarded arguments can override the caller.

**Check:** Exercise omitted and explicitly supplied keyword values, calls through the generic, and an actual client that receives every documented result. Changing dispatch, sealing, keywords, result arity, or condition behavior is a contract change even if the original call still compiles.

## Values and collections

**Truth and absence.** Only `#f` is false. Zero, an empty string, and `#()` are true. Test `empty?(items)` or a numeric bound rather than using the object as its own emptiness test. `&` and `|` short-circuit; do not assume they canonicalize a result to `<boolean>` or evaluate the right operand for its effects. Use `==` to compare identities, such as a unique sentinel, and `=` for the protocol's value equality. Two separately allocated strings with equal contents need not be identical.

Do not confuse a valid `#f` with a missing argument or entry. Open Dylan provides `unsupplied()`/`supplied?` and `unfound()`/`found?` in [common extensions](sources/common-dylan/common-extensions.dylan) for protocols that reserve those sentinels. For a table `entries` with element type `<object>`, a fresh private marker distinguishes a miss from **any** value already stored under `key`:

```dylan
let missing = vector(#"missing");
let item = element(entries, key, default: missing);
if (item == missing)
  values(#f, #f)
else
  values(item, #t)
end if;
```

In contrast, `element(entries, key, default: #f) | fallback` also replaces a **present** false value. Test absent, present false, and present non-false separately. For a table with a restricted element type, [Open Dylan's lookup](sources/dylan/table.dylan) checks the type of the default on a miss. If the marker is not an allowed element, track presence separately instead of passing it as the default.

**Multiple values.** `values(a, b)` returns two values, not a pair or vector. A single binding or an ordinary argument position takes the first; excess values are discarded unless captured. In `let (a, b) = ...`, a missing value defaults to `#f`, which can fail a type constraint. Result declarations also matter: `=> ()` promises zero values; omitting the result declaration permits any number. Adding a one-result declaration is not a comment-only change. [DRM: Multiple values](https://opendylan.org/books/drm/Multiple_Values).

```dylan
define function split-minutes (minutes :: <integer>)
 => (hours :: <integer>, remaining-minutes :: <integer>)
  floor/(minutes, 60)
end function;
```

Correct: `let (hours, remaining) = split-minutes(125)` binds `2` and `5`, in that order. To test both count and order, capture `let (#rest results) = split-minutes(125)` and check `assert-equal(#[2, 5], results)` in Testworks. Incorrect in the function body: `let hours = floor/(minutes, 60); hours` loses the remainder. Padding the missing result with `#f` cannot satisfy `<integer>`. Appending a logging call in tail position can likewise replace the intended results.

**Collection contracts.** Program to the operations required: iterate a collection with `for (item in items)` rather than assuming integer keys or cheap random access. Use `below` for an exclusive numeric end; `to` includes its endpoint. Parallel collection clauses stop when a clause is exhausted, so validate lengths separately when equality of lengths is required. Use `map` when the result is wanted and `do` or a loop for effects. Preserve any promised order, element type, result class, aliasing, and empty-input behavior. A general table has no insertion-order contract. If ordering is observable in output, establish it explicitly or use a collection with the required contract.

An operation such as `add!` or `remove!` can return a **possibly new collection**. Callers needing the updated collection MUST use the result unless the specific method guarantees identity and in-place update. In Open Dylan these generics cover collections more broadly than the DRM's sequence protocol. The actual [list method](sources/dylan/list.dylan) implements `add!` with `pair(value, list)`:

```dylan
let items = list(1);
items := add!(items, 2);
```

Replacing the second line by `add!(items, 2);` leaves `items` bound to the original list. Conversely, retaining the old binding does not guarantee a snapshot with a mutable sequence. Copy when independent ownership is required. Do not structurally modify a collection during iteration unless its protocol permits the particular change.

For keyed collections, choose the key test to match the domain. The [default object table](sources/dylan/table.dylan) tests identity; use a content-based string table when equal spellings denote the same key. A custom hash MUST agree with its equality test. Under Open Dylan's [hash-state protocol](documentation/source/library-reference/language-extensions/language-differences.rst), the hash function takes the key and an initial state and returns two values: the hash ID and the resulting state. Do not change equality-relevant parts of a key while it is in such a table. Verify with distinct but equal keys, replacement, and a miss. See [table extensions](sources/collections/table-extensions.dylan) and [DRM: Iteration stability](https://opendylan.org/books/drm/Iteration_Stability_and_Natural_Order).

## Classes and state

Keep an invariant in the class or operation that owns it. Prefer local state or an explicit context to a new writable module variable. Specify who writes a cache, when it is invalidated, and whether a returned collection is shared. Do not make an accessor or a slot setter public merely to bypass the owner's validation.

A closure captures a lexical binding, not a snapshot of its value. Two callbacks from one call can deliberately share a `let` binding; a second call establishes a different binding. If a callback needs a snapshot of mutable data, a new binding to the same object is not a copy. The [compiler closure test](sources/dfmc/testing/compiler-tests.dylan) checks that writing through one closure affects its paired reader but not the reader from a second call.

**Dylan.** A constant binding prevents rebinding, not mutation of the object. A `constant slot` has no setter; it need not contain an immutable object. A slot's `= expression` is an init expression, evaluated when needed. `init-value:` supplies the same value on each initialization; `init-function:` can produce a fresh one. Instance storage and fresh initial *contents* are separate decisions:

```dylan
define class <batch> (<object>)
  constant slot batch-items :: <stretchy-vector> = make(<stretchy-vector>);
end class;
```

Correct for independent batches: each gets its own vector. Incorrect for that contract: `init-value: make(<stretchy-vector>)` shares one vector. Sharing is valid for a deliberately shared object; declare its owner and, if mutable, its synchronization. Test by changing one instance and observing the other.

Use `required-init-keyword:` when construction requires caller-supplied state, and a typed slot and appropriate default when it does not. An uninitialized slot is not an optional slot containing `#f`. Do not read it before initialization. Use the class's `make`/`initialize` protocol; `make` can select a concrete subclass, and a cooperative `initialize` method must preserve required next-method initialization. Avoid publishing a partially initialized instance or invoking an extensible callback that can observe it. Prefer an additional superclass only for a real substitutable protocol or mixin; verify initialization and precedence for the combined class. [DRM: Slots](https://opendylan.org/books/drm/Slots) and [instance creation](https://opendylan.org/books/drm/Instance_Creation_and_Initialization).

## Conditions and resources

**Conditions.** `signal` may return if the condition is handled; `error` does not return normally. Use the condition class and recovery behavior of the interface. Catch the narrowest condition that the operation knows how to handle. A `block` `exception` clause exits the protected body; it does not resume it at the signaling expression. Do not turn “incomplete read”, “end of stream”, “permission denied”, and an internal type error into the same `#f`. A broad handler MAY report an unexpected failure at an application or foreign boundary, but must not return ordinary success or discard actionable context. Preserve safe context such as source location or requested count; do not expose credentials or raw private input.

**Resources.** Define who owns each stream, lock, buffer, OS handle, or foreign allocation and when ownership transfers. A borrower MUST NOT close or free the owner's resource. For a resource acquired here, prefer the appropriate scoped operation. Otherwise arrange `block ... cleanup ... end` as soon as acquisition succeeds; nest acquisitions so a later failure releases earlier ones. `afterwards` is for normal completion and is not a substitute for `cleanup` on nonlocal exit.

```dylan
with-open-file (input = path, direction: #"input")
  read-line(input)
end with-open-file;
```

Here `with-open-file` comes from `file-system` in the `system` library and `read-line` from `streams` in `io`. The [file macro](sources/system/file-system/file-stream.dylan) returns the body's values and arranges closure. Returning `input` itself here for later reads is incorrect. A function *transferring* an open stream instead needs a caller that assumes the close obligation. Make double release impossible; define how a close/flush error is reported if work has already failed. [Finalization](documentation/source/library-reference/dylan/finalization.rst) can backstop an indefinite-lifetime proxy, not guarantee timely release, ordering, or durable output. **Check:** force an early exit and a failure after the first acquisition; observe closure and the condition received by the caller. See [DRM: Exception handling](https://opendylan.org/books/drm/Exception_Handling) and the [stream condition tests](sources/io/tests/streams.dylan).

## Macros

Use a function for ordinary eager computation. A macro is justified for syntax, binding, controlled evaluation, or scoped cleanup that a call cannot express as clearly. Specify which input forms are evaluated, when, in what order, and how often; state whether the body returns multiple values or permits nonlocal exits. A macro MUST preserve its advertised evaluation and binding behavior, including in a nested invocation. Keep introduced temporaries hygienic. Deliberate caller-visible bindings or capture are part of the macro's interface and need explicit syntax or documentation.

For example, the [`tabling` macro](sources/collections/table-extensions.dylan) accepts a class *expression*. These are template fragments, not standalone definitions:

```dylan
// Correct: the constructor uses the same class as the type constraint.
let table-class = ?class;
let t :: table-class = make(table-class);
```

```dylan
// Incorrect: the caller's expression is evaluated twice.
let t :: ?class = make(?class);
```

Hygiene alone does not prevent duplicate evaluation. The [macro test](sources/collections/tests/table-extensions.dylan) supplies `choose-class()` with a counter and checks both the count and the constructed table. For a binding macro also test a caller variable with the same spelling as a temporary; for a scoped macro test exit from the body. See [Dylan macro syntax and hygiene](documentation/source/articles/macro-system.rst).

## Concurrency

For every shared mutable invariant, identify the owner, the lock or atomic protocol, and the readers as well as the writers. `define thread variable` gives each thread a binding, but Open Dylan evaluates the initializer once. If each worker needs a private mutable object, allocate one per worker rather than mutating that shared initial value. A check and a later update are not atomic merely because each slot access appears simple. Prefer `with-lock` for ordinary critical sections: its [expansion](sources/dylan/thread-macros.dylan) arranges release on exit. When multiple locks are needed, specify one acquisition order. Avoid unbounded I/O and calls to unknown code while holding a lock; copy or detach the necessary state under the lock, then call out, unless the protocol specifically requires otherwise.

**Open Dylan notification protocol.** Protect the predicate and its update with the notification's associated lock. A notification reports a possible state change; it does not reserve an item for the woken thread. For an untimed consumer, let `items` be a deque and `ready` a notification whose lock protects it:

```dylan
with-lock (associated-lock(ready))
  while (empty?(items))
    wait-for(ready);
  end while;
  pop(items)
end with-lock;
```

An `if` in place of the `while` is incorrect: another consumer can take the item before this thread reacquires the lock. Producers update the predicate and notify under the same lock. For a timed wait, handle a false `wait-for` result and recheck the predicate; do not restart a full timeout forever. The notification timeout does not bound reacquiring the lock. Define shutdown as well as normal progress: wake waiters, release owned resources, and join workers where their lifetime belongs to the caller.

**Check:** exercise two consumers competing for one item, shutdown while waiting, and timeout. Coordinate the test with locks or notifications; a sleep is not evidence that a thread reached the desired state. For a lock-free primitive, review publication, ordering, and reclamation on each target before replacing the lock. See the [threads reference](documentation/source/library-reference/dylan/threads.rst) and `event-queue-pop` in the [DUIM event queue](sources/duim/sheets/event-queue.dylan).

## Trust and foreign boundaries

**Validate before acting.** Parsers, file readers, subprocess wrappers, and FFI entry points MUST validate external sizes, types, ranges, units, and authority before allocation, indexing, conversion, or side effects. Bound work or nesting according to the format and resource budget, not a guessed style constant. Distinguish bytes from characters and encoded length from element count. A type declaration or a debug-only assertion is not a check that untrusted bytes form a valid message.

For the half-open byte span above, `valid-byte-span?` first establishes `0 <= offset <= capacity`, then checks `0 <= count <= capacity - offset`. A test of `offset + count <= capacity` alone admits negative lengths and may overflow before the comparison. Check zero bytes at the end, one byte beyond it, negative values, and large representable counts. Do not assume unlimited precision for Open Dylan's ordinary [integers](documentation/source/library-reference/language-extensions/numbers.rst).

Keep untrusted data separate from commands and format strings. Select a trusted executable, pass arguments as data where supported, and explicitly disable shell interpretation when it is not required. **Target exception:** [Unix `run-application`](sources/system/unix-operating-system.dylan) defaults `under-shell?` to `#t`; [Win32](sources/system/x86-win32-operating-system.dylan) defaults it to `#f`. Do not treat turning off the shell as a portable guarantee of argument quoting: check the target's argument construction and the receiving program's option syntax. Test that an argument containing spaces arrives as one argument. Use a fixed format string with data arguments rather than using input as the format. For restricted filesystem operations, check the resolved target and account for links and replacement between check and use; a string prefix is not a containment check. Use only the permissions and inherited handles the operation requires.

**Foreign storage.** A C pointer is neither a Dylan ownership token nor proof of a valid range. State the allocator/deallocator pair, size in bytes or elements, alignment, nullability, encoding, and lifetime. Respect the C declaration's signedness and calling convention. Use `null-pointer?` for a C pointer, not `if (ptr)` to test for C `NULL`. A raw address of Dylan storage MUST NOT outlive its documented pin. In [`with-object-byte-storage`](documentation/source/library-reference/common-dylan/byte-storage.rst) the address is valid within the body; returning it or saving it for an asynchronous callback is incorrect. If C retains data, provide storage and a release protocol valid until C is finished. Likewise keep callback state alive until callbacks can no longer arrive. Define how failure crosses the ABI; do not assume Dylan conditions can unwind through arbitrary foreign frames.

**Check both sides.** Compare sizes, field offsets, alignment, and actual reads/writes against the target's C compiler, not two Dylan computations using the same metadata. See the paired [Dylan C-struct tests](sources/lib/c-ffi/tests/c-struct-tests.dylan) and [C layout witnesses](sources/lib/c-ffi/tests/c-struct.c). A pass on one pointer width or ABI is not evidence for another. The [C-FFI reference](documentation/source/library-reference/c-ffi/index.rst) describes the supported mappings.

## Architecture and performance

**Fix the first wrong result in its owning layer.** Preserve the public API, ABI, persisted formats, bootstrap path, and unaffected platforms unless a change to them is approved. Separate a compatible bug fix from an intentional change of contract. For the latter, identify consumers, an alternative, migration or rebuild steps, and a verification path before implementation. Update reference documentation and release notes for significant user-visible changes. A test-only export or an extra conversion in every caller often hides the real boundary defect.

| Change site | What to preserve | Evidence to check |
| --- | --- | --- |
| Shared library or platform implementation | Portable protocol, default values, partial results, platform-specific resource handling | Follow the selected LID. For example, compare a stream operation on generic, wrapper, and concrete streams with the [same contract tests](sources/io/tests/streams.dylan). |
| Compiler phase or diagnostic | Source location, severity and recovery; values, effects, evaluation order, and nonlocal control flow | Trace the input through the [compilation driver](sources/dfmc/management/compilation-driver.dylan). For a flow-graph rewrite use the [edit operations](sources/dfmc/flow-graph/utilities.dylan); check temporary generator/user links, environments and control-flow edges with the [invariant checker](sources/dfmc/flow-graph/checker.dylan) and a behavioral test. |
| Primitive or runtime representation | Signature, side effects, GC reachability, layout, calling convention, symbol names | Compare the [primitive model](sources/dfmc/modeling/primitives.dylan), selected [LLVM emitter](sources/dfmc/llvm-back-end/llvm-primitives-basic.dylan) or other back end, and runtime. An unused value does not imply a removable computation: the [dead-code pass](sources/dfmc/optimization/dead.dylan) consults effects. Check foreign users and the debugger's [tag readers](tools/lldb/dylan/accessors.py) and [name mangling](tools/lldb/dylan/mangling.py) where affected. |
| Database or build boundary | Old readers and writers, invalidation, clean and incremental builds, seed compiler compatibility | Trace the [database version](sources/dfmc/namespace/library-description.dylan) and [incompatible-database handlers](sources/project-manager/projects/implementation.dylan). Offer a compatible read, migration, or deliberate invalidation. A compiler needing its own new feature to build needs a staged bootstrap path; see [BUILDING.rst](BUILDING.rst). |

**Performance claims require evidence.** Name the workload, baseline, target, compiler/back end, and observable metric. Compare like inputs, check equal results, repeat enough to expose variation, and distinguish compile time, run time, allocation, and code size. Inspect the data structure and algorithm first: repeated indexing into a list or concatenating an ever-growing sequence may do repeated traversal or copying. Prefer iteration or a builder when it preserves the contract; measure before claiming a win. [Common Dylan `join`](sources/common-dylan/common-extensions.dylan) accounts for result size and type; the [lexer comparison harness](tools/tests/lexer-ab.py) checks which compiled library is actually measured.

Do not replace safe access with unchecked access, specialize an open protocol away, or declare a primitive side-effect-free to improve a benchmark. A fast path needs an established precondition, a correct path for other inputs, and tests at the boundary. Open Dylan [inlining adjectives](documentation/source/library-reference/language-extensions/inlining.rst) affect cross-library compilation; clients may need rebuilding when an exported inlined definition changes. Small source text or an `inline` adjective is not a timing result.

## Tests and review

**Test observable behavior.** For a defect, isolate an input that fails for the stated reason before the fix and passes after it. Add a nearby valid case that must not regress. If reproduction is blocked, identify the missing evidence; do not describe a hypothesis as a verified cause. Use the component's harness. Prefer assertions about values, result count, state, order, and the specific condition over “did not crash” or a diagnostic substring. For example, these [Testworks](sources/dfmc/reader/tests/literal-test-suite.dylan) checks distinguish a valid token's value and class from a malformed token's condition:

```dylan
verify-literal(read-fragment("#b10"), 2, <integer-fragment>);
assert-signals(<invalid-token>, read-fragment("#b2"));
```

Select cases by failure mode: a stored `#f` versus a miss, empty versus partial I/O, two competing methods, a callback that exits, or a mutable argument retained by the caller. For compatibility, test through the exported module, not just the helper that changed. Verify test reachability: source in the [test LID](sources/dfmc/reader/tests/dfmc-reader-test-suite.lid), suite loaded, and [test application](sources/dfmc/reader/tests/dfmc-reader-test-suite-app.dylan) actually run. With a suitable compiler and populated dependencies, a focused Unix-shell example from the repository root is:

```sh
cd sources && dylan-compiler -build dfmc-reader-test-suite-app && _build/bin/dfmc-reader-test-suite-app
```

Use the equivalent selected target for the component under change. The [library aggregate](sources/testing/libraries-test-suite/libraries-test-suite.dylan) does not include the reader or C-FFI suites. Its [CI job](.github/workflows/libraries-test-suite.yml) uses an installed release and excludes benchmarks. To verify new code generation, build the example with a compiler containing the change; [bootstrap checks](.github/workflows/bootstrap.yml) answer a different question. For a documentation-only change, check rendering, links, examples, and diff scope; a bootstrap build is not a Markdown check.

**Generated and agent-written code.** A generated artifact and a proposed source patch are different things. For a marked artifact, change the input or generator and reproduce the output according to the owning subsystem; see the [Win32 binding generation notes](sources/win32/win32-common/how-to-generate.text). Preserve required names and notices rather than hand-formatting the generated bindings. When regeneration is not possible, report the constraint; do not pass off a hand edit as generated output. For a proposed patch, regardless of author, use these rejection tests:

| Reject a patch that… | Require instead |
| --- | --- |
| Invents a binding, keyword, import, dependency, or platform capability because the spelling looks plausible | Find its declaration, the export/import chain and the selected implementation; compile the real client when possible. |
| Translates another language's truth test, equality, single dispatch, or single return value literally | Try an empty but true object, equal nonidentical data, a second specializer, and a caller receiving secondary values, as applicable. |
| Duplicates macro operands, ignores a replacement collection, or aliases a mutable default | Use a counting expression, a list method that returns a new object, or two independently constructed instances. |
| Adds a catch-all, fallback success, `#all-keys`, unchecked operation, or unnecessary public helper to make a test pass | Recover the intended failure or extension contract. Assert the specific condition or result at the existing boundary. |
| Clones a subsystem, changes unrelated files, weakens assertions, or reports a check that did not run | Make the smallest owning change; inspect the actual diff and runner. Separate observed passes, failures, and unrun targets. |

**Review exit:** identify the binding and target changed; state what a caller can now observe; inspect the implementation, tests, documentation, and unintended changes. Report the checks actually performed and material limits (platform, back end, bootstrap stage, or unavailable dependency). An editor's indentation, a plausible snippet, and a clean diff are not evidence that a Dylan program executed correctly.
