# Trabajo 3 · Guía para la revisión de avance (lunes 30 de noviembre)

Ruta B (FreeIPA) · dominio `mora.arali.test` · reino `MORA.ARALI.TEST`

En el avance se revisa: **dir01 instalado con los 20 usuarios (R1)**, **pc01 iniciando sesión con una cuenta del directorio (R3)** y **el diagrama** (`docs/diagrama.png`).

Tiempo estimado: unas 3 horas, casi todo esperando instalaciones.

---

## 0. VirtualBox

### 0.1 Red solo anfitrión
Archivo → Herramientas → Administrador de red → pestaña *Host-only Networks*. Si no hay una, créala.
Debe quedar en `192.168.56.1 / 255.255.255.0`. El servidor DHCP puede quedar activo porque las VM usan IP fija.

### 0.2 Crear las 3 VM

| VM | Sistema | RAM | CPU | Disco | Adaptador 1 | Adaptador 2 | Adaptador 3 |
|---|---|---|---|---|---|---|---|
| dir01 | Rocky Linux 9 (ISO *minimal* o *dvd*) | 4096 MB | 2 | 20 GB | NAT | Red interna `arali-net` | Solo anfitrión |
| app01 | Ubuntu Server 24.04 | 4096 MB | **1** | 20 GB | NAT | Red interna `arali-net` | Solo anfitrión |
| pc01 | Ubuntu Server 24.04 | 2048 MB | 1 | 15 GB | NAT (**se quita al final**) | Red interna `arali-net` | — |

Usa **Rocky 9 y no Rocky 10**: Rocky 10 exige un CPU x86-64-v3 que VirtualBox muchas veces no expone y la VM no arranca.

El nombre de la red interna tiene que escribirse **igual** en las tres: `arali-net`.

### 0.3 Reenvío de puertos (Adaptador 1 NAT → Avanzado → Reenvío de puertos)

| VM | Anfitrión | Invitado |
|---|---|---|
| dir01 | 2210 | 22 |
| app01 | 2220 | 22 |
| pc01 | 2230 | 22 (se pierde al quitar el NAT) |

### 0.4 Instalar los sistemas
- **Rocky**: "Minimal Install". En *Red y nombre de equipo* activa solo el adaptador NAT (enp0s3). Crea un usuario local **`localadmin`** marcado como administrador. Esta es la cuenta de emergencia que pide el enunciado.
- **Ubuntu**: deja la red por defecto, marca **Install OpenSSH server** y crea el usuario **`localadmin`**.
- Al terminar, en cada VM: `ip -br link` debe mostrar `enp0s3`, `enp0s8` (y `enp0s9` en dir01/app01). Si los nombres son otros, al correr los scripts pon por ejemplo `sudo IF_INT=enp0s9 ./script.sh`.

📌 **Instantánea** de las tres VM: `base-limpia`.

---

## 1. Copiar el repositorio a las VM (desde PowerShell en Windows)

```powershell
scp -P 2210 -r trabajo3 localadmin@127.0.0.1:~
scp -P 2220 -r trabajo3 localadmin@127.0.0.1:~
scp -P 2230 -r trabajo3 localadmin@127.0.0.1:~
```

---

## 2. dir01: instalar FreeIPA

```powershell
ssh -p 2210 localadmin@127.0.0.1
```
```bash
cd ~/trabajo3 && sudo ./dir01/instalar_dir01.sh
```
El script fija las IP, el nombre `dir01.mora.arali.test`, el `/etc/hosts`, el firewall por zonas e instala FreeIPA. Pide dos claves:
- **admin**: la de administrar FreeIPA (consola web y `kinit admin`).
- **Directory Manager**: la de emergencia del LDAP. Tiene que ser distinta. Guárdala en un gestor de claves y **nunca en el repositorio**.

Debe terminar con `ipactl status` mostrando todos los servicios en `RUNNING`.

Cierra la sesión y vuelve a entrar para ver el prompt nuevo: `[2026-11-28 19:30] localadmin@dir01.mora.arali.test:~$`.

**Consola web desde Windows.** Abre el Bloc de notas **como administrador** y en `C:\Windows\System32\drivers\etc\hosts` agrega:
```
192.168.56.10  dir01.mora.arali.test
192.168.56.20  app01.mora.arali.test
```
Luego entra a `https://dir01.mora.arali.test` como `admin`. Va a salir una advertencia de certificado porque la CA es la de ustedes. Para quitarla, importen `/etc/ipa/ca.crt` en Windows: eso sirve como evidencia de R2 más adelante.

📌 **Instantánea** de dir01: `ipa-instalado`.

---

## 3. dir01: carga masiva (R1)

```bash
kinit admin
cd ~/trabajo3/carga
./carga_masiva.sh usuarios.csv
```
Pide una **clave temporal** común, por ejemplo `Temporal.Arali2026`. FreeIPA la deja vencida, así que cada persona la cambia en su primer ingreso, igual que P-02 en el Taller 8.

Verificación:
```bash
clear
export LC_ALL=C      # ipa responde en inglés para que los grep encuentren las etiquetas
ipa user-find --sizelimit=0 | grep "User login" | wc -l     # 21 = 20 + admin
for g in ventas finanzas ti externos ti-admin ti-soporte; do ipa group-show $g | grep -E "Group name|Member users"; done
ipa user-show pablo.jimenez --all | grep -i expiration       # cuenta temporal del auditor
```
📸 **01_R1_carga_masiva**: la salida del script con el resumen `Creados: 20`
📸 **02_R1_grupos**: la verificación de arriba
📸 **03_R1_consola_web**: en la consola web, Identidad → Usuarios con la lista

---

## 4. Unir app01 y pc01 (R3)

📌 **Instantánea** de app01 y pc01: `antes-de-unir`.

**app01**
```powershell
ssh -p 2220 localadmin@127.0.0.1
```
```bash
cd ~/trabajo3 && sudo ./clientes/unir_cliente.sh app01
```
Cuando pregunte `Proceed with fixed values and no DNS discovery?` responde **yes**, y en `User authorized to enroll computers` escribe **admin** con su clave.
El script termina mostrando `getent passwd diego.araya`: eso significa que el cliente ya ve el directorio.

**pc01**: lo mismo con el puerto 2230 y `sudo ./clientes/unir_cliente.sh pc01`.

**Quitar internet a pc01** (R9 lo exige y ya queda listo):
1. Apaga pc01: `sudo poweroff`.
2. VirtualBox → pc01 → Configuración → Red → Adaptador 1 → desmarca *Habilitar adaptador de red*.
3. Enciende pc01.

A partir de aquí pc01 solo se alcanza desde la red interna. Para usarlo desde Windows, salta por app01:
```powershell
ssh -J localadmin@127.0.0.1:2220 localadmin@192.168.50.30
```

---

## 5. Prueba de R3 en pc01 (la que se muestra el lunes)

```powershell
ssh -J localadmin@127.0.0.1:2220 sofia.vargas@192.168.50.30
```
Escribe la clave temporal. Te dice que está vencida: escribe otra vez la temporal y luego la nueva dos veces (por ahora la política es la de fábrica, 8 caracteres; en R4 se cambia). Vuelve a entrar con la nueva y ejecuta:
```bash
clear
hostname -f; date
grep sofia.vargas /etc/passwd || echo "sofia.vargas NO está en /etc/passwd"
getent passwd sofia.vargas
id
pwd; ls -ld $HOME
ping -c1 -W2 8.8.8.8 || echo "pc01 sin salida directa a internet"
```
📸 **04_R3_pc01_login_directorio**: debe verse que no está en `/etc/passwd`, que `getent` sí la encuentra (viene de SSSD), que `id` muestra `ventas` y que la carpeta `/home/sofia.vargas` existe.

Repite en app01 con alguien de TI, por ejemplo `diego.araya`:
📸 **05_R3_app01_login_directorio**

En dir01, para ver que FreeIPA registró los equipos:
```bash
ipa host-find | grep "Host name"
```
📸 **06_R3_equipos_unidos**

---

## 6. Lo que deben saber explicar el lunes (los dos)

**Qué pasa cuando sofia entra a pc01:**
1. `sshd` le pasa el usuario a PAM, y PAM a **SSSD**.
2. SSSD le pide a dir01 un **tique de Kerberos (TGT)** con la clave de sofia. Si la clave está mal, Kerberos lo rechaza. La clave nunca se manda en texto plano por la red.
3. Con el tique del equipo, SSSD consulta **LDAP** en dir01 para traer el UID, los grupos y el shell. Por eso `getent` y `id` funcionan aunque sofia no esté en `/etc/passwd`.
4. SSSD revisa las reglas **HBAC** (quién puede entrar a qué equipo). Por ahora existe la regla `allow_all`; en R5 se reemplaza por la matriz.
5. En la fase *session* de PAM, `pam_mkhomedir` crea `/home/sofia.vargas` copiando `/etc/skel`.
6. SSSD guarda los datos en caché. Por eso un cambio en el directorio puede tardar en verse en el cliente; se limpia con `sudo sss_cache -E`. Esto sirve para la pregunta del informe.

**Por qué la hora importa:** Kerberos rechaza tiques si los relojes difieren más de 5 minutos. Por eso dir01 da la hora a los clientes con chrony (`chronyc sources` en el cliente debe mostrar `dir01`).

**Por qué FreeIPA y no OpenLDAP:** trae integrados LDAP, Kerberos, CA, políticas de clave por grupo, HBAC y sudo. Eso cubre R2, R4, R5 y R6 desde un solo lugar. La justificación completa va en la tabla comparativa de la investigación.

---

## 7. Si algo falla

| Síntoma | Causa probable y solución |
|---|---|
| `ipa-server-install` se queja del nombre | `hostname -f` debe dar `dir01.mora.arali.test` y `getent hosts dir01.mora.arali.test` debe dar 192.168.50.10, no 127.0.0.1. |
| La instalación se cae a la mitad | Vuelve a la instantánea `base-limpia`; es más rápido que `ipa-server-install --uninstall`. |
| El cliente dice `Clock skew too great` | Hora desfasada: en dir01 `chronyc tracking`; en el cliente `sudo chronyc makestep`. |
| Al re-unir un cliente dice que el host ya existe | Pasa si volviste a una instantánea. En dir01: `ipa host-del pc01.mora.arali.test` y se repite. |
| SSH rechaza la clave de un usuario del directorio | En el cliente `sudo sshd -T | grep -i -E "passwordauth|kbdinteractive"`: deben estar en `yes`. Revisa `/etc/ssh/sshd_config.d/`. |
| `getent passwd usuario` no devuelve nada | `sudo systemctl status sssd` y `sudo journalctl -u sssd -n 30`. Confirma el ping a dir01 y el firewall de dir01 (zona `internal` en enp0s8). |
| No se crea la carpeta personal | `grep mkhomedir /etc/pam.d/common-session`. Si no aparece: `sudo pam-auth-update --enable mkhomedir`. |

Anoten cada problema que salga: va en la sección "problemas encontrados" del informe.
