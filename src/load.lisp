(dolist (path '("../vendor/st-json/st-json.lisp" "package.lisp" "session.lisp"
                "schema.lisp" "client.lisp" "operations.lisp" "sdk.lisp"))
  (load (merge-pathnames path *load-truename*)))
