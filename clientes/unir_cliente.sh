#!/bin/bash
# Trabajo 3 ISW-612 · Unir app01 o pc01 (Ubuntu Server 24.04) al dominio FreeIPA
# Uso: sudo ./unir_cliente.sh app01     |     sudo ./unir_cliente.sh pc01
# Adaptadores: 1 NAT (enp0s3; en pc01 solo durante la instalación) · 2 red interna (enp0s8) · 3 solo anfitrión (enp0s9, solo app01)
set -euo pipefail

DOMINIO=mora.arali.test
REINO=MORA.ARALI.TEST
SERVIDOR=dir01.$DOMINIO
IF_INT=${IF_INT:-enp0s8}
IF_ADM=${IF_ADM:-enp0s9}

case ${1:-} in
  app01) IP_INT=192.168.50.20; IP_ADM=192.168.56.20 ;;
  pc01)  IP_INT=192.168.50.30; IP_ADM= ;;
  *) echo "Uso: sudo $0 app01|pc01"; exit 1 ;;
esac
NOMBRE=$1; FQDN=$NOMBRE.$DOMINIO

paso(){ echo; echo "==> $*"; }
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
ip link show "$IF_INT" &>/dev/null || { echo "No existe $IF_INT. Revise con: ip -br link"; exit 1; }

paso "Red: IP fija en la red interna${IP_ADM:+ y en solo anfitrión}"
{
  echo "network:"
  echo "  version: 2"
  echo "  ethernets:"
  echo "    $IF_INT:"
  echo "      dhcp4: false"
  echo "      addresses: [$IP_INT/24]"
  if [[ -n $IP_ADM ]]; then
    echo "    $IF_ADM:"
    echo "      dhcp4: false"
    echo "      addresses: [$IP_ADM/24]"
  fi
} > /etc/netplan/60-arali.yaml
chmod 600 /etc/netplan/60-arali.yaml
netplan apply

paso "Zona horaria local (Ubuntu queda en UTC y las capturas salen con otra hora)"
timedatectl set-timezone America/Costa_Rica

paso "Nombre del equipo y /etc/hosts (se quita la línea 127.0.1.1 de Ubuntu)"
hostnamectl set-hostname "$FQDN"
sed -i '/^127\.0\.1\.1/d; /arali\.test/d' /etc/hosts
cat >> /etc/hosts <<EOF
192.168.50.10  dir01.$DOMINIO dir01
192.168.50.20  app01.$DOMINIO app01
192.168.50.30  pc01.$DOMINIO  pc01
EOF
getent hosts "$SERVIDOR" "$FQDN"
ping -c1 -W2 "$SERVIDOR" >/dev/null || { echo "No hay respuesta de $SERVIDOR por la red interna"; exit 1; }

paso "Prompt con fecha, usuario y equipo (también para las cuentas nuevas del directorio)"
LINEA="PS1='[\D{%F %R}] \u@\H:\w\\$ '"
for f in /etc/skel/.bashrc /home/*/.bashrc /root/.bashrc; do
  [[ -f $f ]] && ! grep -qF "$LINEA" "$f" && echo "$LINEA" >> "$f"
done

paso "Paquetes (en pc01 requiere el NAT activo todavía)"
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y freeipa-client chrony

paso "Unión al dominio (pide la clave de admin; a la pregunta de valores fijos responda yes)"
ipa-client-install --domain="$DOMINIO" --realm="$REINO" --server="$SERVIDOR" \
  --hostname="$FQDN" --ntp-server="$SERVIDOR" --mkhomedir --principal=admin

paso "Comprobación"
chronyc sources | tail -n +3
systemctl is-active sssd
getent passwd diego.araya && echo "OK: el cliente ve los usuarios del directorio"
