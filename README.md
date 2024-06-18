# XFlow

## Qubes OS Disposable Environment Setup

* Open `Qube Manager`
* Clone `default-dvm` as `dispenv-xflow`
* Edit `default-dvm` settings and make debian the template
* Under `templates`, start `dispenv-xflow` and open terminal
* In terminal run `ssh-keygen` then login to github and add the ssh key
* Run `git config --global user.name '<Username>'
* Run `git config --global user.email '<Username>'
* Copy the contents of `xflow/dispenv-start.sh` to `~/dispenv-start.sh`

## Overview

See `design/purpose.md` for high level overview of project.
