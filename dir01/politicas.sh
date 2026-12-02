#!/bin/bash
# Trabajo 3 ISW-612 · R4, R5 y R6 en FreeIPA: contraseñas, acceso por equipo (HBAC) y sudo
# Uso (en dir01):  kinit admin  &&  ./politicas.sh
# Se puede correr varias veces: lo que ya existe se deja como está.
set -uo pipefail
export LC_ALL=C                      # mensajes de ipa en inglés para reconocer "already exists"

klist -s || { echo "Sin tique de Kerberos: ejecute 'kinit admin'"; exit 1; }
D=mora.arali.test
paso(){ echo; echo "==> $*"; }
run(){ # ejecuta un comando ipa; "ya existe" o "sin cambios" no es error
  local out
  if out=$("$@" 2>&1); then echo "  ok        $*"
  elif grep -qiE "already|no modifications|is already a member" <<<"$out"; then echo "  ya estaba $*"
  else echo "  ERROR     $*"; echo "$out" | sed 's/^/            /'; fi
}

# ------------------------------------------------------------------ R4
paso "R4 Política general (P-02 y P-03 del Taller 8)"
# 12 caracteres, 3 tipos, historial 5, vence a 90 días, mínimo 1 día (24 h), sin el nombre de usuario
# 5 fallos en 15 min bloquean la cuenta 15 min (900 s) en TODOS los equipos: el contador vive en el KDC
run ipa pwpolicy-mod --minlength=12 --minclasses=3 --history=5 --maxlife=90 --minlife=24 \
    --maxfail=5 --failinterval=900 --lockouttime=900 --usercheck=True

paso "R4 Política más estricta para el grupo ti (prioridad 1 gana sobre la general)"
OPC_TI=(--minlength=16 --minclasses=3 --history=5 --maxlife=60 --minlife=24
        --maxfail=5 --failinterval=900 --lockouttime=900 --usercheck=True)
if ipa pwpolicy-show ti &>/dev/null; then run ipa pwpolicy-mod ti "${OPC_TI[@]}"
else run ipa pwpolicy-add ti --priority=1 "${OPC_TI[@]}"; fi

# ------------------------------------------------------------------ R5
paso "R5 Grupos de equipos"
run ipa hostgroup-add srv-directorio   --desc="Servidor de directorio"
run ipa hostgroup-add srv-aplicaciones --desc="Proxy, carpetas y panel web"
run ipa hostgroup-add estaciones       --desc="Estaciones de trabajo"
run ipa hostgroup-add-member srv-directorio   --hosts=dir01.$D
run ipa hostgroup-add-member srv-aplicaciones --hosts=app01.$D
run ipa hostgroup-add-member estaciones       --hosts=pc01.$D

paso "R5 Reglas HBAC según la matriz de acceso"
# ti (y admins de FreeIPA) -> los 3 equipos
run ipa hbacrule-add acceso_ti --hostcat=all --servicecat=all --desc="TI entra a todos los equipos"
run ipa hbacrule-add-user acceso_ti --groups=ti --groups=admins
# finanzas -> app01 y pc01
run ipa hbacrule-add acceso_finanzas --servicecat=all --desc="Finanzas: app01 y pc01"
run ipa hbacrule-add-user acceso_finanzas --groups=finanzas
run ipa hbacrule-add-host acceso_finanzas --hostgroups=srv-aplicaciones --hostgroups=estaciones
# ventas y externos -> solo pc01
run ipa hbacrule-add acceso_estaciones --servicecat=all --desc="Ventas y externos: solo pc01"
run ipa hbacrule-add-user acceso_estaciones --groups=ventas --groups=externos
run ipa hbacrule-add-host acceso_estaciones --hostgroups=estaciones
# Sin esto la regla de fábrica deja entrar a todos a todo
run ipa hbacrule-disable allow_all

# ------------------------------------------------------------------ R6
paso "R6 Comandos permitidos al rol soporte"
# --no-pager obligatorio: el paginador (less) correría como root y permite abrir una shell con !sh
run ipa sudocmd-add "/usr/bin/systemctl restart *"         --desc="Reiniciar un servicio"
run ipa sudocmd-add "/usr/bin/systemctl --no-pager status *" --desc="Estado de un servicio"
run ipa sudocmd-add "/usr/bin/journalctl --no-pager *"      --desc="Consultar registros"
run ipa sudocmdgroup-add soporte-servicios --desc="Servicios y registros"
run ipa sudocmdgroup-add-member soporte-servicios \
    --sudocmds="/usr/bin/systemctl restart *" \
    --sudocmds="/usr/bin/systemctl --no-pager status *" \
    --sudocmds="/usr/bin/journalctl --no-pager *"

paso "R6 Reglas de sudo"
run ipa sudorule-add admin_total --hostcat=all --cmdcat=all --runasusercat=all --runasgroupcat=all \
    --desc="Administrador: privilegios completos en los 3 equipos"
run ipa sudorule-add-user admin_total --groups=ti-admin
run ipa sudorule-add soporte_servicios --desc="Soporte: servicios y registros en app01 y pc01"
run ipa sudorule-add-user soporte_servicios --groups=ti-soporte
run ipa sudorule-add-host soporte_servicios --hostgroups=srv-aplicaciones --hostgroups=estaciones
run ipa sudorule-add-allow-command soporte_servicios --sudocmdgroups=soporte-servicios

# ------------------------------------------------------------------ verificación
paso "Matriz de acceso calculada por el servidor (ipa hbactest, servicio sshd)"
printf '%-24s %-8s %-8s %-8s\n' "usuario (grupo)" dir01 app01 pc01
for u in diego.araya:ti carlos.solis:finanzas sofia.vargas:ventas pablo.jimenez:externos; do
  fila=$(printf '%-24s' "${u%%:*} (${u#*:})")
  for h in dir01 app01 pc01; do
    if ipa hbactest --user="${u%%:*}" --host="$h.$D" --service=sshd 2>/dev/null | grep -q "Access granted: True"
    then fila+=$(printf ' %-9s' Sí); else fila+=$(printf ' %-8s' No); fi   # Sí ocupa 3 bytes por la tilde
  done
  echo "$fila"
done

paso "Resumen"
ipa pwpolicy-show | grep -E "Min length|Max lifetime|Max failures|Lockout|History"
ipa pwpolicy-show ti | grep -E "Group|Priority|Min length|Max lifetime"
ipa hbacrule-find --sizelimit=0 | grep -E "Rule name|Enabled"
ipa sudorule-find --sizelimit=0 | grep -E "Rule name|Enabled"
