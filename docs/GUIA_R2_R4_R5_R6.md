# Trabajo 3 · Guía R2, R4, R5 y R6 (todo se configura en dir01)

| Req. | Qué se logra | Dónde vive |
|---|---|---|
| R2 | Sin consulta anónima; bind sin TLS rechazado; CA propia | `dir01/proteger_ldap.sh` (389 DS) |
| R4 | Política general P-02/P-03 y política de TI (16 car., 60 días) | `ipa pwpolicy` |
| R5 | Matriz de acceso por grupo y equipo | Grupos de equipos + reglas HBAC |
| R6 | sudo de administrador y de soporte desde el directorio | Reglas `ipa sudorule` |

Pruebas de aceptación que quedan listas: **1, 2, 4, 5 y 6**.

---

## 0. Preparar

1. **Instantánea** de las 3 VM: `antes-politicas`.
2. **Paquetes de prueba en pc01**: pc01 no tiene internet, así que se le devuelve el NAT un momento.
   - Apaguen pc01 → Configuración → Red → Adaptador 1 → ✅ Habilitar (NAT) → Iniciar.
   - `ssh -p 2230 localadmin@127.0.0.1`
   - `sudo apt-get update && sudo apt-get install -y ldap-utils tcpdump krb5-user`
     (si pregunta por el reino Kerberos, Enter: ya está configurado)
   - `sudo poweroff` → Adaptador 1 ☐ deshabilitado → Iniciar.
3. **Copiar los scripts nuevos a dir01** (PowerShell, en la carpeta del repo):
   ```powershell
   scp -P 2210 dir01/politicas.sh dir01/proteger_ldap.sh localadmin@127.0.0.1:~/trabajo3/dir01/
   ```

---

## 1. R4, R5 y R6

En dir01:
```bash
cd ~/trabajo3/dir01 && chmod +x *.sh
kinit admin
./politicas.sh
```
⚠️ Desde aquí la política bloquea **cualquier** cuenta tras 5 claves malas, `admin` incluido. Escriban con cuidado.

Al final imprime la matriz calculada por el servidor. Debe quedar así:
```
usuario (grupo)          dir01    app01    pc01
diego.araya (ti)         Sí       Sí       Sí
carlos.solis (finanzas)  No       Sí       Sí
sofia.vargas (ventas)    No       No       Sí
pablo.jimenez (externos) No       No       Sí
```
📸 **07_R4_R5_R6_politicas**: la matriz y el resumen.
📸 **08_R5_consola_hbac**: consola web → Política → Control de acceso basado en host → Reglas HBAC.

## 2. R2

En dir01:
```bash
sudo ./proteger_ldap.sh
```
Antes del cambio la consulta anónima devuelve usuarios; después, no.
📸 **09_R2_proteccion_ldap**

Si algo de FreeIPA dejara de funcionar, se revierte con:
`sudo dsconf MORA-ARALI-TEST config replace nsslapd-allow-anonymous-access=on nsslapd-require-secure-binds=off`

---

## 3. Pruebas de aceptación

Se entra a pc01 por app01: `ssh -p 2220 localadmin@127.0.0.1` y desde ahí `ssh localadmin@pc01`.

### Prueba 1 · Consulta anónima desde pc01
```bash
clear; hostname -f; date
ldapsearch -x -H ldap://dir01.mora.arali.test -b dc=mora,dc=arali,dc=test "(uid=*)" uid
```
Debe responder `Inappropriate authentication (48)` o no devolver ninguna entrada.
📸 **10_P1_consulta_anonima**

### Prueba 2 · Bind sin cifrado y con cifrado, capturado
En el bind sin cifrado se usa **una clave falsa a propósito**: el .pcap va al repositorio y no puede contener una contraseña real.
```bash
clear; hostname -f; date
DN="uid=sofia.vargas,cn=users,cn=accounts,dc=mora,dc=arali,dc=test"
sudo tcpdump -i enp0s8 -w sin_cifrado.pcap host 192.168.50.10 and port 389 & sleep 2
ldapwhoami -x -H ldap://dir01.mora.arali.test -D "$DN" -w ClaveFalsaDePrueba123
sleep 2; sudo pkill tcpdump; sleep 1
sudo tcpdump -i enp0s8 -w con_cifrado.pcap host 192.168.50.10 and port 389 & sleep 2
ldapwhoami -x -ZZ -H ldap://dir01.mora.arali.test -D "$DN" -W
sleep 2; sudo pkill tcpdump; sleep 1
echo "--- ¿Se ve la clave en cada captura?"
sudo tcpdump -r sin_cifrado.pcap -A 2>/dev/null | grep -c ClaveFalsaDePrueba123
sudo tcpdump -r con_cifrado.pcap -A 2>/dev/null | grep -ci sofia
```
- Primer `ldapwhoami`: `Confidentiality required (13)` → **rechazado** (y la clave falsa sí aparece en la captura: viajó en texto plano).
- Segundo (`-ZZ` = StartTLS, pide la clave real de sofia): responde `dn:uid=sofia.vargas,...` → en la captura no aparece nada legible (0).
📸 **11_P2_bind_sin_y_con_cifrado**

Copiar los .pcap a Windows (PowerShell, carpeta del repo):
```powershell
scp -J localadmin@127.0.0.1:2220 "localadmin@192.168.50.30:~/*.pcap" capturas/
```
Ábranlos en Wireshark para el informe (filtro `ldap`): en el primero se ve el *bindRequest* con la clave falsa; en el segundo solo *StartTLS* y luego "Application Data".

### Prueba 4 · Ventas y Finanzas a app01
Desde la sesión de **app01** (localadmin):
```bash
clear; hostname -f; date
ssh sofia.vargas@app01.mora.arali.test     # ventas: debe rechazarla aunque la clave sea correcta
ssh carlos.solis@app01.mora.arali.test     # finanzas: entra (primer ingreso: cambia la temporal)
```
El rechazo de sofia en el registro de app01:
```bash
sudo journalctl -u ssh --since "-5 min" --no-pager | grep -i -E "sofia|denied" | tail -n 3
```
📸 **12_P4_ventas_rechazada_finanzas_entra**

### Prueba 5 · Bloqueo y clave débil
Con una cuenta de ventas que no usen en otra prueba, por ejemplo `karla.mendez` (primero denle una temporal conocida en dir01: `ipa passwd karla.mendez`).
1. Desde app01, 5 claves **malas** en pc01 (cada `ssh` permite 3 intentos; hagan dos conexiones):
   `ssh karla.mendez@pc01.mora.arali.test`
2. En dir01: `ipa user-status karla.mendez` → `Failed logins: 5`.
3. Ahora con la clave **correcta**: `ssh karla.mendez@pc01.mora.arali.test` → rechazada: está bloqueada en el servidor, por eso lo está en todos los equipos.
📸 **13_P5_bloqueo**

Clave débil: entren a pc01 como sofia y ejecuten `passwd`; pongan su clave actual y como nueva `hola123`.
Debe rechazarla (muy corta / pocas clases). Para TI, con diego: una de 13 caracteres (`Diego2026arali` tiene 14 → rechazada, pide 16).
📸 **14_P5_clave_debil**

Desbloquear a karla (en dir01): `ipa user-unlock karla.mendez`

### Prueba 6 · sudo -l
En pc01 o app01, como cada uno:
```bash
sudo -l      # diego.araya (ti-admin): (ALL : ALL) ALL
sudo -l      # elena.quesada (ti-soporte): solo systemctl restart/status y journalctl --no-pager
sudo -l      # sofia.vargas (ventas): "Sorry, user sofia.vargas may not run sudo"
```
Y que soporte no puede más que eso:
```bash
sudo systemctl restart ssh && echo "soporte reinició ssh"
sudo journalctl --no-pager -n 5
sudo cat /etc/shadow         # denegado
```
Para mostrar que no hay reglas locales para estas personas:
```bash
sudo grep -rv '^#' /etc/sudoers.d/ ; grep sudoers /etc/nsswitch.conf    # "sudoers: files sss"
```
📸 **15_P6_sudo_admin**, **16_P6_sudo_soporte**, **17_P6_sudo_ventas**

---

## Si un cambio no se ve en el cliente
SSSD guarda en caché usuarios, HBAC y sudo. Para que el cliente consulte de nuevo al servidor:
```bash
sudo sss_cache -E && sudo systemctl restart sssd
```
Esto va en el informe como respuesta a "por qué no se refleja de inmediato".

## Para la defensa
- **Bloqueo en todos los equipos**: el contador de intentos fallidos está en el KDC de dir01, no en cada cliente.
- **Política de TI**: FreeIPA aplica la política del grupo con menor número de prioridad; ti tiene prioridad 1.
- **Las políticas nuevas aplican al próximo cambio de clave**: una clave vieja de 14 caracteres de alguien de TI sigue valiendo hasta que la cambie o venza.
- **HBAC**: la decisión de entrar o no la toma SSSD en cada equipo con las reglas que baja del servidor; `allow_all` está deshabilitada.
- **`--no-pager`**: si soporte pudiera abrir `less` como root, escribiría `!sh` y tendría una shell de root.
- **La cuenta local `localadmin`** conserva su sudo local: es la cuenta de emergencia que pide el enunciado si el directorio no responde.
