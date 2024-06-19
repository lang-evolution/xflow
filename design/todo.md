# SPC-todo
partof: REQ-purpose
###

* incremental match that also takes into account primariness
and only returns the new values - for every for loop - make all variables traceable /
every variable is a reference to another query - or completely static
this store is global - for loops with the same values are shared across users

* rewrite the renderer
* don't use id for rendering
* add 128 bit integers
* add variable length strings
* persistence
* "non-destructive" migrations
* git integration
* state branching - preview / migration preview - (in memory only)
    Migrations never edit existing data
* handle variable redefinition (not shadowing, redefinition in the same level)

## Preprocessor

* Rules with aggregate fields require all non-aggregate fields to be primary keys
* aggregate fields cannot have nested aggregate functions
* allow for dependant variables

## Ideas

* Proofs on fixed length arrays
* Fuzzing
* Counterexample "CounterMe" finder on fixed length arrays
* all pagination is by time, so we never need to sort
* if you want to sort not by time, all data indexes are loaded onto the client
* offload computation onto the client's gpu
* archive records that are always last when sorting, but keep the state of the reducers
    * archived records are only used during migrations
    * only allow sorting by non-reduced values
    * archive inputs prior to joining
    * records that can be sorted ascending and descending can be handled
        by storing X first and X last items
* add peer to peer storage
* optimize nested for loop queries
* optimize session specific data
