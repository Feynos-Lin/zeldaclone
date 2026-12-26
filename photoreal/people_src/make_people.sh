#!/bin/sh
# Builds the characters into ../people/*.glb. Needs: gcc, git, pip install bpy numpy scipy opencv-python-headless
set -e; cd "$(dirname "$0")"
[ -d makehuman ] || git clone --depth 1 https://github.com/makehumancommunity/makehuman makehuman   # body shapes and rig, CC0
export MAKEHUMAN_DATA="$PWD/makehuman/makehuman/data"; SKIN=${SKIN:-3072}   # skin texture size; 4096 wants about 12 GB of memory
gcc -O3 -march=native -ffast-math -shared -fPIC -o ras.so ras.c -lm; mkdir -p tex out glb; python3 textures.py
for n in ${*:-hero guard lady child}; do python3 dress.py $n; python3 build.py $n $SKIN --look; cp glb/$n.glb ../people/; done
