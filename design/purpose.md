# REQ-purpose

"XFlow" is short for ExecutionFlow.

The purpose of this project is to create a revolutionary new
computation architecture that is based on dataflows and incrementalized graph computation, along
with mathematical proofs all the way up.

The new programming language that will run on this architecture will be called LXFlow. The
"L" in the name standing for language.

This project draws inspiration from:

* Frank Mcsherry's Timely Dataflow (Dataflows + Incrementalized Graph Computation)
* SELinux (Proofs)
* Zig (Compile Time Execution)
* ZipCPU (CPU Architecture + Verification)
* Zach Daniel's Ash (High level Data Model + Relationships)
* Phoenix Framework
* Firebase
* RXJS

## Why a new system?

XFlow, as the name suggests, is all about the flow of data through an application.
Conventional applications operate on a pull based model, requesting new data
when they think something might have changed. Products like Firebase and RethinkDB are
a step in the right direction because they operate on a push based system. After a client
subscribes to a datastream, they receive fresh data every time something has changed.
However, systems like Firebase still have the inefficiency and added complexity of subscriptions within subscriptions,
along with other major downsides (like type unsafety, lack of query language expressivity, etc...).
The core problem is that there exists a mix of a push based system (the database)
and a pull based system (the language the web app was written in).
What is needed is a unified system that is aware of relationships between data.
The XFlow system will have a high level overview of everything that happens within an app and therefore be able
to combine everything into a single subscription.

This new system provides various tangible benefits. First of all, data never becomes stale.
Second, application logic is simplified because the logic to determine what changed is no longer needed.
Third, realtime apps like chat apps are trivial to implement.
Fourth, data transmission as well as re-rendering are more efficient due to fine grained knowledge of what changed.


## Question: What should the Scope of the Project be?

### Smallest

Create New:

* Fullstack Framework

Use Existing:

* Rust
* Differential Datalog
* Browser - HTML + CSS

Benefits: Quickest to Implement, Satisfies "Why a new system?"

Downsides: Differential Datalog compiles slowly, Migrations

### Medium

Create New

* Compiler / Interpreter for Differential Datalog
* Migration System for Differential Datalog
* Fullstack Framework

Use Existing:

* Syntax for Differential Datalog
* Browser - HTML + CSS

Benefits: Migrations, Faster compile time of Differential Datalog

Downsides: Differential Datalog will still need to mix in some pull-based (ie. conventional) code

### Largest

Create New:

* Execution Architecture through manually configuring TinyFPGA / OrangeCrab (wire by wire)
* Ethernet + IPV4 + Display + Keyboard + Mouse Driver
* New Theory / Formalization based on Timely Dataflow
* Language - Proof System, Dependant Types, Compile Time Execution, Relationships, Query System,
   Compiles to FPGA Configuration
* Rendering Engine - Based on FlexBox
* Server and Client Machines

Use Existing:

* TinyFPGA or OrangeCrab (x2 - one Server, one Client)
* Ethernet Cable to connect Server and Client Machines
* VGA Cable + Display

Benefits: Fun!!!, Complete Control, Extreme Efficiency, High Security, Completely Push Based

Downsides: Incredible amount of work / learning required
