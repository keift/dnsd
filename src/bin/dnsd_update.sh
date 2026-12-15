#!/usr/bin/env bash

# The update service has been discontinued. In existing user installations, the update service will be disabled automatically.

systemctl disable dnsd-update &> /dev/null
systemctl disable --now dnsd-update.timer &> /dev/null

rm -f /etc/systemd/system/dnsd-update.service &> /dev/null
rm -f /etc/systemd/system/dnsd-update.timer &> /dev/null

rm -f /opt/dnsd/bin/dnsd.sh.sig &> /dev/null
rm -f /opt/dnsd/bin/dnsd_update.sh &> /dev/null
rm -f /opt/dnsd/bin/dnsd_update.sh.sig &> /dev/null

rm -rf /opt/dnsd/sign &> /dev/null
rm -rf /opt/dnsd/tmp &> /dev/null

systemctl daemon-reload &> /dev/null
