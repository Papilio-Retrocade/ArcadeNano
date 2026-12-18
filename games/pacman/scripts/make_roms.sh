#!/bin/bash
# usage: make_roms.sh <folder with pacman.zip contents (pacman.6e ... 82s126.4a)>
# Writes src/roms/*.v. The ROM files are never committed (.gitignore).
set -e
src="$(cd "$1" && pwd)"; here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$here/../src/roms"
cd "$src"
for i in pacman.5e pacman.5f pacman.6e pacman.6f pacman.6h pacman.6j 82s123.7f 82s126.1m 82s126.3m 82s126.4a; do
  python3 -I "$here/bin2v.py" "$i" > /dev/null
done
mv ./*.v "$here/../src/roms/"
