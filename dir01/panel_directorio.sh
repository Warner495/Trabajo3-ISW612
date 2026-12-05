#!/bin/bash
# Trabajo 3 ISW-612 · R10 · Cuenta de servicio del panel con permisos limitados
# Uso (en dir01): kinit admin && ./panel_directorio.sh
set -uo pipefail
export LC_ALL=C
klist -s || { echo "Sin tique de Kerberos: ejecute 'kinit admin'"; exit 1; }
D=mora.arali.test
run(){ local out
  if out=$("$@" 2>&1); then echo "  ok        $*"
  elif grep -qiE "already|no modifications" <<<"$out"; then echo "  ya estaba $*"
  else echo "  ERROR     $*"; echo "$out" | sed 's/^/            /'; fi; }

echo "==> Cuenta de servicio svc-panel (no está en ningún grupo: no entra a ningún equipo)"
if ! ipa user-show svc-panel &>/dev/null; then
  read -rsp "Clave para svc-panel (12+ caracteres, letras y números): " C; echo
  printf '%s\n' "$C" | ipa user-add svc-panel --first=Servicio --last=Panel --shell=/sbin/nologin --password >/dev/null && echo "  ok        creada svc-panel"
  unset C
fi
# La clave asignada por admin nace vencida; a una cuenta de servicio se le quita el vencimiento
run ipa user-mod svc-panel --setattr=krbPasswordExpiration=20991231235959Z

echo "==> Privilegio con solo lo que el panel necesita"
run ipa privilege-add "Panel Arali" --desc="Listar, crear, asignar a grupo y bloquear usuarios"
# "Read UPG Definition": user_add lo lee para crear el grupo privado del usuario. "Unlock User" también escribe nsAccountLock: con él se deshabilita y habilita. La lectura ya la tiene todo autenticado.
PERMISOS=("System: Add Users" "System: Read UPG Definition" "System: Modify Group Membership" "System: Unlock User" "System: Change User password")
for p in "${PERMISOS[@]}"; do run ipa privilege-add-permission "Panel Arali" --permissions="$p"; done

echo "==> Rol que une la cuenta con el privilegio"
run ipa role-add "Panel Arali" --desc="Cuenta de servicio del panel web (R10)"
run ipa role-add-privilege "Panel Arali" --privileges="Panel Arali"
run ipa role-add-member "Panel Arali" --users=svc-panel

echo "==> Servicio HTTP de app01 para su certificado (lo firma la CA de FreeIPA)"
run ipa service-add HTTP/app01.$D --force          # --force: no usamos DNS, app01 se resuelve por /etc/hosts

echo "==> Resumen"
ipa role-show "Panel Arali" | grep -E "Role name|Member users|Privileges"
ipa privilege-show "Panel Arali" | grep -E "Permissions"
ipa user-show svc-panel --all | grep -E "Member of|Password expiration|Login shell"
