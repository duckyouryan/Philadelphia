#!/bin/sh
set -e
cd "$(dirname "$0")"
make all
preset="${1:-../Resources/Presets/03-SolarSystem.plist}"
for tool in stability merges moons belt gravity-bench thread-bench predict-bench; do
	echo "== $tool"
	./bin/$tool "$preset"
done
