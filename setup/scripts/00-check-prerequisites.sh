#!/usr/bin/env bash
# Checks that every tool is installed and Docker has enough memory and CPU.
set -u

ok=true
for tool in docker kind kubectl helm curl jq; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "[ok]      $tool"
  else
    echo "[missing] $tool"
    ok=false
  fi
done

if ! docker info >/dev/null 2>&1; then
  echo "[missing] Docker is installed but not running. Start Docker Desktop and run this again."
  exit 1
fi

cpus=$(docker info --format '{{.NCPU}}')
mem_gb=$(( $(docker info --format '{{.MemTotal}}') / 1024 / 1024 / 1024 ))
echo "Docker has $cpus CPUs and ${mem_gb} GB memory."
if [ "$cpus" -lt 4 ] || [ "$mem_gb" -lt 7 ]; then
  echo "[low]     Give Docker at least 4 CPUs and 8 GB memory (Docker Desktop > Settings > Resources)."
  ok=false
fi

$ok && echo "All good." || { echo "Fix the items above, then run this again."; exit 1; }
