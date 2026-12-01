-- Pultec (plugin Partes de trabajo): preciario por categoría de operario. El admin crea categorías, pone el precio
-- de cada concepto (horas normales, extras, nocturnidad, dietas y pluses) y asigna una categoría a cada operario.
-- El Excel del mes multiplica lo acumulado por el precio. Cada precio guarda desde cuándo vale: cambiarlo no altera
-- los meses anteriores. Solo lo ve y lo toca el admin (el técnico no ve precios).

create table public.partes_categorias (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  nombre text not null check (length(trim(nombre)) > 0),
  created_at timestamptz not null default now(),
  unique (empresa_id, nombre)
);
comment on table public.partes_categorias is 'Pultec (plugin Partes): categorías de operario, cada una con su preciario.';

-- Un precio por categoría, concepto y fecha de inicio; vale el último con «desde» anterior o igual al fin del mes.
-- precio null = el concepto deja de aplicarse a esa categoría desde esa fecha.
create table public.partes_precios (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  categoria_id uuid not null references public.partes_categorias (id) on delete cascade,
  concepto text not null check (concepto in (
    'normales', 'extras', 'nocturnidad', 'desayuno', 'comida', 'cena', 'pernocta',
    'carga', 'conductor', 'conductor_trailer', 'portugal', 'lavanderia', 'dias_fuera_22'
  )),
  precio numeric(10, 2) check (precio is null or precio >= 0),
  desde date not null default current_date,
  created_at timestamptz not null default now(),
  unique (categoria_id, concepto, desde)
);
create index partes_precios_categoria_idx on public.partes_precios (categoria_id, concepto, desde);
comment on table public.partes_precios is 'Pultec (plugin Partes): precio de cada concepto por categoría, con fecha desde la que vale.';

-- Categoría de cada operario (aparte de trabajadores para no tocar esa tabla).
create table public.partes_operarios (
  trabajador_id uuid primary key references public.trabajadores (id) on delete cascade,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  categoria_id uuid references public.partes_categorias (id) on delete set null
);
comment on table public.partes_operarios is 'Pultec (plugin Partes): categoría de preciario de cada operario.';

do $$
declare t text;
begin
  foreach t in array array['partes_categorias', 'partes_precios', 'partes_operarios'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for all to authenticated
      using (private.es_admin(empresa_id)) with check (private.es_admin(empresa_id))', t || '_admin', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;
