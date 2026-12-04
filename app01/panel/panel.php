<?php
// Trabajo 3 ISW-612 · R10 · Inicio del panel y funciones de TI
require __DIR__ . '/lib.php';

$yo = $_SESSION['usuario'] ?? null;
if (!$yo) {
    header('Location: index.php');
    exit;
}

// En cada página se vuelve a preguntar al directorio: una baja o un cambio de grupo se nota de inmediato
try {
    $mio = svc('user_show', [$yo], ['all' => true])['result'];
} catch (RuntimeException $ex) {
    $mio = null;
}
if (!$mio || !empty($mio['nsaccountlock'])) {
    registrar('sesión cerrada', $yo, 'cuenta deshabilitada o inexistente');
    $_SESSION = [];
    session_destroy();
    header('Location: index.php');
    exit;
}
$es_ti = in_array('ti', $mio['memberof_group'] ?? [], true);

$mensaje = '';
$clase = 'bien';

// ---------------------------------------------------------------- acciones (solo TI)
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    revisar_csrf();
    $accion = (string) ($_POST['accion'] ?? '');
    $u = strtolower(trim((string) ($_POST['usuario'] ?? '')));
    try {
        if (!$es_ti) {
            registrar($accion, $u, 'rechazado: no es de TI');
            throw new RuntimeException('Solo el grupo ti puede administrar cuentas.');
        }
        if (!usuario_valido($u) || in_array($u, PROTEGIDAS, true)) {
            throw new RuntimeException('Usuario no válido para esta acción.');
        }
        switch ($accion) {
            case 'crear':
                $depto = (string) ($_POST['departamento'] ?? '');
                $nombre = trim((string) ($_POST['nombre'] ?? ''));
                $apellido = trim((string) ($_POST['apellido'] ?? ''));
                if (!in_array($depto, DEPARTAMENTOS, true) || $nombre === '' || $apellido === '') {
                    throw new RuntimeException('Complete nombre, apellido y departamento.');
                }
                $temporal = clave_temporal();
                svc('user_add', [$u], [
                    'givenname' => $nombre, 'sn' => $apellido,
                    'userpassword' => $temporal, 'loginshell' => '/bin/bash',
                ]);
                svc('group_add_member', [$depto], ['user' => [$u]]);
                registrar('crear usuario', $u, "ok, departamento $depto");
                // La temporal se muestra una sola vez y no se guarda en la bitácora
                $mensaje = "Usuario $u creado en $depto. Clave temporal (vence al primer ingreso): $temporal";
                break;

            case 'departamento':
                $depto = (string) ($_POST['departamento'] ?? '');
                if (!in_array($depto, DEPARTAMENTOS, true)) {
                    throw new RuntimeException('Departamento no válido.');
                }
                $actual = svc('user_show', [$u], ['all' => true])['result']['memberof_group'] ?? [];
                foreach (array_intersect($actual, DEPARTAMENTOS) as $g) {
                    if ($g !== $depto) {
                        svc('group_remove_member', [$g], ['user' => [$u]]);
                    }
                }
                if (!in_array($depto, $actual, true)) {
                    svc('group_add_member', [$depto], ['user' => [$u]]);
                }
                registrar('cambiar departamento', $u, "ok, ahora $depto");
                $mensaje = "$u ahora pertenece a $depto.";
                break;

            case 'deshabilitar':
                if ($u === $yo) {
                    throw new RuntimeException('No puede deshabilitar su propia cuenta.');
                }
                svc('user_disable', [$u]);
                registrar('deshabilitar', $u, 'ok');
                $mensaje = "$u quedó deshabilitado: no entra a ningún equipo, ni al panel ni al proxy.";
                break;

            case 'habilitar':
                svc('user_enable', [$u]);
                registrar('habilitar', $u, 'ok');
                $mensaje = "$u quedó habilitado.";
                break;

            case 'desbloquear':
                svc('user_unlock', [$u]);
                registrar('desbloquear intentos', $u, 'ok');
                $mensaje = "Se borraron los intentos fallidos de $u.";
                break;

            default:
                throw new RuntimeException('Acción desconocida.');
        }
    } catch (RuntimeException $ex) {
        if ($es_ti && $accion !== '') {
            registrar($accion, $u, 'error: ' . $ex->getMessage());
        }
        $mensaje = $ex->getMessage();
        $clase = 'aviso';
    }
}

// ---------------------------------------------------------------- lista de usuarios (solo TI)
$usuarios = [];
if ($es_ti) {
    foreach (svc('user_find', [], ['all' => true, 'sizelimit' => 0])['result'] as $x) {
        $uid = $x['uid'][0];
        if (in_array($uid, PROTEGIDAS, true)) {
            continue;
        }
        $usuarios[] = [
            'uid' => $uid,
            'nombre' => trim(($x['givenname'][0] ?? '') . ' ' . ($x['sn'][0] ?? '')),
            'deptos' => array_values(array_intersect($x['memberof_group'] ?? [], DEPARTAMENTOS)),
            'activo' => empty($x['nsaccountlock']),
        ];
    }
    usort($usuarios, fn($a, $b) => strcmp($a['uid'], $b['uid']));
}

encabezado('Panel');
?>
<section class="tarjeta">
  <h1>Hola, <?= e(trim(($mio['givenname'][0] ?? '') . ' ' . ($mio['sn'][0] ?? ''))) ?></h1>
  <p>Grupos: <?= e(implode(', ', $mio['memberof_group'] ?? [])) ?>.
     Puede <a href="clave.php">cambiar su contraseña</a> desde aquí.</p>
  <?php if ($mensaje): ?><p class="<?= $clase ?>"><?= e($mensaje) ?></p><?php endif; ?>
</section>

<?php if ($es_ti): ?>
<section class="tarjeta">
  <h2>Crear usuario</h2>
  <form method="post" class="fila">
    <input type="hidden" name="csrf" value="<?= e(csrf()) ?>">
    <input type="hidden" name="accion" value="crear">
    <input name="usuario" placeholder="nombre.apellido" required>
    <input name="nombre" placeholder="Nombre" required>
    <input name="apellido" placeholder="Apellido" required>
    <select name="departamento"><?php foreach (DEPARTAMENTOS as $d): ?><option><?= e($d) ?></option><?php endforeach; ?></select>
    <button>Crear</button>
  </form>
</section>

<section class="tarjeta">
  <h2>Usuarios (<?= count($usuarios) ?>)</h2>
  <table>
    <tr><th>Usuario</th><th>Nombre</th><th>Departamento</th><th>Estado</th><th>Acciones</th></tr>
    <?php foreach ($usuarios as $x): ?>
    <tr class="<?= $x['activo'] ? '' : 'inactivo' ?>">
      <td><?= e($x['uid']) ?></td>
      <td><?= e($x['nombre']) ?></td>
      <td>
        <form method="post" class="fila">
          <input type="hidden" name="csrf" value="<?= e(csrf()) ?>">
          <input type="hidden" name="accion" value="departamento">
          <input type="hidden" name="usuario" value="<?= e($x['uid']) ?>">
          <select name="departamento">
            <?php foreach (DEPARTAMENTOS as $d): ?>
              <option <?= in_array($d, $x['deptos'], true) ? 'selected' : '' ?>><?= e($d) ?></option>
            <?php endforeach; ?>
          </select>
          <button class="chico">Asignar</button>
        </form>
      </td>
      <td><?= $x['activo'] ? 'Activo' : 'Deshabilitado' ?></td>
      <td>
        <form method="post" class="fila">
          <input type="hidden" name="csrf" value="<?= e(csrf()) ?>">
          <input type="hidden" name="usuario" value="<?= e($x['uid']) ?>">
          <?php if ($x['activo']): ?>
            <button class="chico peligro" name="accion" value="deshabilitar">Bloquear</button>
          <?php else: ?>
            <button class="chico" name="accion" value="habilitar">Desbloquear</button>
          <?php endif; ?>
          <button class="chico" name="accion" value="desbloquear" title="Borra los intentos fallidos (bloqueo de 15 min)">Quitar bloqueo por intentos</button>
        </form>
      </td>
    </tr>
    <?php endforeach; ?>
  </table>
</section>
<?php endif; ?>
<?php pie();
