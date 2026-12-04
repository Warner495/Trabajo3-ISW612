<?php
// Trabajo 3 ISW-612 · R10 · Inicio de sesión con la cuenta del directorio
require __DIR__ . '/lib.php';

if (!empty($_SESSION['usuario'])) {
    header('Location: panel.php');
    exit;
}

$mensaje = $_SESSION['aviso'] ?? '';
unset($_SESSION['aviso']);

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    revisar_csrf();
    $u = strtolower(trim((string) ($_POST['usuario'] ?? '')));
    $p = (string) ($_POST['clave'] ?? '');
    if (!usuario_valido($u) || $p === '') {
        $mensaje = 'Escriba su usuario (nombre.apellido) y su contraseña.';
    } else {
        $r = ipa_login($u, $p);
        if ($r === 'ok') {
            session_regenerate_id(true);
            $_SESSION['usuario'] = $u;
            registrar('inicio de sesión', $u, 'ok');
            header('Location: panel.php');
            exit;
        }
        if ($r === 'password-expired') {
            $_SESSION['vencida'] = $u;               // debe cambiarla antes de entrar
            registrar('inicio de sesión', $u, 'clave vencida');
            header('Location: clave.php');
            exit;
        }
        registrar('inicio de sesión', $u, "rechazado: $r");
        $mensaje = 'Usuario o contraseña incorrectos, o la cuenta está bloqueada o deshabilitada.';
    }
}

encabezado('Iniciar sesión');
?>
<section class="tarjeta angosta">
  <h1>Iniciar sesión</h1>
  <p>Use su cuenta del directorio de Aralí.</p>
  <?php if ($mensaje): ?><p class="aviso"><?= e($mensaje) ?></p><?php endif; ?>
  <form method="post">
    <input type="hidden" name="csrf" value="<?= e(csrf()) ?>">
    <label>Usuario <input name="usuario" autocomplete="username" placeholder="nombre.apellido" required></label>
    <label>Contraseña <input name="clave" type="password" autocomplete="current-password" required></label>
    <button>Entrar</button>
  </form>
</section>
<?php pie();
