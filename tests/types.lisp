(defpackage #:type-checks (:use #:cl))
(in-package #:type-checks)
(dagger:defmodule type-checks)

(defun prefix-names (names prefix)
  (mapcar (lambda (name)
            (if (eq prefix :null) name (concatenate 'string prefix name)))
          names))

(dagger:register 'prefix-names '((names (:list :string)) (prefix (:optional :string))) '(:list :string))
