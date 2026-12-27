#!/bin/bash
# try.sh FILE command ...: a job that may be killed for lack of memory (it goes first, before the renders): tried again until FILE is newly written
echo 1000 > /proc/self/oom_score_adj; f=$1; shift; t=$(mktemp)
for i in 1 2 3 4 5 6; do [ "$f" -nt "$t" ] && break; [ $i = 1 ] || sleep 20; "$@" 2>&1 | grep -v "Killed"; done; [ "$f" -nt "$t" ] || echo "NOT WRITTEN $f"; rm -f "$t"
