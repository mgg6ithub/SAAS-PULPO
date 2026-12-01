-- Pultec: plugins de la empresa (Ajustes generales → Plugins) y el primero, «Partes de trabajo»: cada técnico rellena
-- el parte de su día (proyecto, horas, dietas, pluses, vehículo) y la oficina descarga el mes en Excel, un bloque por
-- operario con los días en columnas (como la hoja que llevaban a mano).

create table public.plugins_empresa (
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  plugin text not null check (plugin in ('partes_trabajo')),
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (empresa_id, plugin)
);
comment on table public.plugins_empresa is 'Pultec: plugins que la empresa tiene activados (los activa el admin).';

alter table public.plugins_empresa enable row level security;
-- Todos los de la empresa lo leen (el técnico necesita saber si tiene que rellenar el parte); solo el admin lo cambia.
create policy plugins_empresa_select on public.plugins_empresa for select to authenticated
  using (private.es_miembro(empresa_id));
create policy plugins_empresa_insert on public.plugins_empresa for insert to authenticated
  with check (private.es_admin(empresa_id));
create policy plugins_empresa_update on public.plugins_empresa for update to authenticated
  using (private.es_admin(empresa_id)) with check (private.es_admin(empresa_id));
create policy plugins_empresa_delete on public.plugins_empresa for delete to authenticated
  using (private.es_admin(empresa_id));
revoke all on public.plugins_empresa from anon;
grant select, insert, update, delete on public.plugins_empresa to authenticated;

-- Un parte por operario y día. Las líneas son lo trabajado: [{proyecto, inicio "HH:MM", fin "HH:MM", trabajo}].
create table public.partes_trabajo (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  trabajador_id uuid not null references public.trabajadores (id) on delete cascade,
  fecha date not null,
  descanso boolean not null default false,
  lineas jsonb not null default '[]' check (jsonb_typeof(lineas) = 'array'),
  horas_normales numeric(4, 2) not null default 0 check (horas_normales between 0 and 24),
  horas_extras numeric(4, 2) not null default 0 check (horas_extras between 0 and 24),
  nocturnidad numeric(4, 2) not null default 0 check (nocturnidad between 0 and 24),
  desayuno boolean not null default false,
  comida boolean not null default false,
  cena boolean not null default false,
  pernocta boolean not null default false,
  pluses text[] not null default '{}'
    check (pluses <@ array['carga', 'conductor', 'conductor_trailer', 'portugal', 'lavanderia', 'dias_fuera_22']),
  vehiculo text not null default '',
  observaciones text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (trabajador_id, fecha)
);
create index partes_trabajo_empresa_fecha_idx on public.partes_trabajo (empresa_id, fecha);
comment on table public.partes_trabajo is
  'Pultec (plugin Partes de trabajo): parte diario de cada operario; la oficina lo descarga por meses en Excel.';

create trigger partes_trabajo_updated_at before update on public.partes_trabajo
  for each row execute function private.tocar_updated_at();

alter table public.partes_trabajo enable row level security;
-- El admin ve y corrige todos; el técnico, solo los suyos.
create policy partes_trabajo_select on public.partes_trabajo for select to authenticated
  using (private.es_admin(empresa_id) or trabajador_id = private.mi_trabajador(empresa_id));
create policy partes_trabajo_insert on public.partes_trabajo for insert to authenticated
  with check (private.es_admin(empresa_id) or trabajador_id = private.mi_trabajador(empresa_id));
create policy partes_trabajo_update on public.partes_trabajo for update to authenticated
  using (private.es_admin(empresa_id) or trabajador_id = private.mi_trabajador(empresa_id))
  with check (private.es_admin(empresa_id) or trabajador_id = private.mi_trabajador(empresa_id));
create policy partes_trabajo_delete on public.partes_trabajo for delete to authenticated
  using (private.es_admin(empresa_id) or trabajador_id = private.mi_trabajador(empresa_id));
revoke all on public.partes_trabajo from anon;
grant select, insert, update, delete on public.partes_trabajo to authenticated;
