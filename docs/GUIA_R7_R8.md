# Trabajo 3 · Guía R7 (carpetas) y R8 (proxy)

Escrito por Deiner (con ayuda de Claude) · lo ejecuta Warner en las VM.

| Archivo | Dónde corre | Para qué |
|---|---|---|
| `dir01/r7_r8_directorio.sh` | dir01 | Grupo `empleados`, servicio HBAC `sshd-sftp` y su regla |
| `app01/carpetas.sh` + `sshd_sftp_config` + `sshd-sftp.service` | app01 | `/srv/arali` con los permisos de P-05 y el SFTP en el puerto 2222 |
| `app01/proxy.sh` + `squid.conf` + `sitios_bloqueados.txt` | app01 | Squid con autenticación del directorio y reglas por grupo |
| `app01/reporte_proxy.sh` | app01 | Reporte por usuario: sitios más visitados y denegados |
| `pc01/probar_carpetas.sh` | pc01 | Prueba de R7 por SFTP (cumplimiento y rechazo) |
| `pc01/probar_proxy.sh` | pc01 | Prueba 7 |

## Decisión de diseño: dos servicios SSH en app01

La matriz de R5 no deja a ventas ni a externos **iniciar sesión** en app01, pero R7 les pide usar sus carpetas **por SFTP** en app01. Con un solo SSH, la regla HBAC que los rechaza también les cerraría las carpetas.

- **Puerto 22 (`sshd`)**: sesión normal. HBAC solo permite ti y finanzas.
- **Puerto 2222 (`sshd-sftp`)**: solo SFTP, sin terminal (`ForceCommand internal-sftp`). OpenSSH usa el nombre del programa como servicio PAM, así que un enlace `sshd-sftp → sshd` hace que SSSD pregunte a HBAC por el servicio **sshd-sftp**, que tiene su propia regla para los cuatro departamentos.

Los permisos de cada carpeta los siguen dando los grupos y las ACL, igual que en el Taller 8.

## Decisión de diseño: autenticación del proxy

- **Clave**: `basic_ldap_auth` hace un *bind* LDAP con StartTLS a dir01 como `uid=<usuario>,cn=users,...`. No necesita búsqueda anónima (prohibida por R2) ni la cuenta de admin. Una cuenta deshabilitada no puede hacer bind, así que la prueba 10 también aplica al proxy.
- **Grupo**: `ext_unix_group_acl` pregunta al sistema de app01, que lo resuelve por SSSD.
- **Orden de reglas**: externos se niega → TI pasa → Ventas fuera de horario se niega → la lista negra se niega → Ventas y Finanzas pasan → el resto se niega.

---

## 0. Preparar
1. Instantánea de las 3 VM: `antes-r7-r8`.
2. Traer los archivos: en Git Bash `git pull` y luego (PowerShell, en la carpeta del repo):
   ```powershell
   scp -P 2210 dir01/r7_r8_directorio.sh localadmin@127.0.0.1:~/trabajo3/dir01/
   scp -P 2220 -r app01 localadmin@127.0.0.1:~/trabajo3/
   scp -J localadmin@127.0.0.1:2220 -r pc01 localadmin@192.168.50.30:~/trabajo3/
   ```
3. Claves para las pruebas (en dir01): a quien no tenga clave conocida, una temporal.
   ```bash
   ipa passwd maria.castillo
   ipa passwd pablo.jimenez
   ```
   El script de prueba de pc01 hace `kinit` y les pide cambiarla la primera vez.

## 1. Directorio (dir01)
```bash
cd ~/trabajo3/dir01 && chmod +x *.sh && kinit admin && ./r7_r8_directorio.sh
```
Al final: `sofia.vargas sshd False` y `sshd-sftp True`.
📸 **18_R7_directorio_sftp**

## 2. Carpetas (app01)
```bash
cd ~/trabajo3/app01 && chmod +x *.sh && sudo ./carpetas.sh
id jose.alvarado        # debe incluir empleados (grupo anidado)
```
📸 **19_R7_carpetas_permisos**

## 3. Prueba de R7 (pc01)
```bash
cd ~/trabajo3/pc01 && chmod +x *.sh && ./probar_carpetas.sh
```
Pide la clave de cada persona una vez (6 claves). Todo el bloque de cumplimiento debe decir PERMITIDO y el de rechazo DENEGADO. Al final, jose no puede abrir sesión en app01 por el puerto 22.
📸 **20_R7_sftp_cumple_y_rechazo**

Comprobar que HBAC vio el servicio correcto (en app01):
```bash
sudo journalctl --since "-15 min" --no-pager | grep -E "sshd-sftp\[[0-9]+\]: Accepted|pam_sss\(sshd:account\)" | tail -n 8
```
SSSD solo registra los rechazos. Deben verse los `sshd-sftp[...]: Accepted` de jose y pablo (puerto 2222) junto al `pam_sss(sshd:account): Access denied` de jose en el puerto 22: misma persona, distinto servicio HBAC.
📸 **21_R7_registro_sshd_sftp**

## 4. Proxy (app01)
```bash
sudo ./proxy.sh
```
Debe decir `squid.conf sin errores`, `active` y mostrar el puerto 3128.

Probar el helper a mano (escriban `diego.araya SuClave` y Enter; Ctrl+D para salir):
```bash
/usr/lib/squid/basic_ldap_auth -v 3 -Z -H ldap://dir01.mora.arali.test -b cn=users,cn=accounts,dc=mora,dc=arali,dc=test -u uid
```
`OK` con la clave buena, `ERR` con una mala.
📸 **22_R8_squid_instalado**

## 5. Prueba 7 (pc01)
```bash
./probar_proxy.sh
```
| Caso | Esperado |
|---|---|
| Sin credenciales | DENEGADA (407) |
| Ventas a una red social | BLOQUEADA |
| TI a una red social | PERMITIDA |
| Sin pasar por el proxy | SIN CONEXIÓN |

⚠️ Ventas solo navega **lunes a viernes de 7:00 a 18:00**. De noche, jose sale BLOQUEADO también en google: eso demuestra el horario. Para mostrar que la red social se bloquea **por la lista**, está el caso de Finanzas (carlos), que no tiene horario. Si pueden, repitan la prueba un día entre semana antes de las 18:00.
📸 **23_P7_navegacion**

## 6. Reporte (app01)
```bash
sudo reporte_proxy.sh                  # todas las personas
sudo reporte_proxy.sh jose.alvarado    # una persona
```
📸 **24_R8_reporte**

## Para la defensa
- **setgid (2) en las carpetas**: todo lo que se crea adentro toma el grupo del departamento, no el de la persona.
- **ACL por defecto `d:g::rwx`**: los archivos nuevos nacen editables por el grupo, así luis puede editar el informe de sofia.
- **sticky (1) en publico**: cada quien escribe, pero solo el dueño borra.
- **Las ACL guardan el UID**, no el nombre: como el UID viene del directorio, es el mismo en todos los equipos.
- **`credentialsttl 2 minutes` y `ttl=60`**: Squid vuelve a validar la clave cada 2 minutos y el grupo cada minuto. Por eso una baja o un cambio de departamento (pruebas 9 y 10) se reflejan pronto. En app01 se puede forzar con `sudo sss_cache -E`.
- **¿Por qué no Kerberos en el proxy?** Se puede (Negotiate), pero la prueba 7 pide credenciales del directorio y Basic sobre LDAP con StartTLS lo cumple. Es una mejora para mencionar.
- **Basic viaja en base64 entre pc01 y app01**, que no es cifrado. Es tráfico de la red interna, pero es un riesgo para la parte 4 de la investigación.
