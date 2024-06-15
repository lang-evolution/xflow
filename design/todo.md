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

## FPGA - Coordinator (Server)

* Compile the app with Zig, but generate machine code that the OrangeCrab FPGA uses
* Use Verilator during development
* Use Verilog proofs
* Handle migrations from the start

## Client GPU compute and peer to peer storage

* Use WebGL on the client to perform joins
* Every client stores the whole database
    but only the parts they have access to are unencrypted
* Only 100 pages of records are stored on the clients, the rest are archived on the server
* If a client cannot find another client that is fully updated (it will ask the server for the hash of the
    latest database state) it will load the newest data from slow storage on the server (SD card)
    Since loading this data is expensive, the client needs to do proof of work (tevador/RandomX)
