-- +iTACARÉ — Delivery: proteções no servidor (OPCIONAL, mas recomendado antes de abrir para o público).
-- Idempotente. Rode no SQL Editor do Supabase. Compatível com o fluxo do web e do iOS.
--
-- 1) Nota média do entregador: o web tentava gravar rating_avg no perfil de OUTRA pessoa pelo cliente
--    (o RLS normalmente bloqueia). Aqui o servidor recalcula quando a nota da entrega muda.
-- 2) Só as partes mexem na entrega, só nas transições válidas, e campos-chave não mudam depois de criados.

begin;

create or replace function public.deliveries_recalc_rating()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.driver_id is not null and new.rating is not null then
    update public.profiles p
       set rating_avg = coalesce(sub.avg_rating, 5.0)::numeric(3,2),
           total_ratings = sub.cnt
      from (select avg(rating)::numeric as avg_rating, count(*)::int as cnt
              from public.deliveries
             where driver_id = new.driver_id and rating is not null) sub
     where p.id = new.driver_id;
  end if;
  return new;
end $$;

drop trigger if exists trg_deliveries_rating on public.deliveries;
create trigger trg_deliveries_rating
  after insert or update of rating on public.deliveries
  for each row execute function public.deliveries_recalc_rating();

create or replace function public.deliveries_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  ok boolean := false;
begin
  -- service_role / SQL Editor (sem usuário logado) passa direto.
  if uid is null then return new; end if;

  -- Campos que nunca mudam depois de criados.
  if new.client_id is distinct from old.client_id
     or new.description is distinct from old.description
     or new.origin_address is distinct from old.origin_address
     or new.dest_address is distinct from old.dest_address
     or new.origin_lat is distinct from old.origin_lat or new.origin_lng is distinct from old.origin_lng
     or new.dest_lat is distinct from old.dest_lat or new.dest_lng is distinct from old.dest_lng then
    raise exception 'campos da entrega não podem ser alterados';
  end if;

  -- Só o cliente muda a nota, e só depois de concluída.
  if new.rating is distinct from old.rating then
    if uid <> old.client_id or old.status <> 'completed' then
      raise exception 'apenas o cliente avalia, após a conclusão';
    end if;
  end if;

  if new.status is not distinct from old.status then
    if new.driver_id is distinct from old.driver_id then
      raise exception 'entregador só muda ao aceitar';
    end if;
    return new;
  end if;

  -- Transições válidas e quem pode fazê-las.
  if old.status = 'pending' and new.status = 'accepted' then
    ok := new.driver_id = uid and uid <> old.client_id;               -- aceitar
  elsif old.status = 'accepted' and new.status = 'arrived' then
    ok := uid = old.driver_id and new.driver_id = old.driver_id;      -- entregador chegou
  elsif old.status = 'arrived' and new.status = 'in_transit' then
    ok := uid = old.client_id and new.driver_id is not distinct from old.driver_id;  -- cliente entrega o pacote
  elsif old.status = 'in_transit' and new.status = 'completed' then
    ok := uid = old.driver_id and new.driver_id = old.driver_id;      -- entregador conclui
  elsif old.status in ('pending','accepted','arrived') and new.status in ('canceled','cancelled') then
    ok := uid = old.client_id or uid = old.driver_id;                 -- qualquer parte cancela antes da retirada
  end if;

  if not ok then
    raise exception 'transição de status não permitida (% -> %)', old.status, new.status;
  end if;
  return new;
end $$;

drop trigger if exists trg_deliveries_guard on public.deliveries;
create trigger trg_deliveries_guard
  before update on public.deliveries
  for each row execute function public.deliveries_guard();

commit;

-- Teste rápido depois de rodar: peça uma entrega pelo app, aceite com outra conta e siga o fluxo até concluir.
-- Se algo do web quebrar, remova só o guarda: drop trigger trg_deliveries_guard on public.deliveries;
