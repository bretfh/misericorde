(defpackage #:dagger.api
  (:use)
  (:documentation "Schema-generated operations, qualified by the receiver type."))

(defpackage #:dagger
  (:use #:cl)
  (:import-from #:st-json #:jso #:getjso #:write-json-to-string #:read-json)
  (:export #:-> #:->> #:query #:with-session
           #:dagger-error #:session-error #:query-error #:exec-error
           #:http-status #:error-messages #:exec-stderr #:exec-exit-code
           #:container #:from #:with-exec #:with-directory #:with-workdir
           #:with-env-variable #:stdout #:stderr #:exit-code #:id #:sync
           #:host-directory #:host-file #:module-source #:empty-directory
           #:subdirectory #:entries #:file #:with-file #:with-new-file
           #:contents #:digest #:cache-volume #:with-mounted-cache
           #:with-mounted-directory #:import-image #:export-file #:export-directory
           #:register #:defmodule #:dispatch #:generate))
(in-package #:dagger)
(defmacro -> (value &rest forms)
  "Insert the previous value as the first argument of each call."
  (reduce (lambda (x f) (if (consp f) `(,(car f) ,x ,@(cdr f)) `(,f ,x)))
          forms :initial-value value))

(defmacro ->> (value &rest forms)
  "Insert the previous value as the last argument of each call."
  (reduce (lambda (x f) (if (consp f) `(,@f ,x) `(,f ,x)))
          forms :initial-value value))

