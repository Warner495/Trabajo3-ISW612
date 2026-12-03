#!/bin/bash
# Trabajo 3 ISW-612 · R9 · Firewall de app01 (ufw: entrada denegada por defecto)
# Uso (en app01): sudo ./firewall.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
command -v ufw >/dev/null || apt-get install -y ufw

ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing                       # app01 es la salida a internet del proxy

# Administración: SSH que entra por el reenvío 2220 de VirtualBox (NAT)
ufw allow in on enp0s3 from 10.0.2.0/24 to any port 22 proto tcp comment 'SSH admin por NAT'
# Red interna
ufw allow in on enp0s8 from 192.168.50.0/24 to any port 22   proto tcp comment 'SSH (TI y finanzas, SSO)'
ufw allow in on enp0s8 from 192.168.50.0/24 to any port 2222 proto tcp comment 'SFTP carpetas (R7)'
ufw allow in on enp0s8 from 192.168.50.0/24 to any port 3128 proto tcp comment 'Proxy Squid (R8)'
ufw allow in on enp0s8 from 192.168.50.0/24 to any port 443  proto tcp comment 'Panel web (R10)'
# Solo anfitrión: panel web desde el navegador de Windows
ufw allow in on enp0s9 from 192.168.56.0/24 to any port 443  proto tcp comment 'Panel web desde el anfitrion'

ufw --force enable
ufw status verbose
