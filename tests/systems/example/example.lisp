(defpackage #:example (:use #:cl) (:export #:message))
(in-package #:example)
(defun message () "explicit dependency")
