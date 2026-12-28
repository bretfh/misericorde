(defpackage #:hello (:use #:cl) (:export #:main))
(in-package #:hello)

(defun main ()
  (format t "Hello, ~{~A~^ ~}!~%"
          (alexandria:ensure-list (or (miser-sys:program-arguments) "world"))))
