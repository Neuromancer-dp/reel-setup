#!/bin/sh
qs -c reel kill >/dev/null 2>&1
sleep 0.3
exec qs -c reel -d
