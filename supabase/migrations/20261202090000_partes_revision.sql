-- Pultec (plugin Partes de trabajo): la oficina revisa cada parte. Lo da por bueno o lo rechaza, y puede corregirlo;
-- al técnico le llega qué se le ha cambiado. Si el técnico vuelve a guardar su parte, pasa otra vez a pendiente.

alter table public.partes_trabajo
  add column estado text not null default 'pendiente' check (estado in ('pendiente', 'validado', 'rechazado')),
  add column revisado_at timestamptz,
  add column nota_revision text not null default '',
  add column cambios text[] not null default '{}',
  add column cambiado_at timestamptz;

comment on column public.partes_trabajo.estado is 'pendiente (lo ha mandado el técnico), validado o rechazado (la oficina).';
comment on column public.partes_trabajo.cambios is 'Datos que corrigió la oficina en su última revisión (para avisar al técnico).';

create index partes_trabajo_estado_idx on public.partes_trabajo (empresa_id, estado);

-- Solo el admin revisa: lo que guarde el técnico vuelve a pendiente y sin datos de revisión.
create function private.partes_trabajo_revision() returns trigger
language plpgsql set search_path = '' as $$
begin
  if not private.es_admin(new.empresa_id) then
    new.estado := 'pendiente';
    new.revisado_at := null;
    new.nota_revision := '';
    new.cambios := '{}';
    new.cambiado_at := null;
  end if;
  return new;
end;
$$;

create trigger partes_trabajo_revision before insert or update on public.partes_trabajo
  for each row execute function private.partes_trabajo_revision();
