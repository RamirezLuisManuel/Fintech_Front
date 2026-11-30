# Ecosistema de Comercio Digital Fintech — GestoPago (Web & Móvil)

**Asignatura:** Desarrollo de Aplicaciones Móviles / Aplicaciones Web Progresivas  
**Unidad II:** Desarrollo de un ecosistema de comercio digital mediante integración de servicios REST  

---

## 1. Arquitectura de la Solución

Este repositorio (`Fintech_front`) implementa el cliente multiplataforma desarrollado en **Flutter y Dart** que se compila y despliega de forma independiente para:
1. **Aplicación Web (Navegador / Static Site HTTPS en Render)**
2. **Aplicación Móvil (Android APK)**

Ambas aplicaciones comparten exactamente el mismo backend REST (`Fintech` — Spring Boot 3 / PostgreSQL / Redis) conectado en tiempo real a los servicios de **GestoPago**, sin duplicar lógica de negocio.

### Estructura del Proyecto (`lib/`)
* [`lib/main.dart`](lib/main.dart): Punto de entrada, tema ejecutivo Material 3 sin tintes lavanda (`#0F172A`, `#FFFFFF`, `#F8FAFC`) y limpieza defensiva de sesión al iniciar.
* [`lib/services/api_service.dart`](lib/services/api_service.dart): Cliente HTTP centralizado con tokens únicamente en memoria, control de **Sesión Única Activa** (`X-Session-Token`), renovación automática de JWT mientras hay actividad (`/auth/refresh`), expiración real por inactividad (5 min) y soporte de `--dart-define=API_BASE_URL=...` para entornos HTTPS.
* [`lib/utils/`](lib/utils/):
  * [`security_validators.dart`](lib/utils/security_validators.dart): Validación estricta de formularios (CURP, RFC, teléfono, contraseñas, nombres sin espacios, mayoría de edad +18) y detección activa anti-inyección SQL/XSS/DOM.
  * [`currency_formatter.dart`](lib/utils/currency_formatter.dart): Formato monetario con separadores de miles (`$1,000.00 MXN`).
  * [`session_close_handler.dart`](lib/utils/session_close_handler.dart), [`session_close_handler_web.dart`](lib/utils/session_close_handler_web.dart), [`session_close_handler_stub.dart`](lib/utils/session_close_handler_stub.dart): Cierre de sesión automático al cerrar pestaña o navegador (`pagehide`/`beforeunload` con `keepalive`).
* [`lib/widgets/`](lib/widgets/):
  * [`monograma.dart`](lib/widgets/monograma.dart), [`monograma_image_web.dart`](lib/widgets/monograma_image_web.dart), [`monograma_image_stub.dart`](lib/widgets/monograma_image_stub.dart): Componente reutilizable de logotipos oficiales de GestoPago (`https://gestopago.portalventas.net/sistema/images/gestopago/servicios/{idServicio}.png`) usando `<img>` nativo en Web (sin bloqueo CORS de CanvasKit) e `Image.network` en Móvil, con monograma de iniciales como respaldo ante `404`.
* [`lib/models/`](lib/models/):
  * [`product_model.dart`](lib/models/product_model.dart): Modelo del catálogo GestoPago (soporte completo para los 6 `tipoFront`: `1, 2, 4, 5, 30, 40`).
  * [`account_model.dart`](lib/models/account_model.dart): Perfil del titular (incluyendo `segundoNombre`) y cuentas bancarias con saldo disponible y retenido.
  * [`transaction_model.dart`](lib/models/transaction_model.dart): Modelo de transacciones con sanitización defensiva de errores de IP (`05`).
* [`lib/screens/`](lib/screens/):
  * [`login_screen.dart`](lib/screens/login_screen.dart): Inicio de sesión compartido Web/Móvil y detección de sesión activa en otro dispositivo.
  * [`two_factor_screen.dart`](lib/screens/two_factor_screen.dart): Pantalla dedicada de verificación **2FA** validada en servidor (Google Authenticator 6 dígitos o PIN 4 dígitos).
  * [`register_screen.dart`](lib/screens/register_screen.dart): Wizard de apertura de cuenta en 3 pasos con navegación por tecla `Enter` y catálogos relacionales en cascada.
  * [`account_created_screen.dart`](lib/screens/account_created_screen.dart): Entrega de cuenta digital, PIN único y vinculación de Google Authenticator mediante **código QR** o **clave manual**.
  * [`home_shell_screen.dart`](lib/screens/home_shell_screen.dart): Navegación adaptativa (sidebar en escritorio y `NavigationBar` en móvil) con Resumen y Tarjeta Digital Débito, Catálogo GestoPago, Historial de Compras y Seguridad/Perfil protegido con PIN.
  * [`product_detail_screen.dart`](lib/screens/product_detail_screen.dart): Ficha detallada del producto en pantalla completa.
  * [`purchase_dialog.dart`](lib/screens/purchase_dialog.dart): Flujo guiado de compra en pantalla completa (Captura → Confirmación con PIN → Comprobante Exitosa / Rechazada / Pendiente / Error de Comunicación).
  * [`transaction_detail_screen.dart`](lib/screens/transaction_detail_screen.dart): Detalle y comprobante de cada operación del historial en pantalla completa.

---

## 2. Endpoints REST Consumidos

Todas las respuestas siguen el formato estándar `GenericResponse<T>` (`codigo`: `0` = éxito, `1` = validación, `2` = negocio/proveedor):

| Módulo | Endpoint | Método | Parámetros / Headers | Códigos HTTP |
| :--- | :--- | :---: | :--- | :---: |
| **Pre-Login y Sesión Única** | `/api/v1/auth/pre-login` | `POST` | `{"correo", "password", "forceClosePrevious", "platform"}` | `200`, `401`, `410` |
| **Verificación 2FA (Servidor)** | `/api/v1/auth/verify-2fa` | `POST` | `{"correo", "password", "codigo2fa", "platform"}` | `200`, `400`, `401` |
| **Renovación de Token** | `/api/v1/auth/refresh` | `POST` | `{"correo", "refreshToken"}` | `200`, `401` |
| **Cierre de Sesión Seguro** | `/api/v1/auth/logout` | `POST` | `Authorization: Bearer <JWT>`, `{"correo"}` | `200` |
| **Registro / Onboarding** | `/api/v1/clientes` | `POST` | Datos personales, contacto, ocupación y domicilio | `201`, `400`, `409` |
| **Perfil y Cuentas** | `/api/v1/usuarios/perfil` | `POST` | `Authorization`, `X-Session-Token` | `200`, `401` |
| **Verificar / Cambiar PIN** | `/api/v1/usuarios/verificar-pin` / `/pin` | `POST` / `PATCH` | `Authorization`, `X-Session-Token`, `{"pin"}` | `200`, `400`, `401` |
| **Cambiar Contraseña** | `/api/v1/usuarios/password` | `PATCH` | `{"passwordActual", "passwordNueva", "passwordConfirmacion"}` | `200`, `400`, `401` |
| **Catálogo GestoPago** | `/api/v1/gestopago/products` | `GET` | — | `200`, `502`, `503` |
| **Ejecutar Compra** | `/api/v1/gestopago/transactions/pagar` | `POST` | `Idempotency-Key`, `{"numeroCuenta", "idProducto", "idServicio", "monto", "telefono", "referencia", "pin"}` | `200`, `400`, `401`, `409` |
| **Historial de Compras** | `/api/v1/gestopago/transactions/historial` | `POST` | `Authorization`, `X-Session-Token` | `200`, `401` |
| **Detalle de Compra** | `/api/v1/gestopago/transactions/detalle` | `POST` | `{"operationId": "<UUID>"}` | `200`, `404` |
| **Catálogos Domicilio/Ocupación** | `/api/v1/catalogos/{paises,ocupaciones,estados,municipios,colonias}` | `GET` | Query params en cascada (`paisId`, `estadoId`, `municipioId`, `q`) | `200` |

---

## 3. Ejecución y Compilación (Local y Producción HTTPS en Render)

### A) Ejecución en Local
```powershell
# Web (Chrome / Edge)
flutter run -d chrome

# Móvil (Emulador Android — apunta por defecto a http://10.0.2.2:9090)
flutter run -d android
```

### B) Compilación para Producción (Conectado al Backend HTTPS en Render)
```powershell
# 1. Build Web (Static Site en Render)
flutter build web --release --dart-define=API_BASE_URL=https://TU-BACKEND.onrender.com

# 2. Build Móvil Android APK (para instalar en dispositivo físico)
flutter build apk --release --dart-define=API_BASE_URL=https://TU-BACKEND.onrender.com
```
El APK generado se encuentra en `build/app/outputs/flutter-apk/app-release.apk`.

### C) Pruebas y Análisis Estático
```powershell
flutter analyze
flutter test
```
