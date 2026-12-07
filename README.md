# Open Dylan

Open Dylan provides a compiler and libraries for the
[Dylan programming language](https://opendylan.org/books/drm/Title).

## Build and run Hello World

Use Bash on Unix and an unpacked Open Dylan binary release from 2025.1 or later.
For downloads and Windows setup, see [Install Open Dylan](https://opendylan.org/download/).

Add the release's `bin` directory to `PATH` in your Bash session. Replace
`/path/to/opendylan` with the full path to the unpacked release.

```bash
export PATH="/path/to/opendylan/bin:$PATH"
```

Make sure `git` is on `PATH` for the package manager. Choose a writable directory
that is outside any Dylan workspace and does not already contain `hello-world`.
Run the following commands there to create, build, and run the project.

```bash
deft new application --simple hello-world &&
  cd hello-world &&
  deft build --all &&
  _build/bin/hello-world
```

The program prints a greeting. The first build compiles the libraries the program
uses. Later builds can reuse the files in the project's `_build` directory.

## Documentation and community

- [Command-line getting-started guide](https://opendylan.org/getting-started-cli/index.html)
- [Dylan community and support](https://opendylan.org/community/)
- [Open Dylan website](https://opendylan.org/)

## Contribute to Open Dylan

- [Build the compiler and IDE from source](BUILDING.rst)
- [Open Dylan Hacker's Guide](https://opendylan.org/hacker-guide/)
- [Library test workflow](https://github.com/dylan-lang/opendylan/actions/workflows/libraries-test-suite.yml)
- [License terms](License.txt)
