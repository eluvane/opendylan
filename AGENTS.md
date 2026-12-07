# Working on Open Dylan

Make the smallest change that fixes the problem in the component that owns it. Include the
tests and documentation needed to show that the fix is correct.

This guide applies throughout the checkout. Read any nearer `AGENTS.md`, subsystem README,
and build notes first. More specific instructions govern their subtree.
Follow the [Open Dylan coding standard](CODESTYLE.md) when writing or reviewing changes
to Dylan code.

## Establish the scope and contract (required)

1. Run `git status --short` and inspect staged, unstaged, and untracked work. Preserve
   existing changes. If they conflict with the task, ask how to proceed. Check
   [`.gitmodules`](.gitmodules) before editing a bundled library. Its source may belong to a
   separate repository. Advance a submodule pin only if the task calls for it.
2. Find the library that builds on the affected target. In `sources/registry/`, platform
   entries take precedence over `generic`. For example, `sources/registry/x86_64-linux/io`
   selects `sources/io/unix-io.lid`, and `sources/registry/x86-win32/io` selects
   `sources/io/win32-io.lid`. Read the selected LID and any base LID. Preserve the order
   of `Files:` entries because it controls initialization. When adding a file, check native
   source lists and other platform LIDs. See the [LID format](documentation/source/library-reference/lid.rst)
   and [registry lookup order](documentation/source/getting-started-cli/source-registries.rst).
3. Read the source file's `Module:` header and the corresponding `define library` and
   `define module`. Follow `use`, `import:`, `create`, `export`, and re-exports to the
   binding and its clients. `sources/collections/library.dylan` contains both public
   modules and an implementation module. DUIM also uses separate files such as
   `sources/duim/sheets/module.dylan`. Determine visibility from the declarations and keep
   private helpers private when adding tests.
4. Read the nearest callers, tests, and documented contract. For a bug, try to reproduce
   it before editing and trace a failing input to the first wrong result. If reproduction
   is blocked, report the evidence and the missing check. Report a cause only if the
   evidence supports it. If a constraint is unclear, consult the file's history, for
   example with `git log -5 -- sources/io/streams/stream.dylan`.
   Treat [OVERVIEW.txt](OVERVIEW.txt) and the [historical compiler internals](documentation/source/hacker-guide/compiler/old/internals.rst)
   as leads. Verify them against the current source and build files.

Preserve the public API and ABI, data formats, bootstrap compatibility, and behavior on
other platforms unless the approved change explicitly revises them. Keep unrelated
modernization, formatting, renaming, dependency updates, and speculative refactors out of
the change.

Preserve source headers, authorship, copyright, license, and warranty notices.
[License.txt](License.txt) includes component-specific terms. Retain historical comments and
workarounds during cleanup. Update comments that become inaccurate. Add a comment only to
explain an invariant, constraint, or non-obvious choice. For generated code, find the input
and generator before editing the output.

## Get architectural agreement before changing a contract (required)

A fix that restores the existing contract can proceed without a redesign. For each kind
of change below, identify the affected consumers, a compatible alternative or why none
works, the migration or rebuild path, and how to test the change. Stop and ask if the
decision lacks approval. Disclose every incompatible change.

- **Language or public API.** Covers new language semantics, exports, or extension points,
  and changes to dispatch, sealing, accepted arguments, result types, or error behavior.
  Check the Dylan Reference Manual and the status of relevant
  [Dylan Enhancement Proposals](documentation/source/proposals/). A proposal becomes a
  language requirement only if the project adopts it. Small patches may need no proposal under
  [DEP 1](documentation/source/proposals/dep-0001-dep-process.rst).
- **Compiler or runtime ABI.** Covers new phase contracts, primitive signatures, or effect
  assumptions, and changes to object layout, tags, GC, calling conventions, FFI layout, or
  symbol mangling. Trace producers and consumers across the model, emitters, runtime, and
  foreign callers. Include debugger consumers. In the LLDB integration,
  `tools/lldb/dylan/accessors.py` reads object tags and `tools/lldb/dylan/mangling.py`
  constructs symbol names.
- **Persisted or exchanged formats.** Check both writer and reader. For compiler databases,
  trace `$dfmc-dood-version` in `sources/dfmc/namespace/library-description.dylan` and the
  incompatible-database handlers in `sources/project-manager/projects/implementation.dylan`.
  Specify how to read, migrate, or invalidate old data, including data in existing build
  directories.
- **Library, build, or platform boundaries.** Covers new cross-library dependencies,
  protocols moving between libraries, changes to registry defaults, dropped targets, and
  changes to the bootstrap seed, toolchain requirements, or build stages. The compiler
  sources must still build with the seed compiler. Provide a staging plan if building the
  compiler requires a feature that the same compiler introduces.

## Implement in the owning layer (recommended)

- **Dylan libraries.** Start in `sources/dylan/`, `sources/common-dylan/`, or the affected
  library. Look for an existing generic function and its specialized methods before adding
  an abstraction or a type switch. In `sources/io/streams/stream.dylan`, `stream-direction`
  is open and `stream-direction-setter` is sealed. Callers may depend on specializers,
  `next-method()`, keywords, multiple return values, and signaled conditions. Check each of
  these before changing the implementation. For an OS or GUI issue, compare the shared
  protocol with the selected implementation before changing portable code. Examples include
  `sources/duim/gtk/` and `sources/duim/win32/`.
- **Compiler.** Use `sources/dfmc/management/compilation-driver.dylan` to locate the phase.
  Distinguish reading and macro expansion, modeling and conversion, type inference
  (`typist`), optimization, and target emission. For a DFM flow-graph rewrite, use the edit
  operations in `sources/dfmc/flow-graph/utilities.dylan` and inspect
  `sources/dfmc/flow-graph/checker.dylan`. Preserve temporary generator/user links, lexical
  environments, and control-flow links. `git show acd0c076a` illustrates the bookkeeping
  required to delete a loop merge. For diagnostics, trace the condition, source
  location, severity, and recovery in `sources/dfmc/conditions/`. A serious warning may
  deliberately let compilation continue.
- **Code generation and runtime.** Trace a primitive from `sources/dfmc/modeling/` to the
  selected back end and the runtime it uses. `sources/dfmc/back-end-implementations/` includes
  C and LLVM. The HARP variant also includes the x86 code generator. Check the target's
  LID to identify the affected implementations. The native runtime is in `sources/lib/run-time/`,
  the LLVM runtime generator is in `sources/app/llvm-runtime-generator/`, and the debugger
  is in `sources/runtime-manager/`.
- **Dylan style.** Follow nearby definitions, including signature layout and `end` words.
  For new Dylan code, the [Hacker's Guide](documentation/source/hacker-guide/index.rst) specifies
  two-space indentation without tabs and points to the
  [Dylan Style Guide](documentation/source/style-guide/index.rst). Use names such as
  `lower-case-names`, `<class>`, `$constant`, `*module-variable*`, `predicate?`, and `mutator!`
  as appropriate. The style guide records disagreements. Apply its guidance to new code
  and keep existing formatting outside the change.

## Verify the change and report the limits (required)

### Run the relevant tests

Use the subsystem's own harness. Start with the narrowest check that executes the changed
code, then widen it for affected consumers. Add or update a focused test for changed behavior.
For each bug fix, add or update a regression test that fails before the fix and passes after it.
Cover a related case that must still work.

For a Testworks suite, check that its LID includes the test and that the runner reaches it.
The [reader literal tests](sources/dfmc/reader/tests/literal-test-suite.dylan) check values and
specific conditions. For FFI layout, verify both sides of the boundary, as in the
[Dylan C struct tests](sources/lib/c-ffi/tests/c-struct-tests.dylan) and their
[C counterparts](sources/lib/c-ffi/tests/c-struct.c). Do not obtain a pass by weakening
assertions, silencing diagnostics, or skipping a failing target.

With a suitable `dylan-compiler` on `PATH` and the required submodules populated, run the
relevant example in a Unix shell. Start in `sources/` so the compiler sees this checkout's
registry.

Build and run the [focused reader test application](sources/dfmc/reader/tests/dfmc-reader-test-suite-app.lid).

```sh
dylan-compiler -build dfmc-reader-test-suite-app &&
  _build/bin/dfmc-reader-test-suite-app
```

Build and run the library aggregate as in the
[Ubuntu and macOS library test workflow](.github/workflows/libraries-test-suite.yml).

```sh
dylan-compiler -build -jobs 3 libraries-test-suite-app &&
  _build/bin/libraries-test-suite-app --run=libraries-test-suite --tag=-benchmark
```

The [library aggregate's suite list](sources/testing/libraries-test-suite/libraries-test-suite.dylan)
excludes the reader and C-FFI. The CI command excludes benchmarks. Use a separate
measurement to assess performance. To test code generator output after a change, build
the test application with a compiler that contains the change.

### Verify bootstrap and core changes

A bootstrap build requires a released compiler, recursive submodules, and native
dependencies. See the [build instructions](BUILDING.rst) and the
[bootstrap workflow](.github/workflows/bootstrap.yml). Ubuntu CI runs `./autogen.sh`,
`./configure`, `make`, and then `make check` from the root. In `Makefile.in`, `check`
depends on stage 3 and loads the libraries listed in `TEST_LIBS`. `make check-environment`
is a separate target. For Windows, follow the procedure in the build instructions and
[Windows release build script](build/windows/build-release.bat). Scope each test result to
the platform tested.

### Update and check documentation

When the user-facing contract changes, update `documentation/source/library-reference/` or
the relevant guide. Follow nearby reStructuredText and Dylan-domain markup. Record
significant user-visible changes in `documentation/source/release-notes/` and state any
incompatibilities. For example, `git show f674fb172` pairs the `join` return-type change with its
tests and reference text.

For Sphinx changes, run `make html` from `documentation/` with the
[documentation build dependencies](documentation/README.rst), as in the
[documentation workflow](.github/workflows/build-documentation.yml). For a root Markdown
edit, check paths and links without starting a compiler build.

### Review the diff and report results

Inspect `git diff`, `git diff --cached`, new files, and `git status --short`. Run
`git diff --check`. Account for each hunk, including tests and documentation. In your
handoff to the requester, report what changed, the exact checks and their outcomes, and
any relevant platform, back end, or bootstrap stage left untested. Distinguish failed,
blocked, and unrun checks. Report only conventions, support claims, and results backed
by evidence.

When writing a pull request, follow [the contributor guide](CONTRIBUTING.rst). Explain
what reviewers need to know about the change. Keep local setup, commands, test logs, and
lists of builds run or skipped in the handoff to the requester.
