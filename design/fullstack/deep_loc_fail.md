# SPC-deep_loc_fail
partof: REQ-purpose
###

The various attempts to create a recursive LOC applyer failed.

This is in part because @typeInfo cannot handle recursive structs (for now).

Also, the various attempts' failures boil down to this:

`@Type` deep copies structs but we need to do pointer manipulation to update
references to recursive fields in place.
