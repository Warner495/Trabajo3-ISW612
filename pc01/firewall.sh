#!/bin/bash
# Trabajo 3 ISW-612 · R9 · Firewall de pc01 (ufw: entrada y SALIDA denegadas por defecto)
# Aunque alguien le vuelva a conectar el NAT, pc01 solo puede hablar con dir01 y app01.
# Uso (en pc01): sudo ./firewall.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
command -v ufw >/dev/null || { echo "Falta ufw"; exit 1; }    # pc01 no tiene internet para instalarlo
DIR=192.168.50.10; APP=192.168.50.20

ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing

# Entrada: SSH de administración desde la red interna (salto por app01)
ufw allow in on enp0s8 from 192.168.50.0/24 to any port 22 proto tcp comment 'SSH desde la red interna'

# Salida hacia dir01: lo que necesita SSSD/Kerberos y la hora
for p in 88 464; do ufw allow out on enp0s8 to $DIR port $p comment 'Kerberos'; done
ufw allow out on enp0s8 to $DIR port 389 proto tcp comment 'LDAP con StartTLS/GSSAPI'
ufw allow out on enp0s8 to $DIR port 636 proto tcp comment 'LDAPS'
ufw allow out on enp0s8 to $DIR port 443 proto tcp comment 'API de FreeIPA'
ufw allow out on enp0s8 to $DIR port 123 proto udp comment 'NTP'
ufw allow out on enp0s8 to $DIR port 22  proto tcp comment 'SSH a dir01 (solo TI entra por HBAC)'
# Salida hacia app01: la única salida web es el proxy
ufw allow out on enp0s8 to $APP port 3128 proto tcp comment 'Proxy (única salida web)'
ufw allow out on enp0s8 to $APP port 2222 proto tcp comment 'SFTP carpetas'
ufw allow out on enp0s8 to $APP port 22   proto tcp comment 'SSH con Kerberos (SSO)'
ufw allow out on enp0s8 to $APP port 443  proto tcp comment 'Panel web'

ufw --force enable
ufw status verbose
