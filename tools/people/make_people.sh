#!/bin/sh
# Builds the characters into assets/people. Needs gcc, git, pip install bpy numpy scipy opencv-python-headless
# usage: ./make_people.sh hero guard ...   (no names = everyone; several minutes each)
set -e; cd "$(dirname "$0")"
[ -d makehuman ] || git clone --depth 1 https://github.com/makehumancommunity/makehuman makehuman   # body shapes and rig, CC0
export MAKEHUMAN_DATA="$PWD/makehuman/makehuman/data"; SKIN=${SKIN:-2048}
gcc -O3 -march=native -ffast-math -shared -fPIC -o ras.so ras.c -lm; mkdir -p tex out glb; python3 textures.py
ALL="hero guard lady child dorran hobb tamsin wenna dead1 dead2 dead3 warden"
for n in ${*:-$ALL}; do python3 dress.py $n; python3 gear.py $n; python3 build.py $n $SKIN --look; done
python3 pack.py $(echo ${*:-$ALL} | tr ' ' ,)
