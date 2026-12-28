(defpackage #:cl-workflows
  (:use #:cl)
  (:import-from #:dagger #:->))
(in-package #:cl-workflows)

(dagger:defmodule cl-workflows)

(defun version ()
  (lisp-implementation-version))

(defun environment ()
  "An empty container with the bundled Lisp runtime and an isolated ASDF registry."
  (-> (dagger:container)
      (dagger:with-directory "/opt/miser" (dagger:subdirectory (dagger:module-source) "miser"))
      (dagger:with-workdir "/src")
      (dagger:with-env-variable "HOME" "/tmp")
      (dagger:with-env-variable "CL_SOURCE_REGISTRY" "/src/")))

(defun with-systems (base systems)
  (-> base
      (dagger:with-directory "/systems" systems)
      (dagger:with-env-variable "CL_SOURCE_REGISTRY" "/src/:/systems//")))

(defun check (source)
  (-> (environment)
      (dagger:with-directory "/src" source)
      (dagger:with-exec '("/opt/miser/miser" "check.lisp"))
      dagger:stdout))

(defun check-with-systems (source systems)
  (-> (environment)
      (with-systems systems)
      (dagger:with-directory "/src" source)
      (dagger:with-exec '("/opt/miser/miser" "check.lisp"))
      dagger:stdout))

(defun build (source systems)
  "Build the hello executable from the ASDF project and the resolved OCICL tree."
  (-> (environment)
      (with-systems systems)
      (dagger:with-directory "/src" source)
      (dagger:with-exec '("/opt/miser/miser" "build.lisp"))
      (dagger:file "/src/hello")))

(dagger:register 'version () :string)
(dagger:register 'environment () :container)
(dagger:register 'check '((source :directory)) :string)
(dagger:register 'check-with-systems '((source :directory) (systems :directory)) :string)
(dagger:register 'build '((source :directory) (systems :directory)) :file)
