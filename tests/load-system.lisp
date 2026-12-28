(require "asdf")
(asdf:load-asd (truename "misericorde.asd"))
(asdf:load-system "misericorde/sdk")
(assert (equal 42 (dagger:-> 40 1+ 1+)))
