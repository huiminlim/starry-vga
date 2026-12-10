#!/usr/bin/env bash
# Lint check of the Verilog sources.
#   1. Verilator with all warnings on (-Wall). The waivers are in tools/lint.vlt.
#   2. No tab characters and no trailing spaces in the source files.
# Usage: tools/lint.sh
set -euo pipefail
cd "$(dirname "$0")/.."

TOP=$(python3 -c "import yaml; print(yaml.safe_load(open('info.yaml'))['project']['top_module'])")
SOURCES=$(python3 -c "import yaml; print(' '.join('src/' + f for f in yaml.safe_load(open('info.yaml'))['project']['source_files']))")

echo "Top module: $TOP"
echo "Sources: $SOURCES"

echo "== Verilator lint =="
verilator --lint-only -Wall --top-module "$TOP" -Isrc tools/lint.vlt $SOURCES
echo "Verilator: no warnings."

echo "== Whitespace =="
if grep -nP '\t| +$' $SOURCES; then
  echo "Found tab characters or trailing spaces in the lines above."
  exit 1
fi
echo "Whitespace: OK."
