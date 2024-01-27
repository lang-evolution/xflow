# SPC-scope_smallest
partof: REQ-purpose
###

# Installing Differential Datalog

* `wget https://github.com/vmware/differential-datalog/releases/download/v1.2.3/ddlog-v1.2.3-20211213235218-Linux.tar.gz`
* `tar -xf <downloaded_file>
* Add to `./bashrc`: `export DDLOG_HOME=/path/to/differential-datalog`
* Add to `./bashrc`: `export PATH=$PATH:/path/to/differential-datalog/bin`

# Running Hello World DDlog

* `cd scope-smallest`
* `./hello_world.sh`

# Running Render DDlog

* `cd scope-smallest`
* `./render.sh`

Open (`http://localhost:8000`)[http://localhost:8000] in the browser
