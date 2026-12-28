(require "asdf")
(asdf:load-system "hello")
(miser-exe:save-executable "/src/hello" :toplevel 'hello:main :level 0)
