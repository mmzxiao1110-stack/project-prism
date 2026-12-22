#!/bin/bash
# set id... : summary for all in parallel
f=$1; shift; for i in $(grep '^= ' $f | awk '{print $2}'); do (timeout ${T:-15} ./sim check $f $i --cap ${CAP:-300000} > /tmp/sim_$i.txt; [ $? = 124 ] && echo "$i TIMEOUT" >> /tmp/sim_$i.txt) & while [ $(jobs -r | wc -l) -ge 4 ]; do sleep .05; done; done; wait
for i in $(grep '^= ' $f | awk '{print $2}'); do cat /tmp/sim_$i.txt | cut -c1-170; done
