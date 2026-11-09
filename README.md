# Taller Mecánico

App Flutter (Material 3) para gestionar un taller mecánico sobre Supabase
(PostgreSQL): **clientes**, **vehículos** y **órdenes de trabajo**.

---

## Puesta en marcha

1. Instala las dependencias:

   ```powershell
   flutter pub get
   ```

2. Configura la conexión. Copia `.env.example` como `.env` y completa:

   ```ini
   SUPABASE_URL=https://<tu-proyecto>.supabase.co
   SUPABASE_ANON_KEY=<tu clave pública publishable / anon>
   ```

   > La URL debe ser **completa**. Solo con el identificador del proyecto
   > (`abc123`) la app no puede conectarse y muestra una pantalla de error
   > explicativa al arrancar.

   > Usa siempre la clave pública. La clave `service_role` se salta las
   > políticas RLS y nunca debe ir dentro de la app.

3. Aplica las políticas RLS. Abre `supabase/schema.sql` en el **SQL Editor** de
   Supabase y ejecuta el bloque 2 (el bloque 1 es solo diagnóstico, el bloque 3
   es el de las fotos del vehículo, el bloque 4 el del cobro de las órdenes, el
   bloque 5 el del NIT del cliente y el bloque 6 son notas de seguridad).

4. Ejecuta la app:

   ```powershell
   flutter run
   ```

---

## Mejoras implementadas

### 1. Refresco automático de los listados

Cada listado usa un `ListaController<T>` (`lib/core/lista_controller.dart`), un
`ChangeNotifier` que separa la carga inicial del refresco:

- **Primera carga:** spinner a pantalla completa.
- **Recargas posteriores:** se conservan los datos ya cargados, así que la lista
  no parpadea ni pierde la posición del scroll.
- **Error al recargar:** los datos previos siguen visibles y se avisa con un
  `SnackBar` con botón **Reintentar**.
- Tras guardar o eliminar, el listado se recarga solo. El mensaje de éxito lo
  muestra el listado (no el formulario), que es quien sabe que ya recargó.
- Al cambiar de pestaña, `HomeScreen` pide al módulo que vuelve a verse que
  recargue (por eso los `State` de los listados son públicos).

### 2. Banner de depuración desactivado

`debugShowCheckedModeBanner: false` en `lib/main.dart`, tanto en la app como
en el `MaterialApp` de error.

### 3. Buscador en tiempo real

`lib/widgets/buscador.dart` filtra **en el dispositivo**, sin esperas:

- Normaliza el texto sin acentos y sin mayúsculas (`lib/core/busqueda.dart`),
  así que `perez` encuentra `Pérez`.
- En órdenes se combina con el filtro por estado.
- Tiene botón para limpiar la búsqueda.

### 4. Recibo en PDF

`lib/services/recibo_service.dart` genera el PDF con el paquete `pdf` y
`lib/services/impresor_service.dart` lo abre con `printing`:

- Menú **Generar recibo** en cada orden.
- Antes de generar el PDF se abre un **diálogo con los datos del taller**
  (nombre, NIT, dirección, teléfono y correo). El nombre es obligatorio.
- Los datos guardados se **precargan** en el diálogo, así que solo hay que
  editarlos si cambiaron.
- La casilla **Recordar estos datos** (marcada por defecto) guarda lo escrito
  con `shared_preferences` para no repetirlo en cada recibo. Si se desmarca, el
  recibo sale con lo escrito pero lo que había guardado antes se conserva.
- La casilla **Incluir datos de contacto del cliente** (marcada por defecto)
  añade el teléfono, el correo y la dirección del cliente al recibo. Si se
  desmarca, solo se imprimen el nombre y el NIT / C/F. La casilla no se guarda:
  vuelve marcada en cada recibo.
- Los datos de contacto que el cliente no tenga no se imprimen: no aparecen
  etiquetas vacías ni "No disponible" en esas filas.
- Vista previa + diálogo de impresión o guardado como PDF.
- Incluye los datos del taller, el nombre y el NIT / C/F del cliente, el
  vehículo, el estado, el coste y la foto del vehículo.

> No hay datos del taller escritos en el código: se preguntan cada vez que se
> genera un recibo. `TallerConfig` (`lib/models/taller_config.dart`) es solo el
> contenedor de esos valores.

### 5. Dictado por voz

Solo en el campo **Descripción del caso** de las órdenes:

- El botón de micrófono aparece si el reconocimiento de voz está disponible;
  si el dispositivo no lo tiene, el botón se oculta.
- El texto reconocido se **añade** al final de lo que ya habías escrito, sin
  borrarlo.

### 6. Foto del vehículo

- Se elige con la cámara o la galería y **se sube al almacenamiento al
  guardar**, no al elegir: si cancelas el formulario no quedan archivos
  huérfanos.
- Bucket de Supabase Storage: `fotos-vehiculos` (público).
- El listado muestra una miniatura; si la foto no carga, sale un icono de
  coche en su lugar.
- Al reemplazar la foto, la anterior se borra del bucket.

**Pasos en Supabase (SQL Editor):** ejecuta el bloque 3 de
`supabase/schema.sql`. Añade la columna `foto_url` a `vehiculos`, crea el bucket
`fotos-vehiculos` y sus políticas de `storage.objects`.

> La app funciona igual sin ese bloque: `Vehiculo.toMap()` omite `foto_url`
> cuando es `null`, así que solo se pierde la foto.

### 7. Control operativo y financiero de las órdenes

La orden de trabajo lleva tres datos nuevos de cobro:

| Campo             | Tipo      | Qué es                                                  |
|-------------------|-----------|---------------------------------------------------------|
| `kilometraje`     | `integer` | Kilometraje con el que ingresa el vehículo (opcional).   |
| `anticipo`        | `numeric` | Monto que el cliente deja abonado (0 si no abona nada). |
| `saldo_pendiente` | `numeric` | Columna **generada**: `costo - anticipo`.               |

- En el formulario (`lib/screens/ordenes/orden_form_screen.dart`) hay un campo
  numérico de **kilometraje** y otro de **anticipo / abono**.
- Debajo hay un **resumen que se recalcula mientras se escribe** con el costo
  estimado, el anticipo y el saldo pendiente. Si el anticipo supera el costo, el
  saldo sale en rojo y se avisa, pero no bloquea el guardado (a veces el
  cliente abona de más).
- El listado muestra el **saldo pendiente** junto al costo, pero solo cuando hay
  anticipo: sin anticipo el saldo es el costo y no aporta información.
- El recibo en PDF incluye el **kilometraje de ingreso** y un **resumen de
  cobro** con el costo total, el anticipo recibido y el saldo pendiente
  destacado.

**Pasos en Supabase (SQL Editor):** ejecuta el bloque 4 de
`supabase/schema.sql`. Es idempotente, así que se puede repetir sin romper nada.

```sql
alter table public.orden_de_trabajo
    add column if not exists kilometraje integer;

alter table public.orden_de_trabajo
    add column if not exists anticipo numeric not null default 0;

alter table public.orden_de_trabajo
    add column if not exists saldo_pendiente numeric
    generated always as (coalesce(costo, 0) - coalesce(anticipo, 0)) stored;
```

> **La app funciona igual sin ese bloque.** Al guardar una orden, el servicio
> detecta que la base de datos todavía no conoce las columnas (`PGRST204`),
> la guarda **sin** kilometraje ni anticipo y avisa con un `SnackBar` de que
> falta aplicar el bloque 4. Ninguna orden se queda sin registrar.
>
> `saldo_pendiente` es una columna generada: PostgreSQL la calcula siempre, así
> que nunca puede quedar desfasada, y la app **nunca escribe en ella** (rechaza
> las escrituras en columnas generadas). El modelo Dart repite la misma
> fórmula en `OrdenDeTrabajo.saldoPendiente`.

### 8. NIT del cliente

El cliente lleva su NIT (número de identificación tributaria):

| Campo | Tipo   | Qué es                                                              |
|-------|--------|---------------------------------------------------------------------|
| `nit` | `text` | NIT del cliente. `"C/F"` si no declara ninguno (Consumidor Final).   |

- El campo **NIT / C/F** está en el formulario de cliente
  (`lib/screens/clientes/cliente_form_screen.dart`) y es **opcional**: si se
  deja vacío se guarda `C/F`.
- El recibo en PDF incluye un bloque **Datos del cliente** con el nombre
  completo y el NIT / C/F. El teléfono, el correo y la dirección se añaden solo
  si el cliente los tiene y la casilla **Incluir datos de contacto del cliente**
  está marcada (lo está por defecto).
- La tarjeta del listado de clientes **no** muestra el NIT: solo aparece en el
  formulario de cliente y en el recibo.

**Pasos en Supabase (SQL Editor):** ejecuta el bloque 5 de
`supabase/schema.sql`. Es idempotente, así que se puede repetir sin romper nada.

```sql
alter table public."Cliente"
    add column if not exists nit text not null default 'C/F';
```

> **La app funciona igual sin ese bloque.** Al guardar un cliente, el servicio
> detecta que la base de datos todavía no conoce la columna (`PGRST204`), lo
> guarda **sin** NIT y avisa con un `SnackBar` de que falta aplicar el bloque 5.
> El listado de órdenes tampoco se rompe: la consulta con el join se repite con
> un `select` de respaldo cuando PostgreSQL responde `42703` ("column
> Cliente.nit does not exist").
>
> Reinicia la app después de aplicar el bloque: hasta que no se reinicie, los
> servicios siguen creyendo que la columna no existe.

---

## Estructura del proyecto

```
lib/
├── main.dart                       Inicializa Supabase y monta MaterialApp
├── core/
│   ├── app_exception.dart          Excepción tipada con mensaje en español
│   ├── busqueda.dart               Normalización de texto para el buscador
│   ├── formato.dart                Formato de importes (signo y moneda)
│   ├── lista_controller.dart       ListaController<T>: carga y refresco
│   └── theme.dart                  Tema Material 3 del taller
├── models/
│   ├── cliente.dart                Cliente (tabla "Cliente", con NIT)
│   ├── vehiculo.dart               Vehiculo (tabla "vehiculos")
│   ├── orden_de_trabajo.dart       OrdenDeTrabajo (tabla "orden_de_trabajo")
│   ├── estado_orden.dart           Enum de los estados de una orden
│   └── taller_config.dart          Datos del taller que salen en el recibo
├── services/
│   ├── cliente_service.dart        CRUD de clientes
│   ├── vehiculo_service.dart       CRUD de vehículos (con join a cliente)
│   ├── orden_de_trabajo_service.dart  CRUD de órdenes (con join anidado)
│   ├── almacenamiento_service.dart Subida y borrado de fotos en Storage
│   ├── imagen_service.dart         Abstracción de la selección de foto
│   ├── impresor_service.dart       Abstracción de la impresión de PDF
│   ├── recibo_service.dart         Generación del recibo en PDF
│   ├── taller_service.dart         Guarda los datos del taller (shared_preferences)
│   └── voz_service.dart            Abstracción del dictado por voz
├── screens/
│   ├── home_screen.dart            NavigationBar + IndexedStack
│   ├── clientes/                   Listado y formulario de clientes
│   ├── vehiculos/                  Listado y formulario de vehículos
│   └── ordenes/                    Listado y formulario de órdenes
└── widgets/
    ├── async_view.dart             AsyncView<T>: carga / error / vacío / datos
    ├── app_snack.dart              SnackBars de éxito, error e info
    ├── buscador.dart               Campo de búsqueda en tiempo real
    ├── confirm_dialog.dart         Confirmación antes de acciones destructivas
    ├── datos_taller_dialog.dart    Formulario de los datos del taller
    ├── mic_boton.dart              Botón de dictado por voz
    └── selector_foto.dart          Selector de foto (cámara o galería)
```

### Decisiones de diseño

- **Sin gestor de estado.** Solo `StatefulWidget` + `FutureBuilder` y un
  `ChangeNotifier` propio (`ListaController<T>`). El genérico `AsyncView<T>`
  evita repetir la misma lógica de estados en cada pantalla.
- **Las versiones de los paquetes están fijadas por el SDK** (Flutter 3.41.1 /
  Dart 3.11.0): `pdf 3.12.0`, `printing 5.14.3`, `speech_to_text 7.4.0` e
  `image_picker 1.2.4`. Las versiones más nuevas exigen Dart ≥ 3.12 y no
  resolverían.
- **`dependency_overrides: image: 4.10.2`.** `image 4.11.0` llama a
  `ZLibDecoder.decodeLazy()`, que solo existe en `archive >= 4.1.0`, pero
  `pdf 3.12.0` limita `archive` a `< 4.1.0`: la combinación que resuelve pub
  no compila. Se puede quitar el override en cuanto `pdf 3.13.1` (que ya
  admite `archive < 5.0.0`) sea compatible con el Dart del proyecto.
- **`fromMap` / `toMap`** para mapear filas de PostgreSQL (nunca `fromJson`).
- **`id` se omite cuando es `null`.** Enviar `id: null` explícito hace que
  PostgreSQL violaría el `NOT NULL` en vez de usar la secuencia.
- **Los datos no se alteran al abrir un formulario.** `costo` no se redondea a
  2 decimales (la columna es `numeric`) y una `fecha_de_ingreso` vacía se
  mantiene vacía en vez de convertirse en la fecha de hoy.
- **La app no se rompe si falta un `ALTER TABLE`.** Al escribir en una tabla
  con columnas que la base de datos todavía no conoce, PostgREST responde
  `PGRST204`: el servicio reintenta la escritura **sin** esas columnas y
  avisa, en vez de impedir que se registren órdenes o vehículos. Al **leer**
  con un join que pide una columna inexistente, PostgreSQL responde `42703` y
  la consulta se repite con un `select` de respaldo.
- **Borrado con confirmación** y comprobación de que la fila se borró de
  verdad: con RLS restrictivo, PostgREST responde `200` con un array vacío y
  sin error.
- **Errores tipados.** Cada servicio envuelve los `PostgrestException` en un
  `AppException` con un mensaje en español (permisos RLS, clave foránea,
  duplicados, tabla inexistente…). El código de error real (`42501`, `23502`,
  `23503`, `23505`, `PGRST116`) se lee del cuerpo JSON de la respuesta, que
  PostgREST devuelve aunque el estado HTTP sea `401`.
- **Joins con recursos embebidos** de PostgREST:
  - `vehiculos?select=*,Cliente(id,nombre,apellido,telefono)`
  - `orden_de_trabajo?select=*,vehiculos(*,Cliente(id,nombre,apellido,nit))`
- **Fechas en `YYYY-MM-DD`** (las columnas son de tipo `date`).
- **El enum `estado_orden`** de PostgreSQL se refleja en `EstadoOrden`; solo
  se envían `pendiente`, `en_proceso` y `entregado`.

---

## Esquema de la base de datos

| Tabla                | Columnas                                                                    |
|----------------------|-----------------------------------------------------------------------------|
| `Cliente`            | `id`, `nombre`, `apellido`, `telefono`, `correo`, `direccion`, `nit`, `created_at` |
| `vehiculos`          | `id`, `cliente_id`, `modelo`, `marca`, `año`, `placa`, `foto_url`, `created_at` |
| `orden_de_trabajo`   | `id`, `vehiculo_id`, `fecha_de_ingreso`, `estado`, `costo`, `anticipo`, `kilometraje`, `saldo_pendiente`, `fecha_de_entrega`, `descripcion_del_caso`, `created_at` |

`estado` usa el enum `estado_orden` (`pendiente`, `en_proceso`, `entregado`).
La columna del año se llama `año` en PostgreSQL y `anio` en Dart, porque Dart no
admite la eñe en los identificadores.

`foto_url` es opcional y guarda la URL pública de la foto en el bucket
`fotos-vehiculos` (ver bloque 3 de `supabase/schema.sql`).

`anticipo` y `kilometraje` los añade el bloque 4 de `supabase/schema.sql`, y
`saldo_pendiente` es una **columna generada** (`costo - anticipo`): la calcula
PostgreSQL, la app no la escribe.

`nit` lo añade el bloque 5 de `supabase/schema.sql`. Es `not null default 'C/F'`
("Consumidor Final"): los clientes que ya existían pasan a `C/F` sin tocar sus
demás datos, y los que declaran su NIT lo guardan tal cual.

---

## Pruebas

```powershell
flutter analyze   # sin errores
flutter test      # 133 pruebas (6 live se omiten sin SUPABASE_LIVE=1)
```

- `test/models_test.dart` — mapeo de filas, formato de fechas, enum de estado,
  omisión del `id`, joins embebidos, kilometraje/anticipo, cálculo del saldo y
  el NIT del cliente (lectura, valor por defecto `C/F` y `copyWith`).
- `test/sesion_test.dart` — regla de sesión: qué errores cierran la sesión
  (`401`, `PGRST301`, refresh fallido), qué `42501` solo pide revisar las
  políticas cuando hay sesión y cuáles no cierran nada (red, permisos con
  sesión). Prueba también que `AvisoSesion` entrega cada aviso y que un fallo
  de red no expulsa al usuario.
- `test/auth_test.dart` — pantalla de login y `SesionGate`. Login: aviso
  inicial de sesión expirada, campos vacíos, correo inválido, credenciales
  correctas, error del servicio, error inesperado, indicador de carga y botón
  de mostrar/ocultar contraseña. Portero: login sin sesión, app con sesión,
  cambios del `Stream<bool>`, aviso que cierra la sesión con aviso de expiración
  y aviso sin sesión que no cierra nada.
- `test/services_test.dart` — códigos de error de PostgREST que activan los
  reintentos sin las columnas nuevas (`PGRST204` al escribir y `42703` al leer
  con join), más los mensajes de error de los servicios: `42501` de RLS, clave
  duplicada, error desconocido y Storage `401`/`403`/`404`. Comprueba además que
  los `select` de órdenes y vehículos piden el teléfono, el correo y la
  dirección del cliente, y que el respaldo sin NIT conserva esos datos. Si
  PostgREST cambia esos códigos, estas pruebas lo avisan.
- `test/widget_test.dart` — estados de `AsyncView`, `ListaController`,
  normalización de la búsqueda, validaciones de formulario, listados, filtro por
  estado, confirmación de borrado, generación del PDF y dictado por voz.
  Incluye **tres pruebas de regresión** (clientes, vehículos y órdenes) que
  recorren el flujo real: botón de la pantalla → formulario → guardar → el
  registro nuevo aparece en la lista sin tocar nada.
  El PDF se cubre con el diálogo de datos del taller: precarga de lo
  guardado, cancelación, guardado de los datos, validación del nombre y la
  casilla de contacto del cliente (marcada por defecto; al desmarcarla el
  recibo no imprime el contacto).
  El recibo también se comprueba **por dentro**: se descomprimen los flujos
  del PDF y se comprueba que aparecen el kilometraje, el costo, el anticipo, el
  saldo pendiente, el NIT del cliente (con su etiqueta `NIT / C/F`), el
  teléfono, el correo y la dirección, y que los datos de contacto ausentes no
  dejan etiquetas vacías.
- `test/supabase_live_test.dart` — pruebas opcionales contra la base de datos
  real. Se omiten con un mensaje claro salvo que se definan `SUPABASE_LIVE=1`
  y las credenciales de un **usuario de prueba**:

  ```powershell
  $env:SUPABASE_LIVE = "1"
  $env:SUPABASE_URL = "https://<tu-proyecto>.supabase.co"
  $env:SUPABASE_ANON_KEY = "<anon key>"
  $env:SUPABASE_TEST_EMAIL = "<correo del usuario de prueba>"
  $env:SUPABASE_TEST_PASSWORD = "<contraseña del usuario de prueba>"
  flutter test test/supabase_live_test.dart
  ```

  El usuario de prueba debe ser **distinto al del taller**: las pruebas crean,
  modifican y borran datos, y con el bloque 7 cualquier cuenta autenticada ve
  todos los registros. Si faltan las variables, el archivo se omite y el
  mensaje dice cuál falta; no se ejecuta contra la base sin credenciales.

  Incluye un **flujo completo end-to-end**: alta de cliente → alta de vehículo
  → alta de orden, lectura con los joins embebidos, filtros por clave foránea,
  actualización de los tres registros y baja en orden inverso. La lectura
  comprueba que el join anidado trae el teléfono, el correo y la dirección del
  cliente, que es lo que usa el recibo. Los datos de prueba se borran al
  terminar (también si la prueba falla), así que no deja basura en la base.

  Incluye además la prueba **Seguridad de la base de datos**, descrita más
  abajo.

> **Nota para CI:** `.env` está en `.gitignore` (no se versiona), pero Flutter lo
> empaqueta como asset. Si el archivo no existe, `flutter build` falla con
> "asset not found". Crea `.env` antes de compilar, o añádelo como secreto en
> el entorno de CI.

---

## Seguridad

La app usa Supabase Auth con correo y contraseña. El **bloque 7** de
`supabase/schema.sql` cambia las políticas RLS para que solo el rol
`authenticated` pueda leer y escribir en `Cliente`, `vehiculos` y
`orden_de_trabajo`, y para que Storage exija sesión en el bucket
`fotos-vehiculos`. La app **no tiene registro público**: la cuenta se crea desde
el panel de Supabase.

Como el taller tiene un único dueño, las políticas no filtran por usuario:
**cualquier cuenta autenticada ve todos los datos**. Por eso es imprescindible
que nadie pueda crearse una cuenta, ni desde la app ni desde fuera.

### Orden de despliegue

Aplicar el bloque 7 antes de repartir la app deja sin servicio a la versión
anterior (la que entra con `anon`). El orden seguro es:

1. **Crea el usuario** en *Authentication > Users > Add user*, con
   *Auto Confirm User* activado (o confirma el correo después). La app no puede
   crear cuentas.
2. **Desactiva el registro público** en *Authentication > Sign In / Providers*
   ("Enable sign ups"). Sin esto, cualquiera podría crearse una cuenta y, tras
   el bloque 7, ver todos los datos.
3. **Apaga los inicios de sesión anónimos** ("Anonymous sign-ins") en la misma
   pantalla de Authentication.
4. **Reparte e instala la versión nueva** de la app (la que tiene login) en
   todos los equipos. Esta versión funciona igual con las políticas antiguas,
   así que se puede instalar antes del bloque 7 sin romper nada.
5. **Aplica el bloque 7** de `supabase/schema.sql` en el SQL Editor y comprueba
   con las consultas 7.4.1–7.4.3 que las políticas finales son las esperadas.

Usa contraseñas de **al menos 8 caracteres**. La app solo comprueba que no estén
vacías; el mínimo real se configura en *Authentication > Providers > Email*.

### Reversión

El bloque 7.5 deja tres niveles, de menos a más destructivo. Se ejecutan a mano
en el SQL Editor:

- **7.5.1 y 7.5.2** — vuelven a permitir `anon` en las tablas y en Storage, y
  **conservan** las políticas `auth_*`. Sirve si hay que atender una versión
  antigua de la app sin perder el trabajo del bloque 7.
- **7.5.3** — vuelta completa al estado anterior: borra también las políticas
  `auth_*` y deja solo las de `anon`.

Después de revertir, la app con login sigue funcionando (las políticas `anon` no
estorban), pero los datos vuelven a estar abiertos para cualquiera que tenga la
clave pública. Vuelve a aplicar el bloque 7 cuando todos los equipos estén
actualizados.

### Prueba live de seguridad

La prueba `Seguridad de la base de datos` comprueba el resultado del bloque 7:

1. Inserta una fila de prueba en `Cliente` con la sesión del usuario de prueba.
2. La lee con la clave `anon` **sin sesión** y exige que RLS devuelva una lista
   vacía (no un error).
3. Pide un alta en `/auth/v1/signup` y exige que la respuesta contenga
   `signup_disabled`, que es lo que devuelve GoTrue cuando el registro público
   está desactivado.
4. Borra la fila al terminar, también si la prueba falla.

Si el paso 3 falla con un `200`, el registro público sigue abierto: desactívalo
antes de dar la app por desplegada.

### Claves

Nunca incluyas la clave `service_role` en la app, en `.env` ni en el
repositorio: salta todas las políticas RLS. La app solo usa la clave pública
(`anon`), que está pensada para distribuirse con el cliente.
