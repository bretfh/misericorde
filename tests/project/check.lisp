(require "asdf")
(asdf:load-system "example")
(assert (equal (example:message) "explicit dependency"))
(write-line "ASDF dependency loaded")
