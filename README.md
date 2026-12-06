# Trabajo 3 ISW-612 · Directorio centralizado para Aralí Logística

UTN San Carlos · Prof. Marcos Castro · Warner Mora y Deiner Brenes
**Ruta B: FreeIPA** · dominio `mora.arali.test` · reino `MORA.ARALI.TEST`

Aralí pasa de cuentas locales en cada equipo (Taller 8) a un directorio único: una persona tiene una sola cuenta y una sola contraseña. Con esa cuenta entra a los equipos que le corresponden, a sus carpetas, al proxy y al panel web. Al deshabilitarla en un solo lugar pierde el acceso a todo.

## Arquitectura

![Diagrama](docs/diagrama.png)

| VM | Sistema | Red interna | Solo anfitrión | Función |
|---|---|---|---|
| dir01.mora.arali.test | Rocky Linux 9 (4 GB, 2 CPU) | 192.168.50.10 | 192.168.56.10 | FreeIPA: 389 DS (LDAP), Kerberos, CA propia, API |
| app01.mora.arali.test | Ubuntu Server 24.04 (4 GB, 1 CPU) | 192.168.50.20 | 192.168.56.20 | Carpetas (SFTP), proxy Squid, panel web. Cliente IPA |
| pc01.mora.arali.test | Ubuntu Server 24.04 (2 GB, 1 CPU) | 192.168.50.30 | — | Estación de trabajo sin internet. Cliente IPA |

Los nombres se resuelven con `/etc/hosts`, no con el DNS de FreeIPA. Por eso algunos comandos llevan `--no-host-dns` o `--force`. La administración desde Windows entra por los reenvíos de puertos de VirtualBox: 2210 a dir01 y 2220 a app01. A pc01 se llega saltando por app01 (`ssh -J`).

## Estructura del repositorio

```
verificar.sh                  Verificación final: se corre en cada VM y marca OK/FALLA por requisito
dir01/
  instalar_dir01.sh           R1  Instalación de FreeIPA (red, nombres, firewall inicial, servidor, NTP)
  politicas.sh                R4 R5 R6  Contraseñas, grupos de equipos, reglas HBAC y sudo
  proteger_ldap.sh            R2  Sin consultas anónimas y sin bind en texto plano
  r7_r8_directorio.sh         R7 R8  Grupo empleados, servicio HBAC sshd-sftp y su regla
  firewall.sh                 R9  firewalld por zonas
  panel_directorio.sh         R10 Cuenta svc-panel, privilegio y rol mínimos, servicio HTTP/app01
clientes/unir_cliente.sh      R3  Une app01 o pc01 al dominio (red, hora, ipa-client-install)
carga/
  usuarios.csv                20 usuarios: 8 del Taller 8, la pareja y 10 más
  carga_masiva.sh             R1  Crea grupos y usuarios desde el CSV
app01/
  carpetas.sh                 R7  /srv/arali con setgid, sticky y ACL; segundo sshd solo SFTP (2222)
  sshd_sftp_config, sshd-sftp.service
  squid.conf, sitios_bloqueados.txt, proxy.sh   R8  Proxy autenticado contra el directorio
  reporte_proxy.sh            R8  Sitios visitados y denegados por persona
  firewall.sh                 R9  ufw con entrada denegada
  panel.sh, panel-arali.conf  R10 Apache + PHP con certificado de la CA de FreeIPA
  panel/                      R10 Aplicación del panel (PHP)
pc01/
  firewall.sh                 R9  ufw con entrada y salida denegadas
  probar_carpetas.sh          Prueba de R7 (17 casos por SFTP)
  probar_proxy.sh             Prueba 7 (407 / 403 / 200 / sin conexión)
  probar_red.sh               Prueba de R9
docs/
  puertos.md                  Tabla de puertos por equipo y por qué se abre cada uno (R9)
  bitacora_ia.md              Bitácora de uso de IA
  diagrama.png                Diagrama de arquitectura
  informe.docx                Informe (incluye problemas encontrados y pruebas); se entrega en PDF
  investigacion.docx          Investigación (partes 1 a 4); va como anexo del informe
evidencias/                   Todas las capturas; el informe usa las necesarias y las demás quedan aquí
capturas/                     Archivos .pcap de la prueba 2
```

## Preparar VirtualBox

| VM | RAM | CPU | Disco | Adaptador 1 | Adaptador 2 | Adaptador 3 | Reenvío SSH |
|---|---|---|---|---|---|---|---|
| dir01 (Rocky Linux 9) | 4096 MB | 2 | 20 GB | NAT | Red interna `arali-net` | Solo anfitrión | 2210 → 22 |
| app01 (Ubuntu Server 24.04) | 4096 MB | 1 | 20 GB | NAT | Red interna `arali-net` | Solo anfitrión | 2220 → 22 |
| pc01 (Ubuntu Server 24.04) | 2048 MB | 1 | 15 GB | NAT (se quita al final) | Red interna `arali-net` | — | — |

- La red solo anfitrión queda en `192.168.56.1/24`. Las VM usan IP fija, que ponen los scripts.
- Se usa Rocky 9 y no 10: Rocky 10 exige un CPU x86-64-v3 que VirtualBox muchas veces no expone.
- app01 con 1 CPU: con 2 se colgaba al arrancar en el equipo anfitrión (núcleos híbridos).
- En cada VM se crea la cuenta local `localadmin` (administrador), que es la cuenta de emergencia. Ubuntu con OpenSSH server.
- Si las interfaces no se llaman `enp0s3`, `enp0s8` y `enp0s9`, se indica al correr el script, por ejemplo `sudo IF_INT=enp0s9 ./script.sh`.

## Reproducir la instalación

Se copia la carpeta del repositorio a cada VM (`scp -P 2210 -r trabajo3 localadmin@127.0.0.1:~` para dir01, 2220 para app01 y `scp -J localadmin@127.0.0.1:2220 ...` para pc01). Luego se ejecuta en este orden. Los scripts piden las contraseñas al ejecutarse.

| # | VM | Comando | Requisito |
|---|---|---|---|
| 1 | dir01 | `sudo ./dir01/instalar_dir01.sh` | R1 |
| 2 | dir01 | `kinit admin && cd carga && ./carga_masiva.sh usuarios.csv` | R1 |
| 3 | app01 | `sudo ./clientes/unir_cliente.sh app01` | R3 |
| 4 | pc01 | `sudo ./clientes/unir_cliente.sh pc01` y después deshabilitar su adaptador NAT | R3 |
| 5 | dir01 | `./dir01/politicas.sh` (con tique de admin) | R4 R5 R6 |
| 6 | dir01 | `sudo ./dir01/proteger_ldap.sh` | R2 |
| 7 | dir01 | `./dir01/r7_r8_directorio.sh` | R7 R8 |
| 8 | app01 | `sudo ./app01/carpetas.sh` y `sudo ./app01/proxy.sh` | R7 R8 |
| 9 | las 3 | `sudo ./<vm>/firewall.sh` (dir01, luego app01, luego pc01) | R9 |
| 10 | dir01 | `./dir01/panel_directorio.sh` (con tique de admin) | R10 |
| 11 | app01 | `sudo ./app01/panel.sh` | R10 |
| 12 | las 3 | `./verificar.sh` (en dir01 con `kinit admin` antes) | Todos |

Los scripts se pueden volver a correr: lo que ya existe se deja como está.

## Pruebas

Los scripts de `pc01/` repiten en vivo las pruebas que más pasos tienen: `probar_carpetas.sh` (R7), `probar_proxy.sh` (prueba 7) y `probar_red.sh` (R9). Las diez pruebas de aceptación, con su evidencia, están en el informe.

## Requisitos y dónde se cumplen

| Req. | Qué se hizo |
|---|---|
| R1 | FreeIPA 4.13 en dir01. Carga masiva de 20 usuarios en sus departamentos y roles, desde un CSV |
| R2 | 389 DS solo responde el rootDSE a anónimos (`nsslapd-allow-anonymous-access=rootdse`) y exige TLS o GSSAPI para autenticarse (`nsslapd-require-secure-binds=on`). La CA propia de FreeIPA firma los certificados |
| R3 | app01 y pc01 unidos con `ipa-client-install`: SSSD, Kerberos, home creado al primer inicio y hora sincronizada |
| R4 | Política general: 12 caracteres, 3 tipos, historial 5, vigencia de 1 a 90 días, bloqueo tras 5 fallos por 15 min y sin el nombre de usuario. Grupo `ti` con una política más estricta (16 caracteres, 60 días). El bloqueo se cuenta en el KDC, así que vale en todos los equipos a la vez |
| R5 | Reglas HBAC por grupo de equipos: TI entra a los 3, Finanzas a app01 y pc01, Ventas y externos solo a pc01. La regla `allow_all` está deshabilitada |
| R6 | Sudo desde el directorio: `ti-admin` todo en los 3 equipos; `ti-soporte` solo reiniciar servicios y ver registros en app01 y pc01, con `--no-pager` para que no pueda abrir una shell |
| R7 | `/srv/arali` en app01 con las mismas reglas del Taller 8 (setgid, sticky en publico, ACL para maria y pablo). Se accede por SFTP en el puerto 2222 con un servicio HBAC propio: Ventas usa sus carpetas sin poder abrir una terminal en app01 |
| R8 | Squid pide usuario y clave del directorio (bind LDAP con StartTLS). Usa los grupos de SSSD para las reglas: lista de sitios bloqueados, horario de Ventas y externos sin navegación (403). Incluye un reporte por persona |
| R9 | dir01 con firewalld por zonas: los puertos del directorio solo en la red interna. app01 con entrada denegada. pc01 con entrada y salida denegadas, de modo que solo navega por el proxy. Tabla en `docs/puertos.md` |
| R10 | Panel web en `https://app01.mora.arali.test`. Toda persona inicia sesión y cambia su clave. TI además crea usuarios, cambia el departamento, deshabilita, habilita y quita bloqueos. Usa la cuenta `svc-panel`, con un rol de 5 permisos, y deja una bitácora de cada acción con persona, IP y resultado |

## Ruta B: requisitos adicionales

| Requisito | Estado | Cómo |
|---|---|---|
| SSO con Kerberos | Hecho | `kinit` en pc01 y luego `ssh app01.mora.arali.test` entra sin pedir clave (GSSAPI). Con `ssh -K` el tique también se reenvía a app01 |
| OTP para una cuenta de TI | Hecho | diego.araya con `ipa otptoken-add` (TOTP en una app autenticadora) y `ipa user-mod --user-auth-type=otp`. Al iniciar sesión se escribe la clave seguida del código |
| 5 operaciones de consola repetidas con la CLI `ipa` | Hecho | Las mismas operaciones del panel, hechas con `ipa user-add`, `group-add-member`, `user-disable`, `user-enable` y `user-unlock` |

## Verificación final

`verificar.sh` revisa en la VM donde se corre que cada requisito siga en pie. Solo lee, no cambia nada y no pide ni muestra contraseñas:

```bash
# dir01
kinit admin && ./verificar.sh
# app01 y pc01
./verificar.sh
```

Cada línea sale como `[ OK ]`, `[FALLA]` o `[AVISO]`. Al final aparece un resumen, y la salida completa queda en `~/verificacion_<equipo>_<fecha>.txt`. El script termina con error si algo falló.

| VM | Qué revisa |
|---|---|
| dir01 | Servicios de FreeIPA, los 20 usuarios y los grupos, LDAP anónimo y sin TLS rechazado, las dos políticas de contraseña, la matriz HBAC con `ipa hbactest`, las reglas de sudo, el servicio sshd-sftp, las zonas del firewall, que el rol del panel tenga exactamente 5 permisos y si hay alguna cuenta con OTP |
| app01 | Unión al dominio y hora, permisos y ACL de `/srv/arali`, sshd-sftp en 2222, Squid (configuración válida y escuchando solo en la red interna), ufw, certificado del panel firmado por la CA y renovado por certmonger, el panel respondiendo 200 y `lib.php` 403, permisos de `svc.ini` y la bitácora del panel |
| pc01 | Unión al dominio y hora, salida denegada, que llegue a dir01 y app01 por los puertos necesarios, que no tenga internet directo y que el proxy pida clave (407) |

## Seguridad del repositorio

- Ningún script ni documento guarda contraseñas: se piden al ejecutar (`read -s` o el prompt de `ipa`).
- La clave de `svc-panel` vive solo en `/etc/panel-arali/svc.ini` de app01 (640 root:www-data).
- Los `.pcap` de la prueba 2 usan una clave de prueba que no corresponde a ninguna cuenta real.
- Las capturas del informe no muestran claves: la temporal que genera el panel se tapa.

## Grupos

| Grupo | Uso |
|---|---|
| ventas, finanzas, ti, externos | Departamentos (R1, R5, R7, R8) |
| empleados | Contiene a ventas, finanzas y ti. Carpeta `publico` (R7) |
| ti-admin | Rol administrador: sudo completo en los tres equipos (R6) |
| ti-soporte | Rol soporte: reiniciar servicios y ver registros en app01 y pc01 (R6) |
