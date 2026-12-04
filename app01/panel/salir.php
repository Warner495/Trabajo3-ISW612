<?php
// Trabajo 3 ISW-612 · R10 · Cerrar sesión
require __DIR__ . '/lib.php';
if (!empty($_SESSION['usuario'])) {
    registrar('cierre de sesión', $_SESSION['usuario'], 'ok');
}
$_SESSION = [];
session_destroy();
header('Location: index.php');
