How to Contribute
=================

The `Open Dylan Hacker's Guide <https://opendylan.org/hacker-guide/>`_ covers
forking the repository, choosing a branch, building and testing changes, and
following the project's code style. The `guide in this checkout
<documentation/source/hacker-guide/index.rst>`_ also suggests where to start.

Opening a pull request
----------------------

Keep each pull request focused on one change. Give it a short title that names
the change, such as ``Reorganize the C-FFI test suite``.

Start the description with ``## Summary``. Explain what changes for users,
callers, or contributors and why. For a bug fix, give the smallest example that
shows the problem and describe its behavior before and after the fix.

Report the check that demonstrates the result. Name the platform or compiler
backend when it affects the outcome. Link to CI for detailed logs and mention
any relevant check that could not run and why. Call out compatibility changes,
required rebuilds, or release implications when they affect users. Omit empty
sections and routine checklists.
