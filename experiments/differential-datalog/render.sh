#!/bin/bash
#
(cd render_app/front/ && python3 -m http.server) & 
ddlog -i render.dl && (cd render_app && cargo run)
