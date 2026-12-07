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

Point reviewers to a regression test or CI check when it helps them verify the
change. Keep local setup details, command logs, and lists of builds run or
skipped out of the description. Mention a platform constraint, compatibility
change, or required rebuild when it affects users.
