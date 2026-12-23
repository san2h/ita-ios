-- +iTACARÉ — painel administrativo no app (fila de denúncias e métricas). Rode no SQL Editor do Supabase. Idempotente.
-- Versão de 23/12/2026: usa as colunas atuais de content_reports (target_type/target_id). RODE DE NOVO se rodou a antiga.
--
-- SEGURANÇA: a verificação de admin usa `profiles.user_type = 'admin'` (tabela, não o user_metadata do login).
-- O user_metadata pode ser editado pelo próprio usuário, então NÃO use `user_metadata.user_type` em políticas.
-- IMPORTANTE: confira que a política de UPDATE em `profiles` NÃO deixa o usuário alterar a própria coluna `user_type`
-- (senão qualquer um viraria admin). Teste: logado como usuário comum, `update profiles set user_type='admin' where id = auth.uid()` deve falhar.

create or replace function public.is_app_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and user_type = 'admin');
$$;
revoke all on function public.is_app_admin() from public;
grant execute on function public.is_app_admin() to authenticated;

-- A lista de denúncias é lida direto de content_reports (políticas de admin em 20261205140000_conta_moderacao.sql, repo web).
drop function if exists public.admin_list_reports();
drop function if exists public.admin_review_report(uuid, text);

-- Remove o conteúdo denunciado (lista fixa de tabelas; denúncia de "user" não apaga nada) e marca como resolvida.
create or replace function public.admin_remove_reported_content(p_report_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.content_reports%rowtype;
  tbl text;
begin
  if not public.is_app_admin() then raise exception 'acesso negado'; end if;
  select * into r from public.content_reports where id = p_report_id;
  if not found then raise exception 'denúncia não encontrada'; end if;

  tbl := case r.target_type
    when 'club_message' then 'club_messages'
    when 'club_photo' then 'club_photos'
    when 'service' then 'service_providers'
    when 'servico' then 'service_providers'
    when 'vaga' then 'service_providers'
    when 'ride' then 'rides'
    when 'carona' then 'rides'
    when 'product' then 'products'
    when 'anuncio' then 'products'
    when 'rental' then 'rentals'
    when 'aluguel' then 'rentals'
    when 'alert' then 'alerts'
    when 'alerta' then 'alerts'
    when 'sos' then 'alerts'
    when 'post' then 'posts'
    when 'service_message' then 'service_messages'
    when 'ride_message' then 'rides_messages'
    when 'product_message' then 'marketplace_messages'
    when 'rental_message' then 'rental_messages'
    when 'delivery' then 'deliveries'
    when 'delivery_message' then 'delivery_messages'
    else null end;

  if tbl is null then
    update public.content_reports set status = 'resolved', resolved_at = now(), resolved_by = auth.uid() where id = p_report_id;
    return 'sem conteúdo para remover (denúncia de usuário): marcada como resolvida';
  end if;

  begin
    execute format('delete from public.%I where id::text = $1', tbl) using r.target_id;
  exception when undefined_table or undefined_column then
    return 'tabela ' || tbl || ' não existe ou não tem coluna id';
  end;
  update public.content_reports set status = 'resolved', resolved_at = now(), resolved_by = auth.uid() where id = p_report_id;
  return 'conteúdo removido';
end;
$$;

-- Números do painel.
create or replace function public.admin_metrics()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare out jsonb := '{}'::jsonb; n bigint;
begin
  if not public.is_app_admin() then raise exception 'acesso negado'; end if;
  select count(*) into n from public.profiles; out := out || jsonb_build_object('users', n);
  begin select count(*) into n from public.merchants; out := out || jsonb_build_object('merchants', n);
  exception when undefined_table then null; end;
  begin select count(*) into n from public.merchant_checkins where created_at > now() - interval '30 days'; out := out || jsonb_build_object('checkins30d', n);
  exception when undefined_table then null; end;
  begin select count(*) into n from public.events where date >= current_date; out := out || jsonb_build_object('upcomingEvents', n);
  exception when undefined_table then null; end;
  select count(*) into n from public.content_reports where status = 'open'; out := out || jsonb_build_object('openReports', n);
  return out;
end;
$$;

revoke all on function public.admin_remove_reported_content(uuid), public.admin_metrics() from public;
grant execute on function public.admin_remove_reported_content(uuid), public.admin_metrics() to authenticated;
