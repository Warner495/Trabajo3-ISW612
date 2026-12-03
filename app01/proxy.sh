#!/bin/bash
# Trabajo 3 ISW-612 · R8 · Instala y configura Squid en app01
# Uso (en app01): sudo ./proxy.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
AQUI=$(dirname "$(readlink -f "$0")")

echo "==> Paquetes"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y squid ldap-utils >/dev/null

echo "==> Helpers que usa la configuración"
ls -l /usr/lib/squid/basic_ldap_auth /usr/lib/squid/ext_unix_group_acl

echo "==> Configuración del repositorio"
[[ -f /etc/squid/squid.conf.original ]] || cp /etc/squid/squid.conf /etc/squid/squid.conf.original
install -m 0644 "$AQUI/squid.conf" /etc/squid/squid.conf
install -m 0644 "$AQUI/sitios_bloqueados.txt" /etc/squid/sitios_bloqueados.txt
install -m 0755 "$AQUI/reporte_proxy.sh" /usr/local/sbin/reporte_proxy.sh
squid -k parse 2>&1 | grep -iE "error|warning|fatal" || echo "  squid.conf sin errores"

echo "==> Arranque"
systemctl enable squid >/dev/null
systemctl restart squid
sleep 2
systemctl is-active squid
ss -ltnp | grep ":3128 " || echo "Squid NO escucha en 3128"
echo
echo "Prueba del helper de autenticación (Ctrl+D para salir), escriba: usuario clave"
echo "  /usr/lib/squid/basic_ldap_auth -v 3 -Z -H ldap://dir01.mora.arali.test -b cn=users,cn=accounts,dc=mora,dc=arali,dc=test -u uid"
