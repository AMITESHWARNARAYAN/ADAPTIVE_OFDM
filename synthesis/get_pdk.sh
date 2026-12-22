#!/bin/bash
set -e
mkdir -p synthesis/pdk
CID=$(docker create openroad/orfs:latest)
docker cp "${CID}:/OpenROAD-flow-scripts/flow/platforms/sky130hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib" synthesis/pdk/
docker rm "${CID}"
ls -lh synthesis/pdk/sky130_fd_sc_hd__tt_025C_1v80.lib
