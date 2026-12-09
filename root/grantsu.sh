#!/system/bin/sh
for i in $(seq 1 60); do [ -e /data/adb/magisk.db ] && break; sleep 2; done
/sbin/magisk --sqlite "REPLACE INTO policies (uid,policy,until,logging,notification) VALUES(2000,2,0,1,0)" > /data/local/tmp/grantsu.log 2>&1
/sbin/magisk --sqlite "SELECT * FROM policies" >> /data/local/tmp/grantsu.log 2>&1
echo EXIT=$? >> /data/local/tmp/grantsu.log
