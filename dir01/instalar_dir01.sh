#!/bin/bash
# Trabajo 3 ISW-612 · dir01 · Instalación de FreeIPA (Ruta B) en Rocky Linux 9
# Uso: sudo ./instalar_dir01.sh      (correr desde la consola o por SSH al puerto reenviado del NAT)
# Adaptadores VirtualBox: 1 NAT (enp0s3) · 2 red interna arali-net (enp0s8) · 3 solo anfitrión (enp0s9)
set -euo pipefail

DOMINIO=mora.arali.test
REINO=MORA.ARALI.TEST
FQDN=dir01.$DOMINIO
IF_INT=${IF_INT:-enp0s8};  IP_INT=192.168.50.10     # red interna (directorio)
IF_ADM=${IF_ADM:-enp0s9};  IP_ADM=192.168.56.10     # solo anfitrión (consola web desde Windows)
RED_INT=192.168.50.0/24

paso(){ echo; echo "==> $*"; }
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
for i in "$IF_INT" "$IF_ADM"; do
  ip link show "$i" &>/dev/null || { echo "No existe la interfaz $i. Revise con: ip -br link"; exit 1; }
done

paso "Red: IP fija en la red interna y en solo anfitrión, cada una en su zona de firewall"
red(){ # interfaz ip zona
  local viejo; viejo=$(nmcli -g GENERAL.CONNECTION device show "$1" 2>/dev/null || true)
  if [[ -n $viejo && $viejo != "arali-$1" ]]; then nmcli con delete "$viejo" >/dev/null; fi
  nmcli con show "arali-$1" &>/dev/null || nmcli con add type ethernet ifname "$1" con-name "arali-$1" >/dev/null
  nmcli con mod "arali-$1" ipv4.method manual ipv4.addresses "$2/24" ipv4.never-default yes \
        ipv6.method disabled connection.zone "$3" connection.autoconnect yes
  nmcli con up "arali-$1" >/dev/null
}
red "$IF_INT" "$IP_INT" internal
red "$IF_ADM" "$IP_ADM" work

paso "Nombre del equipo y /etc/hosts (el FQDN nunca apunta a 127.0.0.1)"
hostnamectl set-hostname "$FQDN"
cat > /etc/hosts <<EOF
127.0.0.1   localhost localhost.localdomain
::1         localhost localhost.localdomain
192.168.50.10  dir01.$DOMINIO dir01
192.168.50.20  app01.$DOMINIO app01
192.168.50.30  pc01.$DOMINIO  pc01
EOF

paso "Prompt con fecha, usuario y equipo (para las capturas)"
echo "PS1='[\D{%F %R}] \u@\H:\w\\$ '" > /etc/profile.d/arali-prompt.sh

paso "Paquetes"
dnf -y update
dnf -y install ipa-server chrony

paso "Firewall: servicios del directorio solo en la red interna"
systemctl enable --now firewalld
firewall-cmd -q --permanent --zone=internal --add-service={freeipa-4,ntp,ssh}
firewall-cmd -q --permanent --zone=work --add-service={https,ssh}     # consola web desde el anfitrión
firewall-cmd -q --reload
firewall-cmd --get-active-zones

paso "Instalación de FreeIPA (tarda 10-20 min)"
read -rsp "Clave para 'admin' de FreeIPA: " ADMIN_PW; echo
read -rsp "Clave del Directory Manager (otra distinta): " DM_PW; echo
ipa-server-install -U \
  --realm "$REINO" --domain "$DOMINIO" --hostname "$FQDN" \
  --ip-address "$IP_INT" --no-host-dns --mkhomedir \
  -a "$ADMIN_PW" -p "$DM_PW"

paso "dir01 da la hora a los clientes (pc01 no tiene internet)"
grep -q "^allow $RED_INT" /etc/chrony.conf || echo "allow $RED_INT" >> /etc/chrony.conf
systemctl restart chronyd

paso "Ajustes generales"
printf '%s\n' "$ADMIN_PW" | kinit admin >/dev/null
unset ADMIN_PW DM_PW
ipa config-mod --defaultshell=/bin/bash >/dev/null || true    # "no modifications" si ya estaba
ipactl status
echo
echo "Listo. Consola web: https://$FQDN/ipa/ui  (en Windows agregue '$IP_ADM $FQDN' al archivo hosts)"
