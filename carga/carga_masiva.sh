#!/bin/bash
# Trabajo 3 ISW-612 · R1 · Carga masiva de usuarios a FreeIPA desde un CSV
# Uso (en dir01):  kinit admin  &&  ./carga_masiva.sh usuarios.csv
# CSV: usuario,nombre,apellido,departamento,rol,vence   (rol: admin|soporte|vacío; vence: AAAA-MM-DD|vacío)
set -uo pipefail

CSV=${1:-usuarios.csv}
DOMINIO=mora.arali.test
LOG=carga_$(date +%F_%H%M).log

[[ -r $CSV ]] || { echo "No se puede leer $CSV"; exit 1; }
command -v ipa >/dev/null || { echo "Falta el comando ipa (ejecutar en dir01 o en un cliente IPA)"; exit 1; }
klist -s || { echo "No hay tique de Kerberos: ejecute primero 'kinit admin'"; exit 1; }

# Grupos de departamento (R1) y de rol (se usan en R6 para sudo)
declare -A DESC=(
  [ventas]="Departamento de Ventas"
  [finanzas]="Departamento de Finanzas"
  [ti]="Departamento de TI"
  [externos]="Personal externo y auditores"
  [ti-admin]="Rol administrador: privilegios completos"
  [ti-soporte]="Rol soporte: reiniciar servicios y ver registros"
)
for g in ventas finanzas ti externos ti-admin ti-soporte; do
  if ipa group-show "$g" &>/dev/null; then
    echo "grupo $g ya existe"
  else
    ipa group-add "$g" --desc="${DESC[$g]}" >>"$LOG" 2>&1 && echo "grupo $g creado"
  fi
done

# Clave temporal común: FreeIPA la marca vencida y obliga a cambiarla en el primer ingreso
read -rsp "Clave temporal para las cuentas nuevas: " CLAVE; echo
read -rsp "Repítala: " CLAVE2; echo
[[ $CLAVE == "$CLAVE2" ]] || { echo "Las claves no coinciden"; exit 1; }
unset CLAVE2

creados=0; existentes=0; errores=0
while IFS=, read -r -u 3 usuario nombre apellido depto rol vence || [[ -n $usuario ]]; do
  usuario=${usuario//$'\r'/}; vence=${vence//$'\r'/}          # por si el CSV viene de Windows
  [[ -z $usuario || $usuario == usuario ]] && continue        # encabezado o línea vacía

  if [[ ! $usuario =~ ^[a-z]+\.[a-z]+$ || ! $depto =~ ^(ventas|finanzas|ti|externos)$ ]]; then
    echo "ERROR  línea inválida: $usuario,$depto"; ((errores++)); continue
  fi

  if ipa user-show "$usuario" &>/dev/null; then
    echo "existe $usuario"; ((existentes++))
  else
    opts=(--first="$nombre" --last="$apellido" --email="$usuario@$DOMINIO" --shell=/bin/bash)
    [[ -n $vence ]] && opts+=(--principal-expiration="${vence}T23:59:59Z")   # cuenta temporal (P-08)
    if printf '%s\n' "$CLAVE" | ipa user-add "$usuario" "${opts[@]}" --password >>"$LOG" 2>&1; then
      echo "creado $usuario ($depto${rol:+, $rol})"; ((creados++))
    else
      echo "ERROR  no se creó $usuario (ver $LOG)"; ((errores++)); continue
    fi
  fi

  # Departamento + rol; si ya es miembro, ipa lo informa y no pasa nada
  grupos=("$depto")
  [[ $rol == admin ]] && grupos+=(ti-admin)
  [[ $rol == soporte ]] && grupos+=(ti-soporte)
  for g in "${grupos[@]}"; do
    ipa group-add-member "$g" --users="$usuario" >>"$LOG" 2>&1
  done
done 3< "$CSV"     # el CSV va por el descriptor 3 para que ipa no consuma la entrada
unset CLAVE

echo "----------------------------------------------"
echo "Creados: $creados   Ya existían: $existentes   Errores: $errores"
for g in ventas finanzas ti externos ti-admin ti-soporte; do
  printf '%-11s %s miembros\n' "$g" "$(ipa group-show "$g" --raw 2>/dev/null | grep -c 'member: uid=')"
done
echo "Detalle en $LOG"
