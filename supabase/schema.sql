-- ============================================================================
--  Taller Mecánico · Script de esquema y políticas RLS (PostgreSQL / Supabase)
-- ============================================================================
--
--  Ejecuta este script en el SQL Editor de Supabase (Dashboard > SQL Editor).
--  Está dividido en siete bloques:
--
--    1. DIAGNÓSTICO   → solo lee. Sirve para ver cómo están las tablas y las
--                        políticas actuales. Es seguro ejecutarlo siempre.
--    2. SOLUCIÓN      → deja las 3 tablas utilizables desde la app con la
--                        clave pública (anon). Borra y recrea las políticas
--                        de esas 3 tablas.
--    3. FOTOS         → columna `foto_url`, bucket `fotos-vehiculos` y sus
--                        políticas de Storage.
--    4. COBRO         → columnas `kilometraje`, `anticipo` y `saldo_pendiente`
--                        de la orden de trabajo.
--    5. NIT           → columna `nit` del cliente, con "C/F" por defecto.
--    6. NOTAS         → recomendaciones y alternativas.
--    7. AUTH          → cierra el acceso público: políticas solo para
--                        usuarios con sesión iniciada (Supabase Auth).
--
--  IMPORTANTE SOBRE SEGURIDAD
--  El bloque 2 deja a cualquier persona que tenga la URL + la clave `anon`
--  capaz de leer y escribir en estas tablas. Es aceptable para una app interna
--  de un único taller, pero NO publiques la app con la clave anon en el
--  bundle: cualquiera podría leer los datos de tus clientes.
--  Para producción, ejecuta el bloque 7: activa Supabase Auth y deja las
--  políticas solo para el rol `authenticated`. La app ya trae pantalla de
--  login.
-- ============================================================================


-- ============================================================================
--  1. DIAGNÓSTICO (solo lectura)
-- ============================================================================

-- 1.1 Columnas reales de las tres tablas, con su tipo y si admiten NULL.
select
    c.table_name,
    c.column_name,
    c.data_type,
    c.udt_name,
    c.is_nullable,
    c.column_default
from information_schema.columns c
where c.table_schema = 'public'
  and c.table_name in ('Cliente', 'vehiculos', 'orden_de_trabajo')
order by c.table_name, c.ordinal_position;

-- 1.2 Valores admitidos por el enum `estado_orden`.
--     Solo estos tres valores son válidos; cualquier otro hace fallar el INSERT.
select e.enumlabel as estado, e.enumsortorder as orden
from pg_type t
join pg_enum e on e.enumtypid = t.oid
where t.typname = 'estado_orden'
order by e.enumsortorder;

-- 1.3 Políticas RLS vigentes sobre las tres tablas.
--     Busca políticas que NO sean "for all to anon using(true) with check(true)":
--     si hay una política restrictiva con otro nombre, ésa es la que bloquea
--     las escrituras (42501).
select
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
from pg_policies
where schemaname = 'public'
  and tablename in ('Cliente', 'vehiculos', 'orden_de_trabajo')
order by tablename, policyname;

-- 1.4 ¿Está RLS habilitado en cada tabla?
select
    relname as tabla,
    relrowsecurity as rls_activo,
    relforcerowsecurity as rls_forzado
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relname in ('Cliente', 'vehiculos', 'orden_de_trabajo');

-- 1.5 Claves foráneas: verifican que los joins embebidos de PostgREST
--     ("Cliente", "vehiculos") están bien definidos.
select
    con.conname as constraint_name,
    src.relname as tabla_origen,
    src_col.attname as columna_origen,
    tgt.relname as tabla_destino,
    tgt_col.attname as columna_destino
from pg_constraint con
join pg_class src on src.oid = con.conrelid
join pg_class tgt on tgt.oid = con.confrelid
join pg_namespace n on n.oid = src.relnamespace
join lateral unnest(con.conkey) with ordinality as k(attnum, ord) on true
join pg_attribute src_col
  on src_col.attrelid = con.conrelid and src_col.attnum = k.attnum
join lateral unnest(con.confkey) with ordinality as fk(attnum, ord) on fk.ord = k.ord
join pg_attribute tgt_col
  on tgt_col.attrelid = con.confrelid and tgt_col.attnum = fk.attnum
where con.contype = 'f'
  and n.nspname = 'public'
  and src.relname in ('Cliente', 'vehiculos', 'orden_de_trabajo')
order by src.relname, con.conname;

-- 1.6 Filas actuales por tabla.
select 'Cliente' as tabla, count(*) as filas from public."Cliente"
union all
select 'vehiculos', count(*) from public.vehiculos
union all
select 'orden_de_trabajo', count(*) from public.orden_de_trabajo;


-- ============================================================================
--  2. SOLUCIÓN: políticas permisivas para el rol `anon`
-- ============================================================================
--  Ejecuta este bloque SOLO si el diagnóstico (1.3) mostró una política
--  restrictiva que impide INSERT/UPDATE/DELETE.
--
--  Borra TODAS las políticas de las 3 tablas y recrea una política
--  `for all to anon` que las deja abiertas.

alter table public."Cliente"            enable row level security;
alter table public.vehiculos           enable row level security;
alter table public.orden_de_trabajo    enable row level security;

-- Borra las políticas existentes en estas 3 tablas (cualquier rol).
do $$
declare
    t text;
    pol record;
begin
    for t in select unnest(array['Cliente', 'vehiculos', 'orden_de_trabajo']) loop
        for pol in
            select policyname
            from pg_policies
            where schemaname = 'public' and tablename = t
        loop
            execute format('drop policy if exists %I on public.%I', pol.policyname, t);
        end loop;
    end loop;
end $$;

-- Políticas permisivas para el rol anónimo (clave pública de la app).
create policy "anon_all_Cliente"
    on public."Cliente"
    for all
    to anon
    using (true)
    with check (true);

create policy "anon_all_vehiculos"
    on public.vehiculos
    for all
    to anon
    using (true)
    with check (true);

create policy "anon_all_orden_de_trabajo"
    on public.orden_de_trabajo
    for all
    to anon
    using (true)
    with check (true);

-- Verificación: debe devolver 3 filas (una por tabla).
select
    tablename,
    policyname,
    cmd,
    roles,
    qual,
    with_check
from pg_policies
where schemaname = 'public'
  and tablename in ('Cliente', 'vehiculos', 'orden_de_trabajo')
order by tablename;


-- ============================================================================
--  3. FOTOS DEL VEHÍCULO (columna + bucket + políticas de Storage)
-- ============================================================================
--  Ejecuta este bloque UNA sola vez. Todo es idempotente: se puede volver a
--  ejecutar sin romper nada.
--
--  Qué hace:
--    3.1 Añade la columna `foto_url` a `public.vehiculos`.
--    3.2 Crea el bucket público `fotos-vehiculos` (5 MB, solo imágenes).
--    3.3 Abre a `anon` el acceso a los objetos de ese bucket.
--
--  IMPORTANTE: la app guarda `foto_url` solo cuando hay foto. Si el bloque no
--  está aplicado, la app sigue funcionando (solo pierde la foto) porque
--  `Vehiculo.toMap()` omite la columna cuando es `null`.

-- 3.1 Columna de la foto.
--     `text` y no `uuid` porque guardamos la URL pública del archivo.
alter table public.vehiculos
    add column if not exists foto_url text;

comment on column public.vehiculos.foto_url is
    'URL pública de la foto del vehículo en el bucket fotos-vehiculos';

-- 3.2 Bucket de Storage.
--     `public = true` hace que la URL se pueda abrir sin sesión: es lo que
--     permite mostrar la miniatura y estampar la foto en el recibo PDF.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
    'fotos-vehiculos',
    'fotos-vehiculos',
    true,
    5242880, -- 5 MB
    array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
    set public             = excluded.public,
        file_size_limit    = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

-- 3.3 Políticas de `storage.objects` para el rol anónimo.
--     Se limitan al bucket del taller: el anon no puede tocar otros buckets.
drop policy if exists "anon_fotos_vehiculos_select" on storage.objects;
create policy "anon_fotos_vehiculos_select"
    on storage.objects
    for select
    to anon
    using (bucket_id = 'fotos-vehiculos');

drop policy if exists "anon_fotos_vehiculos_insert" on storage.objects;
create policy "anon_fotos_vehiculos_insert"
    on storage.objects
    for insert
    to anon
    with check (bucket_id = 'fotos-vehiculos');

drop policy if exists "anon_fotos_vehiculos_update" on storage.objects;
create policy "anon_fotos_vehiculos_update"
    on storage.objects
    for update
    to anon
    using (bucket_id = 'fotos-vehiculos')
    with check (bucket_id = 'fotos-vehiculos');

drop policy if exists "anon_fotos_vehiculos_delete" on storage.objects;
create policy "anon_fotos_vehiculos_delete"
    on storage.objects
    for delete
    to anon
    using (bucket_id = 'fotos-vehiculos');

-- Verificación: debe devolver 1 fila con public = true.
select id, name, public, file_size_limit, allowed_mime_types
from storage.buckets
where id = 'fotos-vehiculos';

-- Verificación: deben salir 4 políticas de `fotos-vehiculos`.
select policyname, cmd, roles
from pg_policies
where schemaname = 'storage'
  and tablename = 'objects'
  and policyname like 'anon_fotos_vehiculos_%'
order by policyname;


-- ============================================================================
--  4. COBRO DE LA ORDEN (kilometraje + anticipo + saldo pendiente)
-- ============================================================================
--
--  Añade a la orden de trabajo los datos de control operativo y financiero:
--
--    * kilometraje       → con el que ingresa el vehículo al taller.
--    * anticipo          → monto que el cliente deja abonado por adelantado.
--    * saldo_pendiente   → lo que falta por pagar (costo - anticipo).
--
--  Es idempotente: se puede ejecutar varias veces sin romper nada.
--
--  `saldo_pendiente` es una COLUMNA GENERADA: PostgreSQL la calcula siempre
--  a partir de `costo` y `anticipo`, así que nunca puede quedar desfasada.
--  La app nunca escribe en esa columna (PostgreSQL rechaza las escrituras en
--  las columnas generadas); solo la lee.
--
--  Hasta que ejecutes este bloque, la app sigue funcionando: al guardar una
--  orden avisa de que el kilometraje y el anticipo no se pudieron guardar.

alter table public.orden_de_trabajo
    add column if not exists kilometraje integer;

alter table public.orden_de_trabajo
    add column if not exists anticipo numeric not null default 0;

alter table public.orden_de_trabajo
    add column if not exists saldo_pendiente numeric
    generated always as (coalesce(costo, 0) - coalesce(anticipo, 0)) stored;

comment on column public.orden_de_trabajo.kilometraje is
    'Kilometraje con el que ingresa el vehículo al taller';
comment on column public.orden_de_trabajo.anticipo is
    'Monto que el cliente deja abonado / adelantado';
comment on column public.orden_de_trabajo.saldo_pendiente is
    'Costo total menos el anticipo: lo que falta por pagar';

-- Verificación: deben aparecer las tres columnas nuevas.
select column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name = 'orden_de_trabajo'
  and column_name in ('kilometraje', 'anticipo', 'saldo_pendiente')
order by column_name;


-- ============================================================================
--  5. NIT DEL CLIENTE (columna `nit` con "C/F" por defecto)
-- ============================================================================
--
--  Añade el NIT (número de identificación tributaria) del cliente.
--
--  Es idempotente: se puede ejecutar varias veces sin romper nada.
--
--  La columna es `text not null default 'C/F'`: "C/F" significa "Consumidor
--  Final" y es el valor que se guarda cuando el cliente no declara un NIT.
--  Los clientes que ya existían pasan a "C/F" automáticamente, sin tocar sus
--  demás datos.
--
--  Hasta que ejecutes este bloque, la app sigue funcionando: al registrar un
--  cliente avisa de que el NIT no se pudo guardar y el recibo muestra "C/F".

alter table public."Cliente"
    add column if not exists nit text not null default 'C/F';

comment on column public."Cliente".nit is
    'NIT o identificación tributaria del cliente. C/F = Consumidor Final';

-- Verificación: debe aparecer la columna `nit`.
select column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name = 'Cliente'
  and column_name = 'nit';


-- ============================================================================
--  6. NOTAS
-- ============================================================================
--
--  * Si la tabla "Cliente" no acepta el `id` manual, la política no es el
--    problema: el modelo de la app omite `id` cuando es `null` para que
--    PostgreSQL use la secuencia. (Enviar `id: null` viola el NOT NULL.)
--
--  * La columna del año se llama "año" en la base de datos y "anio" en Dart,
--    porque Dart no admite la eñe en los identificadores. El mapa de la base
--    de datos mantiene la clave real "año".
--
--  * El endurecimiento del acceso ya no es una tarea pendiente: está en el
--    bloque 7. Activa Supabase Auth (login en la app) y deja las políticas
--    solo para el rol `authenticated`.
--
--  * No uses la clave `service_role` en la app: se salta las políticas RLS y
--    sería equivalente a dejar la base de datos abierta.


-- ============================================================================
--  7. SUPABASE AUTH: acceso solo para usuarios con sesión
-- ============================================================================
--
--  Cierra el acceso público de la app. A partir de este bloque:
--
--    * la clave `anon` ya NO puede leer ni escribir los datos del taller;
--    * solo el rol `authenticated` (peticiones con un JWT de usuario con
--      sesión iniciada) puede hacer SELECT, INSERT, UPDATE y DELETE;
--    * en Storage, subir, reemplazar y borrar fotos exige sesión; la lectura
--      pública del bucket se queda como está.
--
--  ORDEN DE DESPLIEGUE (importante):
--    1. Crea el usuario del taller en Dashboard > Authentication > Users
--       ("Add user" > Create new user, con "Auto Confirm User").
--    2. En Authentication > Providers > Email, desactiva "Enable sign ups":
--       la app no tiene registro y nadie debe poder crearse una cuenta.
--    3. Publica la versión de la app con la pantalla de login.
--    4. Ejecuta este bloque 7 en el SQL Editor.
--
--  No actives "Anonymous sign-ins" en Supabase Auth: esos usuarios también
--  entran con el rol `authenticated` y podrían leer los datos.
--
--  Es idempotente: se puede ejecutar varias veces sin romper nada. Cada vez
--  que se ejecuta borra las políticas de las 3 tablas y las vuelve a crear.
--
--  REVERSIÓN: al final del bloque (7.5), comentada a propósito.
-- ============================================================================

begin;
-- 7.1 RLS activo en las tres tablas.
--     `enable row level security` es idempotente: si ya estaba activo no
--     cambia nada. Sin RLS las políticas no se aplican.
alter table public."Cliente"         enable row level security;
alter table public.vehiculos         enable row level security;
alter table public.orden_de_trabajo  enable row level security;


-- 7.2 Políticas de las tres tablas.
--     Se borran TODAS las políticas actuales de estas tablas (las `anon_all_*`
--     del bloque 2, las de este bloque si se vuelve a ejecutar y cualquier
--     resto manual) y se crean cuatro por tabla, una por operación.
--
--     `to authenticated` limita la política al rol que usa Supabase cuando la
--     petición lleva un JWT de usuario. `using (true)` / `with check (true)`
--     significan "cualquier fila": el taller es de un solo dueño y el control
--     es "estar dentro o no estar dentro", no "qué filas ve cada usuario".
do $$
declare
    t text;
    pol record;
begin
    for t in select unnest(array['Cliente', 'vehiculos', 'orden_de_trabajo']) loop
        for pol in
            select policyname
            from pg_policies
            where schemaname = 'public' and tablename = t
        loop
            execute format('drop policy if exists %I on public.%I', pol.policyname, t);
        end loop;
    end loop;
end $$;

-- 7.2.1 Cliente
create policy "auth_select_Cliente"
    on public."Cliente" for select to authenticated
    using (true);

create policy "auth_insert_Cliente"
    on public."Cliente" for insert to authenticated
    with check (true);

create policy "auth_update_Cliente"
    on public."Cliente" for update to authenticated
    using (true) with check (true);

create policy "auth_delete_Cliente"
    on public."Cliente" for delete to authenticated
    using (true);

-- 7.2.2 vehiculos
create policy "auth_select_vehiculos"
    on public.vehiculos for select to authenticated
    using (true);

create policy "auth_insert_vehiculos"
    on public.vehiculos for insert to authenticated
    with check (true);

create policy "auth_update_vehiculos"
    on public.vehiculos for update to authenticated
    using (true) with check (true);

create policy "auth_delete_vehiculos"
    on public.vehiculos for delete to authenticated
    using (true);

-- 7.2.3 orden_de_trabajo
create policy "auth_select_orden_de_trabajo"
    on public.orden_de_trabajo for select to authenticated
    using (true);

create policy "auth_insert_orden_de_trabajo"
    on public.orden_de_trabajo for insert to authenticated
    with check (true);

create policy "auth_update_orden_de_trabajo"
    on public.orden_de_trabajo for update to authenticated
    using (true) with check (true);

create policy "auth_delete_orden_de_trabajo"
    on public.orden_de_trabajo for delete to authenticated
    using (true);


-- 7.3 Políticas de Storage del bucket `fotos-vehiculos`.
--     La lectura pública se queda igual a propósito: el bucket es público y
--     la app muestra la foto con su URL pública (también dentro del recibo
--     PDF), sin sesión. Lo que se cierra es la escritura.
--
--     Las políticas se limitan al bucket del taller: un usuario autenticado no
--     puede tocar los objetos de otros buckets.
drop policy if exists "anon_fotos_vehiculos_insert" on storage.objects;
drop policy if exists "anon_fotos_vehiculos_update" on storage.objects;
drop policy if exists "anon_fotos_vehiculos_delete" on storage.objects;

drop policy if exists "auth_fotos_vehiculos_insert" on storage.objects;
create policy "auth_fotos_vehiculos_insert"
    on storage.objects
    for insert
    to authenticated
    with check (bucket_id = 'fotos-vehiculos');

drop policy if exists "auth_fotos_vehiculos_update" on storage.objects;
create policy "auth_fotos_vehiculos_update"
    on storage.objects
    for update
    to authenticated
    using (bucket_id = 'fotos-vehiculos')
    with check (bucket_id = 'fotos-vehiculos');

drop policy if exists "auth_fotos_vehiculos_delete" on storage.objects;
create policy "auth_fotos_vehiculos_delete"
    on storage.objects
    for delete
    to authenticated
    using (bucket_id = 'fotos-vehiculos');

commit;
-- 7.4 VERIFICACIÓN.
--     Ejecuta estas tres consultas después del bloque y compara:

-- 7.4.1 Políticas finales de las tres tablas.
--       Deben salir 12 filas (4 por tabla), todas con roles = {authenticated}
--       y ningún `anon_all_*`.
select
    tablename,
    policyname,
    cmd,
    roles,
    qual,
    with_check
from pg_policies
where schemaname = 'public'
  and tablename in ('Cliente', 'vehiculos', 'orden_de_trabajo')
order by tablename, cmd, policyname;

-- 7.4.2 Políticas que todavía dejan entrar a `anon` en esas tablas.
--       Debe salir 0 filas.
select tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public'
  and tablename in ('Cliente', 'vehiculos', 'orden_de_trabajo')
  and roles::text[] && array['anon', 'public']
order by tablename, policyname;

-- 7.4.3 Políticas finales de Storage para el bucket.
--       Deben salir 4 filas:
--         * anon_fotos_vehiculos_select      → lectura pública (se conserva)
--         * auth_fotos_vehiculos_insert      → subir con sesión
--         * auth_fotos_vehiculos_update      → reemplazar con sesión
--         * auth_fotos_vehiculos_delete      → borrar con sesión
select
    policyname,
    cmd,
    roles,
    qual,
    with_check
from pg_policies
where schemaname = 'storage'
  and tablename = 'objects'
  and (
        coalesce(qual, '')       like '%fotos-vehiculos%'
     or coalesce(with_check, '') like '%fotos-vehiculos%'
  )
order by cmd, policyname;


-- ============================================================================
--  7.5 REVERSIÓN (solo si algo falla; está comentada a propósito)
-- ============================================================================
--
--  El bloque 7.5.1/7.5.2 devuelve a `anon` el acceso que tenía antes del
--  bloque 7, pero CONSERVA las políticas `auth_*`: así la app con login sigue
--  funcionando mientras se investiga el fallo.
--
--  Para usar la reversión: copia las líneas en el SQL Editor y quita el `--`
--  del principio de cada una.
--
--  7.5.1 Tablas: devuelve el acceso anónimo (conserva las auth_*).
--
-- drop policy if exists "anon_all_Cliente" on public."Cliente";
-- create policy "anon_all_Cliente"
--     on public."Cliente" for all to anon
--     using (true) with check (true);
--
-- drop policy if exists "anon_all_vehiculos" on public.vehiculos;
-- create policy "anon_all_vehiculos"
--     on public.vehiculos for all to anon
--     using (true) with check (true);
--
-- drop policy if exists "anon_all_orden_de_trabajo" on public.orden_de_trabajo;
-- create policy "anon_all_orden_de_trabajo"
--     on public.orden_de_trabajo for all to anon
--     using (true) with check (true);
--
--  7.5.2 Storage: devuelve la escritura anónima (conserva las auth_*).
--
-- drop policy if exists "anon_fotos_vehiculos_insert" on storage.objects;
-- create policy "anon_fotos_vehiculos_insert"
--     on storage.objects for insert to anon
--     with check (bucket_id = 'fotos-vehiculos');
--
-- drop policy if exists "anon_fotos_vehiculos_update" on storage.objects;
-- create policy "anon_fotos_vehiculos_update"
--     on storage.objects for update to anon
--     using (bucket_id = 'fotos-vehiculos')
--     with check (bucket_id = 'fotos-vehiculos');
--
-- drop policy if exists "anon_fotos_vehiculos_delete" on storage.objects;
-- create policy "anon_fotos_vehiculos_delete"
--     on storage.objects for delete to anon
--     using (bucket_id = 'fotos-vehiculos');
--
--  7.5.3 (Opcional) Vuelta COMPLETA al estado anterior: elimina además las
--        políticas `auth_*`. Ejecútalo solo si vuelves a desplegar la app
--        antigua, la que no tiene login.
--
-- do $$
-- declare
--     t text;
--     pol record;
-- begin
--     for t in select unnest(array['Cliente', 'vehiculos', 'orden_de_trabajo']) loop
--         for pol in
--             select policyname
--             from pg_policies
--             where schemaname = 'public' and tablename = t
--         loop
--             execute format('drop policy if exists %I on public.%I', pol.policyname, t);
--         end loop;
--     end loop;
-- end $$;
--
-- drop policy if exists "auth_fotos_vehiculos_insert" on storage.objects;
-- drop policy if exists "auth_fotos_vehiculos_update" on storage.objects;
-- drop policy if exists "auth_fotos_vehiculos_delete" on storage.objects;
--
--  Después de una reversión, vuelve a ejecutar el bloque 7 completo cuando el
--  problema esté resuelto: borra las `anon_all_*` y restaura el acceso con
--  sesión.
-- =======================================================
=====================
-- =====================================================
-- Bloque 8: catálogo de servicios y líneas por orden
-- =====================================================
create table servicios (
  id bigint generated always as identity primary key,
  nombre text not null,
  descripcion text,
  precio_base numeric(10,2) not null default 0,
  activo boolean not null default true,
  created_at timestamptz default now()
);

create table orden_servicios (
  id bigint generated always as identity primary key,
  orden_id bigint not null references orden_de_trabajo(id) on delete cascade,
  servicio_id bigint references servicios(id) on delete set null,
  nombre text not null,
  precio numeric(10,2) not null,
  cantidad numeric(10,2) not null default 1,
  created_at timestamptz default now()
);

alter table servicios enable row level security;
alter table orden_servicios enable row level security;

create policy "servicios_authenticated" on servicios
  for all to authenticated using (true) with check (true);
create policy "orden_servicios_authenticated" on orden_servicios
  for all to authenticated using (true) with check (true);


  -- =====================================================
-- Bloque 9: garantía del trabajo (columnas opcionales)
-- =====================================================
alter table orden_de_trabajo
  add column if not exists garantia_hasta date,
  add column if not exists garantia_km integer,
  add column if not exists garantia_condiciones text,
  add column if not exists km_entrega integer;

-- =====================================================
-- Bloque 10: tipo de línea (servicio / repuesto) y factura de referencia
-- =====================================================
alter table orden_servicios
  add column if not exists tipo text not null default 'servicio'
    check (tipo in ('servicio', 'repuesto')),
  add column if not exists factura_ref text;

-- El catálogo también puede guardar repuestos frecuentes (para los atajos)
alter table servicios
  add column if not exists tipo text not null default 'servicio'
    check (tipo in ('servicio', 'repuesto'));