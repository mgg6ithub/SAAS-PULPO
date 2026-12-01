-- Pultec (plugin Partes de trabajo): un parte validado por la oficina queda fijo para el técnico: no puede
-- cambiarlo ni borrarlo (el admin sí puede corregirlo).

create or replace function private.partes_trabajo_revision() returns trigger
language plpgsql set search_path = '' as $$
begin
  if not private.es_admin(new.empresa_id) then
    if tg_op = 'UPDATE' and old.estado = 'validado' then
      raise exception 'El parte ya está validado por la oficina y no se puede cambiar' using errcode = '42501';
    end if;
    new.estado := 'pendiente';
    new.revisado_at := null;
    new.nota_revision := '';
    new.cambios := '{}';
    new.cambiado_at := null;
  end if;
  return new;
end;
$$;

drop policy partes_trabajo_delete on public.partes_trabajo;
create policy partes_trabajo_delete on public.partes_trabajo for delete to authenticated
  using (
    private.es_admin(empresa_id)
    or (trabajador_id = private.mi_trabajador(empresa_id) and estado <> 'validado')
  );
