#!/bin/bash
# Trabajo 3 ISW-612 · R2 · Protección del directorio LDAP de FreeIPA
# Uso (en dir01):  sudo ./proteger_ldap.sh
set -euo pipefail
INST=MORA-ARALI-TEST               # instancia de 389 Directory Server que creó FreeIPA
BASE=dc=mora,dc=arali,dc=test
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }

echo "==> Antes del cambio: consulta anónima"
ldapsearch -x -LLL -H ldap://localhost -b "cn=users,cn=accounts,$BASE" "(uid=*)" uid 2>&1 | head -5 || true

echo "==> Anónimo solo puede leer el rootDSE (lo usan los clientes para descubrir el servidor)"
echo "==> Un bind con usuario y contraseña sin TLS se rechaza"
dsconf "$INST" config replace nsslapd-allow-anonymous-access=rootdse nsslapd-require-secure-binds=on
systemctl restart "dirsrv@$INST"
sleep 3

echo "==> Después del cambio"
dsconf "$INST" config get nsslapd-allow-anonymous-access nsslapd-require-secure-binds
echo "--- consulta anónima a usuarios (debe fallar):"
ldapsearch -x -LLL -H ldap://localhost -b "cn=users,cn=accounts,$BASE" "(uid=*)" uid 2>&1 | head -5 || true
echo "--- rootDSE anónimo (debe responder):"
ldapsearch -x -LLL -H ldap://localhost -s base -b "" namingContexts 2>&1 | head -5 || true
echo "--- CA propia de FreeIPA en la que confían los clientes:"
openssl x509 -in /etc/ipa/ca.crt -noout -subject -issuer -enddate
ipactl status
