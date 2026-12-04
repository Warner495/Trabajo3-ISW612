#!/bin/bash
# Trabajo 3 ISW-612 · R10 · Instala el panel web en app01 (Apache + PHP, HTTPS con certificado de la CA de FreeIPA)
# Uso (en app01): sudo ./panel.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
AQUI=$(dirname "$(readlink -f "$0")")
FQDN=app01.mora.arali.test

echo "==> Paquetes"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y apache2 libapache2-mod-php php-curl certmonger >/dev/null

echo "==> Certificado HTTPS firmado por la CA de FreeIPA (certmonger lo renueva solo)"
install -d -m 0755 /etc/ssl/panel
if ! ipa-getcert list -f /etc/ssl/panel/panel.crt | grep -q MONITORING; then
  ipa-getcert request -w -f /etc/ssl/panel/panel.crt -k /etc/ssl/panel/panel.key \
    -K HTTP/$FQDN -D $FQDN -N CN=$FQDN -C "systemctl reload apache2"
fi
ipa-getcert list -f /etc/ssl/panel/panel.crt | grep -E "status|subject|issuer|expires"

echo "==> Clave de la cuenta de servicio (fuera del repositorio y solo legible por Apache)"
install -d -m 0750 -o root -g www-data /etc/panel-arali
if [[ ! -f /etc/panel-arali/svc.ini ]]; then
  read -rsp "Clave de svc-panel: " C; echo
  printf 'usuario=svc-panel\nclave=%s\n' "$C" > /etc/panel-arali/svc.ini; unset C
fi
chown root:www-data /etc/panel-arali/svc.ini; chmod 0640 /etc/panel-arali/svc.ini

echo "==> Aplicación y registro de acciones"
install -d -m 0755 /var/www/panel
cp "$AQUI"/panel/*.php "$AQUI"/panel/*.css /var/www/panel/
chown -R root:www-data /var/www/panel; chmod 0640 /var/www/panel/*
install -d -m 0750 -o www-data -g adm /var/log/panel-arali
touch /var/log/panel-arali/acciones.log; chown www-data:adm /var/log/panel-arali/acciones.log

echo "==> Sitio HTTPS"
install -m 0644 "$AQUI/panel-arali.conf" /etc/apache2/sites-available/panel-arali.conf
a2enmod -q ssl headers
a2dissite -q 000-default || true
a2ensite -q panel-arali
apache2ctl configtest
systemctl reload apache2 || systemctl restart apache2
ss -ltnp | grep ':443 ' || echo "Apache NO escucha en 443"
echo "Listo: https://$FQDN"
