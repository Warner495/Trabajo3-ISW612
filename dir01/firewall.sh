#!/bin/bash
# Trabajo 3 ISW-612 · R9 · Firewall de dir01 (firewalld, una zona por interfaz)
# Uso (en dir01): sudo ./firewall.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }

solo(){ # solo ZONA INTERFAZ servicio...  -> la zona queda exactamente con esos servicios
  local z=$1 i=$2; shift 2
  firewall-cmd -q --permanent --zone="$z" --change-interface="$i"
  for s in $(firewall-cmd --permanent --zone="$z" --list-services); do
    firewall-cmd -q --permanent --zone="$z" --remove-service="$s"
  done
  for s in "$@"; do firewall-cmd -q --permanent --zone="$z" --add-service="$s"; done
  firewall-cmd -q --permanent --zone="$z" --set-target=default      # lo no listado se rechaza
}

# Red interna: Kerberos, LDAP/LDAPS, HTTPS de IPA (freeipa-4), hora para los clientes y SSH
solo internal enp0s8 freeipa-4 ntp ssh
# Solo anfitrión: consola web desde Windows y SSH de administración
solo work     enp0s9 https ssh
# NAT: solo el SSH que llega por el reenvío 2210 de VirtualBox; nada del directorio
solo public   enp0s3 ssh

firewall-cmd -q --reload
for z in internal work public; do
  echo "== $z: $(firewall-cmd --zone=$z --list-interfaces) -> $(firewall-cmd --zone=$z --list-services)"
done
