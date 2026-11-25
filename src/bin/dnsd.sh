#!/usr/bin/env bash

detect_system() {
  if command -v rpm-ostree &> /dev/null; then
    package_manager="rpm-ostree"
  elif command -v apt &> /dev/null; then
    package_manager="apt"
  elif command -v dnf &> /dev/null; then
    package_manager="dnf"
  elif command -v pacman &> /dev/null; then
    package_manager="pacman"
  elif command -v zypper &> /dev/null; then
    package_manager="zypper"
  elif command -v xbps-install &> /dev/null; then
    package_manager="xbps"
  elif command -v apk &> /dev/null; then
    package_manager="apk"
  elif command -v emerge &> /dev/null; then
    package_manager="emerge"
  elif command -v slackpkg &> /dev/null; then
    package_manager="slackpkg"
  elif command -v eopkg &> /dev/null; then
    package_manager="eopkg"
  elif command -v opkg &> /dev/null; then
    package_manager="opkg"
  else
    package_manager="unknown"
  fi
}

detect_system

install_package() {
  local package_name="${1}"

  if [ "${package_manager}" = "rpm-ostree" ]; then
    rpm-ostree install -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "apt" ]; then
    apt install -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "dnf" ]; then
    dnf install -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "pacman" ]; then
    pacman -S --noconfirm "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "zypper" ]; then
    zypper -n install "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "xbps" ]; then
    xbps-install -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "apk" ]; then
    apk add "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "emerge" ]; then
    emerge "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "slackpkg" ]; then
    slackpkg -batch=on -default_answer=yes install "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "eopkg" ]; then
    eopkg install -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "opkg" ]; then
    opkg install "${package_name}" &> /dev/null
  else
    echo "Unsupported package manager."

    exit 1
  fi
}

uninstall_package() {
  local package_name="${1}"

  if [ "${package_manager}" = "rpm-ostree" ]; then
    rpm-ostree uninstall -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "apt" ]; then
    apt remove -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "dnf" ]; then
    dnf remove -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "pacman" ]; then
    pacman -R --noconfirm "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "zypper" ]; then
    zypper -n remove "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "xbps" ]; then
    xbps-remove -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "apk" ]; then
    apk del "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "emerge" ]; then
    emerge --unmerge "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "slackpkg" ]; then
    slackpkg -batch=on -default_answer=yes remove "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "eopkg" ]; then
    eopkg remove -y "${package_name}" &> /dev/null
  elif [ "${package_manager}" = "opkg" ]; then
    opkg remove "${package_name}" &> /dev/null
  else
    echo "Unsupported package manager."

    exit 1
  fi
}

if ! command -v systemctl &> /dev/null; then
  echo "It only works on Systemd devices."

  exit 1
fi

! command -v dig &> /dev/null && install_package bind-tools
! command -v dig &> /dev/null && install_package bind-utils
! command -v dig &> /dev/null && install_package bind9-dnsutils
! command -v dig &> /dev/null && install_package bind

if ! systemctl is-active -q systemd-resolved; then
  install_package systemd-resolved
fi

[ "${package_manager}" = "rpm-ostree" ] && rpm-ostree apply-live &> /dev/null

if ! systemctl is-active -q systemd-resolved; then
  systemctl enable systemd-resolved &> /dev/null
  systemctl start systemd-resolved &> /dev/null
fi

chattr -i /etc/resolv.conf &> /dev/null

[ -f /run/systemd/resolve/stub-resolv.conf ] && ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf &> /dev/null

[ -d /etc/systemd/resolved.conf.d ] && mv -f /etc/systemd/resolved.conf.d /etc/systemd/resolved.conf.d.bak-$(date +%Y%m%d_%H%M%S_%3N) &> /dev/null

mkdir -p /opt/dnsd/state &> /dev/null

strategy=$(cat /opt/dnsd/state/strategy 2> /dev/null || echo "none")

if [ "${strategy}" = "none" ]; then
  echo "No strategy is currently being used."
else
  echo "Strategy \"${strategy}\" is currently being used."
fi

while true; do
  if dig +time=1 +tries=1 +tls +tls-hostname=one.one.one.one @1.1.1.1 &> /dev/null \
    || dig +time=1 +tries=1 +tls +tls-hostname=one.one.one.one @2606:4700:4700::1111 &> /dev/null \
    || dig +time=1 +tries=1 +tls +tls-hostname=one.one.one.one @1.0.0.1 &> /dev/null \
    || dig +time=1 +tries=1 +tls +tls-hostname=one.one.one.one @2606:4700:4700::1001 &> /dev/null; then
    switch="dns_over_tls"
  else
    switch="dnscrypt"
  fi

  if [ "${strategy}" = "dnscrypt" ] && (! dig -p 5300 +time=1 +tries=1 @127.0.0.1 &> /dev/null && ! dig -p 5300 +time=1 +tries=1 @::1 &> /dev/null); then
    systemctl restart dnscrypt-proxy &> /dev/null

    sleep 10

    if ! dig -p 5300 +time=1 +tries=1 @127.0.0.1 &> /dev/null && ! dig -p 5300 +time=1 +tries=1 @::1 &> /dev/null; then
      switch="local"
    fi
  fi

  if [ "${strategy}" != "local" ] && (! dig +time=1 +tries=1 @127.0.0.53 &> /dev/null || [ -z "$(dig +short +time=1 +tries=1 @127.0.0.53)" ]); then
    systemctl restart systemd-resolved &> /dev/null

    sleep 10

    if ! dig +time=1 +tries=1 @127.0.0.53 &> /dev/null || [ -z "$(dig +short +time=1 +tries=1 @127.0.0.53)" ]; then
      switch="local"
    fi
  fi

  if [ "${strategy}" = "${switch}" ]; then
    sleep 60

    continue
  fi

  echo "Switching to \"${switch}\" strategy..."

  strategy="local"

  echo "${strategy}" > /opt/dnsd/state/strategy 2> /dev/null

  tee /etc/systemd/resolved.conf &> /dev/null <<< ""

  systemctl restart systemd-resolved &> /dev/null

  if [ "${switch}" = "dns_over_tls" ]; then
    tee /etc/systemd/resolved.conf &> /dev/null << EOF
# This file is maintained by DNSD, which was developed by Keift.
#
# This tool constantly checks your systemd-resolved. It always forces DNS-over-TLS.
# However, if DNS-over-TLS access is blocked on your network, it starts using the DNSCrypt protocol.
# But if that also fails, it fallsbacks to your local DNS.
#
# If you wish to take ownership of this file, you can disable or completely uninstall DNSD.
#
# Enable: systemctl enable --now dnsd
# Disable: systemctl disable --now dnsd
#
# Uninstall: https://github.com/keift/dnsd#uninstall

[Resolve]
DNS=1.1.1.1#one.one.one.one
DNS=2606:4700:4700::1111#one.one.one.one
DNS=1.0.0.1#one.one.one.one
DNS=2606:4700:4700::1001#one.one.one.one

Domains=~.
DNSOverTLS=yes
EOF

    systemctl restart systemd-resolved &> /dev/null

    systemctl disable dnscrypt-proxy &> /dev/null
    systemctl stop dnscrypt-proxy &> /dev/null
  elif [ "${switch}" = "dnscrypt" ]; then
    install_package dnscrypt-proxy

    [ "${package_manager}" = "rpm-ostree" ] && rpm-ostree apply-live &> /dev/null

    systemctl enable dnscrypt-proxy &> /dev/null
    systemctl start dnscrypt-proxy &> /dev/null

    dnscrypt_configs=(
      "/etc/dnscrypt-proxy.toml"
      "/etc/dnscrypt-proxy/dnscrypt-proxy.toml"

      "/usr/local/etc/dnscrypt-proxy.toml"
      "/usr/local/etc/dnscrypt-proxy/dnscrypt-proxy.toml"

      "/opt/etc/dnscrypt-proxy.toml"
      "/opt/etc/dnscrypt-proxy/dnscrypt-proxy.toml"

      "/opt/dnscrypt-proxy/dnscrypt-proxy.toml"
    )

    for config in "${dnscrypt_configs[@]}"; do
      if [ -f "${config}" ]; then
        dnscrypt_config="${config}"

        break
      fi
    done

    if [ -z "${dnscrypt_config}" ]; then
      if [ -f "/usr/share/defaults/dnscrypt-proxy/dnscrypt-proxy.toml" ]; then
        mkdir -p /etc/dnscrypt-proxy &> /dev/null

        cp -f /usr/share/defaults/dnscrypt-proxy/dnscrypt-proxy.toml /etc/dnscrypt-proxy/dnscrypt-proxy.toml &> /dev/null

        dnscrypt_config="/etc/dnscrypt-proxy/dnscrypt-proxy.toml"
      else
        echo "Switching has been cancelled."

        sleep 10

        continue
      fi
    fi

    mkdir -p /var/cache/dnscrypt-proxy &> /dev/null

    tee "${dnscrypt_config}" &> /dev/null << EOF
# This file is maintained by DNSD, which was developed by Keift.
#
# This tool constantly checks your systemd-resolved. It always forces DNS-over-TLS.
# However, if DNS-over-TLS access is blocked on your network, it starts using the DNSCrypt protocol.
# But if that also fails, it fallsbacks to your local DNS.
#
# If you wish to take ownership of this file, you can disable or completely uninstall DNSD.
#
# Enable: systemctl enable --now dnsd
# Disable: systemctl disable --now dnsd
#
# Uninstall: https://github.com/keift/dnsd#uninstall

listen_addresses = ["127.0.0.1:5300", "[::1]:5300"]

[sources.public-resolvers]
urls = [
  "https://raw.github.com/dnscrypt/dnscrypt-resolvers/refs/heads/master/v3/public-resolvers.md",
  "https://raw.githack.com/dnscrypt/dnscrypt-resolvers/refs/heads/master/v3/public-resolvers.md",
  "https://cdn.jsdelivr.net/gh/dnscrypt/dnscrypt-resolvers/v3/public-resolvers.md",
  "https://download.dnscrypt.info/resolvers-list/v3/public-resolvers.md"
]
minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3"
cache_file = "/var/cache/dnscrypt-proxy/public-resolvers.md"
EOF

    systemctl restart dnscrypt-proxy &> /dev/null

    if ! dig -p 5300 +time=1 +tries=1 @127.0.0.1 &> /dev/null && ! dig -p 5300 +time=1 +tries=1 @::1 &> /dev/null; then
      systemctl restart dnscrypt-proxy &> /dev/null

      sleep 10

      if ! dig -p 5300 +time=1 +tries=1 @127.0.0.1 &> /dev/null && ! dig -p 5300 +time=1 +tries=1 @::1 &> /dev/null; then
        echo "Switching has been cancelled."

        sleep 10

        continue
      fi
    fi

    tee /etc/systemd/resolved.conf &> /dev/null << EOF
# This file is maintained by DNSD, which was developed by Keift.
#
# This tool constantly checks your systemd-resolved. It always forces DNS-over-TLS.
# However, if DNS-over-TLS access is blocked on your network, it starts using the DNSCrypt protocol.
# But if that also fails, it fallsbacks to your local DNS.
#
# If you wish to take ownership of this file, you can disable or completely uninstall DNSD.
#
# Enable: systemctl enable --now dnsd
# Disable: systemctl disable --now dnsd
#
# Uninstall: https://github.com/keift/dnsd#uninstall

[Resolve]
DNS=127.0.0.1:5300
DNS=[::1]:5300

Domains=~.
DNSOverTLS=no
EOF

    systemctl restart systemd-resolved &> /dev/null
  elif [ "${switch}" = "local" ]; then
    tee /etc/systemd/resolved.conf &> /dev/null <<< ""

    systemctl restart systemd-resolved &> /dev/null

    systemctl disable dnscrypt-proxy &> /dev/null
    systemctl stop dnscrypt-proxy &> /dev/null
  fi

  strategy="${switch}"

  echo "${strategy}" > /opt/dnsd/state/strategy 2> /dev/null

  echo "Successfully switched to \"${switch}\" strategy."

  sleep 10
done
