-- Pultec (plugin Partes de trabajo): cada categoría de operario define sus propios pluses (nombre y precio). El
-- técnico elige entre los pluses de su categoría al rellenar el parte (sin ver precios). Un plus quitado se marca
-- inactivo para que los partes y Excel de meses pasados lo sigan mostrando.

create table public.partes_pluses (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  categoria_id uuid not null references public.partes_categorias (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) > 0),
  orden int not null default 0,
  activo boolean not null default true,
  created_at timestamptz not null default now()
);
create index partes_pluses_categoria_idx on public.partes_pluses (categoria_id, orden);
comment on table public.partes_pluses is 'Pultec (plugin Partes): pluses de cada categoría; el precio va en partes_precios (concepto plus:<id>).';

alter table public.partes_pluses enable row level security;
-- Los nombres los lee toda la empresa (el técnico los elige en su parte); solo el admin los cambia.
create policy partes_pluses_select on public.partes_pluses for select to authenticated
  using (private.es_miembro(empresa_id));
create policy partes_pluses_admin on public.partes_pluses for all to authenticated
  using (private.es_admin(empresa_id)) with check (private.es_admin(empresa_id));
revoke all on public.partes_pluses from anon;
grant select, insert, update, delete on public.partes_pluses to authenticated;

-- El técnico puede saber su propia categoría (para ver sus pluses); los precios siguen siendo solo del admin.
create policy partes_operarios_propio on public.partes_operarios for select to authenticated
  using (trabajador_id = private.mi_trabajador(empresa_id));

-- Precio de un plus de categoría: concepto «plus:<id del plus>».
alter table public.partes_precios drop constraint partes_precios_concepto_check;
alter table public.partes_precios add constraint partes_precios_concepto_check check (
  concepto in (
    'normales', 'extras', 'nocturnidad', 'desayuno', 'comida', 'cena', 'pernocta',
    'carga', 'conductor', 'conductor_trailer', 'portugal', 'lavanderia', 'dias_fuera_22'
  )
  or concepto ~ '^plus:[0-9a-f-]{36}$'
);

-- Pluses del parte: los fijos de antes o el id de un plus de categoría.
create function private.pluses_validos(p text[]) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(bool_and(
    x in ('carga', 'conductor', 'conductor_trailer', 'portugal', 'lavanderia', 'dias_fuera_22')
    or x ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  ), true) from unnest(p) as x
$$;

alter table public.partes_trabajo drop constraint partes_trabajo_pluses_check;
alter table public.partes_trabajo add constraint partes_trabajo_pluses_check check (private.pluses_validos(pluses));
