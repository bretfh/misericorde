# Misericorde

Write [Dagger](https://dagger.io) workflows in Common Lisp. A build step is a
function, a pipeline is function calls, and the same code runs on your machine
and in CI.

```lisp
(defpackage #:hello-ci
  (:use #:cl)
  (:import-from #:dagger #:->))
(in-package #:hello-ci)

(dagger:defmodule hello-ci)

(defun check (source)
  "Run the project's tests in a clean container."
  (-> (dagger:container)
      (dagger:from "debian:bookworm-slim")
      (dagger:with-directory "/src" source)
      (dagger:with-workdir "/src")
      (dagger:with-exec '("sh" "run-tests.sh"))
      dagger:stdout))

(dagger:register 'check '((source :directory)) :string)
```

```sh
tools/module hello-ci hello-ci.lisp build/modules/hello-ci
dagger api call -m ./build/modules/hello-ci check --source=./my-project
```

## What you get

- **The whole Dagger API**, generated from its schema into `dagger.api`, with
  short names in `dagger` for everyday steps.
- **Lazy pipelines.** Containers, files and directories are descriptions until
  you ask for a result, so Dagger can cache every step.
- **Modules from plain functions.** `dagger:register` gives a function its
  types. Its docstring becomes its help.
- **Small, self-contained modules.** Each one carries its own Lisp runtime,
  [Miser](https://github.com/coalton-lang/miser). Nothing else to install.
- **Real conditions.** A failed command signals `dagger:exec-error` with its
  exit code and error output.

## Requirements

Linux on x86-64 and Dagger 1.0 with a running engine. The first build downloads
Miser and checks it against a pinned checksum.

## Use it from a running Lisp

Load the `misericorde` system and run your program under
`dagger api with-session`.

```lisp
(dagger:with-session ()
  (dagger:-> (dagger:container)
             (dagger:from "debian:bookworm-slim")
             (dagger:with-exec '("uname" "-a"))
             dagger:stdout))
```

## Learn more

[examples/cl-workflows.lisp](examples/cl-workflows.lisp) builds and tests an
ASDF project whose libraries are pinned with
[ocicl](https://github.com/ocicl/ocicl). `tools/check` runs the tests, and
`tools/check live` runs them against an engine.
