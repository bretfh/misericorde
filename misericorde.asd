(asdf:defsystem "misericorde"
  :description "Lazy Dagger client for Common Lisp"
  :serial t
  :components ((:file "vendor/st-json/st-json")
               (:file "src/package")
               (:file "src/session")
               (:file "src/schema")
               (:file "src/client")
               (:file "src/operations")))

(asdf:defsystem "misericorde/sdk"
  :description "Common Lisp SDK for Dagger"
  :depends-on ("misericorde")
  :components ((:file "src/sdk")))
