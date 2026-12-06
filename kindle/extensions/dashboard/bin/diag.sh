#!/bin/sh
# Chẩn đoán + bật SSH qua Wi-Fi. Ghi mọi thứ ra /mnt/us/diag.txt để đọc qua cáp USB.
OUT=/mnt/us/diag.txt
eips 1 38 " Dang chan doan SSH...            " 2>/dev/null
{
  date
  echo "== wlan0"; ifconfig wlan0 2>&1
  echo "== config"; grep -E '^USE_' /mnt/us/usbnet/etc/config
  echo "== ssh truoc"; ps | grep -E 'dropbear|sshd' | grep -v grep
  ls -l /var/run 2>/dev/null | grep -iE 'ssh|drop'
  ls -l /usr/bin/dropbear /usr/sbin/sshd 2>&1
  echo "== chay usbnetwork (bat/tat SSH)"
  sh -x /mnt/us/usbnet/bin/usbnetwork 2>&1 | tail -80
  sleep 3
  echo "== ssh sau"; ps | grep -E 'dropbear|sshd' | grep -v grep
  netstat -tln 2>/dev/null | grep ':22 '
  echo "== iptables"; iptables -L INPUT -n 2>&1 | head -20
  echo "== syslog"; grep -iE 'usbnet|dropbear|sshd' /var/log/messages 2>/dev/null | tail -40
} > "$OUT" 2>&1
sync
eips 1 38 " Xong - da ghi /mnt/us/diag.txt   " 2>/dev/null
