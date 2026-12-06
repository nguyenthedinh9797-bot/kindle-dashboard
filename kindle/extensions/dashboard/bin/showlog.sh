#!/bin/sh
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH
eips -c
tail -n 30 /mnt/us/dashboard.log | while IFS= read -r l; do echo "$l"; done > /tmp/dlog
i=1; while IFS= read -r l; do eips 0 $i "$(echo "$l" | cut -c1-60)"; i=$((i+1)); done < /tmp/dlog
