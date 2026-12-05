#!/bin/bash
# Trabajo 3 ISW-612 · Verificación final: revisa que cada requisito siga en pie en la VM donde se corre.
# Uso:   dir01:  kinit admin && ./verificar.sh
#        app01:  ./verificar.sh
#        pc01:   ./verificar.sh
# Solo lee: no cambia nada. Usa sudo para lo que exige root. No pide ni muestra contraseñas.
# Deja la salida en ~/verificacion_<equipo>_<fecha>.txt para adjuntarla como evidencia.
set -uo pipefail
export LC_ALL=C                                  # ipa y los demás en inglés para reconocer las salidas

D=mora.arali.test
DIR=192.168.50.10; APP=192.168.50.20
EQUIPO=$(hostname -s)
SALIDA=~/verificacion_${EQUIPO}_$(date +%F_%H%M).txt
exec > >(tee "$SALIDA") 2>&1

ok=0; falla=0; aviso=0
seccion(){ echo; echo "== $*"; }
pasa(){  printf '  [ OK  ] %s\n' "$1"; ok=$((ok+1)); }
falla(){ printf '  [FALLA] %s\n' "$1"; falla=$((falla+1)); }
avisa(){ printf '  [AVISO] %s\n' "$1"; aviso=$((aviso+1)); }
# chequeo "descripción" comando...  -> OK si el comando termina bien
chequeo(){ local d=$1; shift; if "$@" &>/dev/null; then pasa "$d"; else falla "$d"; fi; }
# puerto IP PUERTO -> conexión TCP en 3 s
puerto(){ timeout 3 bash -c "</dev/tcp/$1/$2" 2>/dev/null; }

echo "Verificación de $EQUIPO.$D · $(date '+%F %T %Z')"
sudo -v || { echo "Se necesita sudo"; exit 1; }

# ------------------------------------------------------------------ común a los clientes
cliente_ipa(){
  seccion "R3 Equipo unido al dominio"
  chequeo "Existe /etc/ipa/default.conf (ipa-client-install)" test -f /etc/ipa/default.conf
  chequeo "SSSD activo" systemctl is-active --quiet sssd
  chequeo "Resuelve a diego.araya desde el directorio" getent passwd diego.araya
  chequeo "Resuelve el grupo ventas desde el directorio" getent group ventas
  chequeo "Keytab del equipo (host/$EQUIPO.$D)" sudo klist -k /etc/krb5.keytab
  chequeo "Zona horaria America/Costa_Rica" bash -c "timedatectl show -p Timezone --value | grep -qx America/Costa_Rica"
  chequeo "Hora sincronizada (Kerberos tolera 5 min)" bash -c "timedatectl show -p NTPSynchronized --value | grep -qx yes"
  chequeo "Creación del home al primer inicio (pam_mkhomedir)" grep -q pam_mkhomedir /etc/pam.d/common-session
}

case "$EQUIPO" in
# ================================================================== dir01
dir01)
  klist -s || { echo "Sin tique de Kerberos: ejecute 'kinit admin'"; exit 1; }

  seccion "R1 Servidor FreeIPA"
  chequeo "Todos los servicios de ipactl en RUNNING" bash -c "sudo ipactl status | grep -v RUNNING | grep -q 'Service' && exit 1 || exit 0"
  chequeo "Certificado de la CA propia presente" test -s /etc/ipa/ca.crt

  seccion "R1 Usuarios y grupos (carga masiva)"
  CSV=$(dirname "$0")/carga/usuarios.csv
  if [[ -f $CSV ]]; then
    faltan=0
    while IFS=, read -r u _; do ipa user-show "$u" &>/dev/null || { faltan=$((faltan+1)); echo "          falta $u"; }; done < <(tail -n +2 "$CSV")
    total=$(($(wc -l < "$CSV")-1))
    [[ $faltan -eq 0 ]] && pasa "Los $total usuarios del CSV existen" || falla "$faltan de $total usuarios del CSV no existen"
  else avisa "No se encontró carga/usuarios.csv junto al script"; fi
  for g in ventas finanzas ti externos ti-admin ti-soporte empleados; do chequeo "Grupo $g" ipa group-show "$g"; done

  seccion "R2 LDAP protegido"
  chequeo "Consulta anónima a usuarios rechazada" bash -c "! ldapsearch -x -LLL -H ldap://localhost -b cn=users,cn=accounts,dc=mora,dc=arali,dc=test '(uid=*)' uid 2>/dev/null | grep -q '^uid:'"
  chequeo "rootDSE anónimo disponible (descubrimiento de clientes)" bash -c "ldapsearch -x -LLL -H ldap://localhost -s base -b '' namingContexts | grep -q namingContexts"
  chequeo "Bind simple sin TLS rechazado (require-secure-binds)" bash -c "sudo dsconf MORA-ARALI-TEST config get nsslapd-require-secure-binds | grep -qi ': on'"

  seccion "R4 Políticas de contraseña"
  G=$(ipa pwpolicy-show)
  chequeo "General: mínimo 12 caracteres" grep -q "Min length: 12" <<<"$G"
  chequeo "General: historial de 5" grep -q "History size: 5" <<<"$G"
  chequeo "General: bloqueo tras 5 fallos" grep -q "Max failures: 5" <<<"$G"
  chequeo "General: vigencia mínima 24 h" grep -q "Min lifetime (hours): 24" <<<"$G"
  T=$(ipa pwpolicy-show ti 2>/dev/null)
  chequeo "Grupo ti: mínimo 16 caracteres" grep -q "Min length: 16" <<<"$T"
  chequeo "Grupo ti: prioridad 1" grep -q "Priority: 1" <<<"$T"

  seccion "R5 Acceso por equipo (HBAC)"
  chequeo "Regla allow_all deshabilitada" bash -c "ipa hbacrule-show allow_all | grep -q 'Enabled: False'"
  # usuario:grupo  y lo esperado en dir01 app01 pc01 (S = entra, N = no entra)
  for fila in diego.araya:SSS carlos.solis:NSS sofia.vargas:NNS pablo.jimenez:NNS; do
    u=${fila%%:*}; esp=${fila#*:}; i=0
    for h in dir01 app01 pc01; do
      ipa hbactest --user="$u" --host="$h.$D" --service=sshd 2>/dev/null | grep -q "Access granted: True" && r=S || r=N
      [[ $r == "${esp:$i:1}" ]] && pasa "hbactest $u -> $h: $([[ $r == S ]] && echo entra || echo no entra)" \
                               || falla "hbactest $u -> $h: esperado ${esp:$i:1}, obtenido $r"
      i=$((i+1))
    done
  done

  seccion "R6 Sudo centralizado"
  chequeo "Regla admin_total (ti-admin, todo)" ipa sudorule-show admin_total
  chequeo "Regla soporte_servicios (ti-soporte)" ipa sudorule-show soporte_servicios
  chequeo "Soporte usa --no-pager (sin escape a shell)" bash -c "ipa sudocmdgroup-show soporte-servicios | grep -q 'no-pager'"

  seccion "R7 Carpetas (servicio HBAC propio para SFTP)"
  chequeo "Servicio HBAC sshd-sftp" ipa hbacsvc-show sshd-sftp
  chequeo "Regla carpetas_sftp habilitada" bash -c "ipa hbacrule-show carpetas_sftp | grep -q 'Enabled: True'"

  seccion "R9 Firewall por zonas"
  chequeo "firewalld activo" systemctl is-active --quiet firewalld
  chequeo "Zona internal (enp0s8) con freeipa-4" bash -c "sudo firewall-cmd --zone=internal --list-services | grep -q freeipa-4"
  chequeo "Zona public (NAT) solo con ssh" bash -c "[[ \$(sudo firewall-cmd --zone=public --list-services) == ssh ]]"

  seccion "R10 Cuenta de servicio del panel (mínimo privilegio)"
  chequeo "Cuenta svc-panel existe" ipa user-show svc-panel
  chequeo "svc-panel sin shell (nologin)" bash -c "ipa user-show svc-panel | grep -q nologin"
  n=$(ipa privilege-show "Panel Arali" 2>/dev/null | grep -o 'System: [^,]*' | wc -l)
  [[ $n -eq 5 ]] && pasa "Privilegio Panel Arali con exactamente 5 permisos" || falla "Privilegio Panel Arali tiene $n permisos (se esperaban 5)"
  chequeo "Servicio HTTP/app01.$D (certificado del panel)" ipa service-show "HTTP/app01.$D"

  seccion "Ruta B: OTP"
  if ipa user-find --sizelimit=0 --all 2>/dev/null | grep -qi "User authentication types: .*otp"; then pasa "Hay al menos una cuenta con OTP"
  else avisa "Ninguna cuenta tiene OTP configurado todavía"; fi
  ;;

# ================================================================== app01
app01)
  cliente_ipa

  seccion "R7 Carpetas compartidas"
  for g in ventas finanzas ti; do
    chequeo "/srv/arali/$g: 2770 grupo $g" bash -c "[[ \$(stat -c '%a %G' /srv/arali/$g) == '2770 $g' ]]"
  done
  chequeo "/srv/arali/publico: 3770 grupo empleados (sticky)" bash -c "[[ \$(stat -c '%a %G' /srv/arali/publico) == '3770 empleados' ]]"
  chequeo "maria.castillo lee ventas (ACL)" bash -c "getfacl -p /srv/arali/ventas 2>/dev/null | grep -q '^user:maria.castillo:r-x'"
  chequeo "pablo.jimenez lee finanzas (ACL)" bash -c "getfacl -p /srv/arali/finanzas 2>/dev/null | grep -q '^user:pablo.jimenez:r-x'"
  chequeo "sshd-sftp activo" systemctl is-active --quiet sshd-sftp
  chequeo "SFTP escuchando en $APP:2222" puerto $APP 2222

  seccion "R8 Proxy"
  chequeo "Squid activo" systemctl is-active --quiet squid
  chequeo "Configuración de Squid válida" sudo squid -k parse
  chequeo "Squid escucha solo en $APP:3128" bash -c "ss -ltn | grep -q '$APP:3128' && ! ss -ltn | grep -qE '(0.0.0.0|\*):3128'"
  chequeo "Autenticación contra el directorio (basic_ldap_auth)" grep -q basic_ldap_auth /etc/squid/squid.conf

  seccion "R9 Firewall"
  chequeo "ufw activo" bash -c "sudo ufw status | grep -q 'Status: active'"
  chequeo "Entrada denegada por defecto" bash -c "sudo ufw status verbose | grep -q 'deny (incoming)'"

  seccion "R10 Panel web"
  chequeo "Apache activo" systemctl is-active --quiet apache2
  chequeo "Certificado del panel firmado por la CA de FreeIPA" sudo openssl verify -CAfile /etc/ipa/ca.crt /etc/ssl/panel/panel.crt
  chequeo "certmonger lo renueva (MONITORING)" bash -c "sudo getcert list -f /etc/ssl/panel/panel.crt | grep -q MONITORING"
  chequeo "Panel responde por HTTPS (200)" bash -c "[[ \$(curl -s -o /dev/null -w '%{http_code}' --cacert /etc/ipa/ca.crt https://app01.$D/index.php) == 200 ]]"
  chequeo "lib.php no se puede descargar (403)" bash -c "[[ \$(curl -s -o /dev/null -w '%{http_code}' --cacert /etc/ipa/ca.crt https://app01.$D/lib.php) == 403 ]]"
  chequeo "svc.ini con permisos 640 root:www-data" bash -c "[[ \$(sudo stat -c '%a %U:%G' /etc/panel-arali/svc.ini) == '640 root:www-data' ]]"
  chequeo "Bitácora de acciones presente" sudo test -s /var/log/panel-arali/acciones.log
  ;;

# ================================================================== pc01
pc01)
  cliente_ipa

  seccion "R9 Firewall (entrada y salida denegadas)"
  chequeo "ufw activo" bash -c "sudo ufw status | grep -q 'Status: active'"
  chequeo "Salida denegada por defecto" bash -c "sudo ufw status verbose | grep -q 'deny (outgoing)'"
  for p in 88 389 443; do chequeo "Llega a dir01:$p" puerto $DIR $p; done
  for p in 3128 2222 22 443; do chequeo "Llega a app01:$p" puerto $APP $p; done
  chequeo "Sin internet directo (1.1.1.1:443 bloqueado)" bash -c "! timeout 3 bash -c '</dev/tcp/1.1.1.1/443' 2>/dev/null"
  chequeo "Sin ruta por defecto a internet (sin NAT)" bash -c "! ip route | grep -q '^default via 10.0.2'"

  seccion "R8 Proxy"
  chequeo "Sin credenciales el proxy pide clave (407)" bash -c "[[ \$(curl -s -o /dev/null -w '%{http_code}' -x http://$APP:3128 http://example.com) == 407 ]]"
  ;;

*) echo "Equipo desconocido: $EQUIPO (se espera dir01, app01 o pc01)"; exit 1 ;;
esac

seccion "Resumen de $EQUIPO"
echo "  OK: $ok   FALLA: $falla   AVISO: $aviso"
echo "  Salida guardada en $SALIDA"
[[ $falla -eq 0 ]]
