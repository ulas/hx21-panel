#!/bin/sh
# test ortamını başlat ve hazır olana kadar bekle
pkill -f /opt/owrt/ 2>/dev/null; sleep 0.5
setsid sh "$(dirname "$0")/run-env.sh" "$@" > /tmp/env.out 2>&1 < /dev/null &
sleep 2
for i in $(seq 1 30); do
	curl -s -m1 -o /dev/null http://127.0.0.1:8080/ubus -d '{}' && { cat /tmp/env.out; exit 0; }
	sleep 0.3
done
echo "ortam başlamadı"; cat /tmp/env.out /tmp/*.log; exit 1
