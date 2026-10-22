-- ============================================================================
--  Taller Mecánico · Script de esquema y políticas RLS (PostgreSQL / Supabase)
-- ============================================================================
--
--  Ejecuta este script en el SQL Editor de Supabase (Dashboard > SQL Editor).
--  Está dividido en seis bloques:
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
--
--  IMPORTANTE SOBRE SEGURIDAD
--  El bloque 2 deja a cualquier persona que tenga la URL + la clave `anon`
--  able de leer y escribir en estas tablas. Es aceptable para una app interna
--  de un único taller, pero NO publiques la app con la clave anon en el
--  bundle: cualquiera podría leer los datos de tus clientes.
--  Para producción, sustituye estas políticas por políticas que usen
--  `auth.uid()` y activa el login de Supabase Auth.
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
--  * Para endurecer el acceso en el futuro:
--
--      alter table public."Cliente" enable row level security;
--      create policy "usuarios_autenticados_Cliente"
--          on public."Cliente" for all to authenticated
--          using (true) with check (true);
--      drop policy "anon_all_Cliente" on public."Cliente";
--
--    y activar el login de Supabase Auth en la app.
--
--  * No uses la clave `service_role` en la app: se salta las políticas RLS y
--    sería equivalente a dejar la base de datos abierta.
