#!/bin/sh
# bake.sh <scavenger pipeline dir> <who> [size]: the scavenger's bake.py with this person's meshes and recipes -> work/tx_<who>_{c,n,r,w}.png
here=$(cd "$(dirname "$0")" && pwd); cd "$1" && PYTHONPATH="$here:$1" WHO=$2 LOW=lo_$2 HIGH=hi_$2 BODY=p_$2 PAINT=colours python3 bake.py "$2" "${3:-4096}"
