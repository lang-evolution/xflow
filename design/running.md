# SPC-running
partof: REQ-purpose
###

# Setup

* Install Zig Lang
* `zig build test`
* or:
* `nodemon -e zig -x 'zig build test'`
* or:
* `nodemon -e zig,xfl,html -x 'zig test src/Parser.zig --test-filter relation'`
* or:
* `nodemon -e zig,xfl -x 'cat src/parser_examples/bugged.xfl | zig build run'`
