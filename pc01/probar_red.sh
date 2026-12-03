#!/bin/bash
# Trabajo 3 ISW-612 · Prueba de R9 desde pc01
# Uso (en pc01): ./probar_red.sh
c(){ printf '%-44s ' "$1"; timeout 4 bash -c "</dev/tcp/$2/$3" 2>/dev/null && echo "ABIERTO" || echo "cerrado"; }
echo "==== $(hostname -f) · $(date) · R9"
echo "-- Lo que pc01 necesita (debe decir ABIERTO)"
c "dir01 Kerberos 88"            192.168.50.10 88
c "dir01 LDAP 389"               192.168.50.10 389
c "dir01 LDAPS 636"              192.168.50.10 636
c "dir01 HTTPS IPA 443"          192.168.50.10 443
c "app01 proxy 3128"             192.168.50.20 3128
c "app01 SFTP 2222"              192.168.50.20 2222
c "app01 SSH 22 (SSO)"           192.168.50.20 22
echo "-- Lo que no debe pasar (debe decir cerrado)"
c "Internet directo 1.1.1.1:443" 1.1.1.1 443
c "Internet directo 8.8.8.8:53"  8.8.8.8 53
c "app01 a un puerto no abierto (8080)" 192.168.50.20 8080
c "dir01 a un puerto no abierto (8080)" 192.168.50.10 8080
