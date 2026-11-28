-- +iTACARÉ iOS — verificação do backend (SÓ LEITURA, pode rodar quantas vezes quiser)
-- Cole no SQL Editor do Supabase. Cada bloco devolve uma tabela; "ok = false" indica o que falta.

-- 1) Tabelas necessárias
select t as tabela, to_regclass('public.' || t) is not null as ok
from unnest(array['user_blocks','content_reports','deliveries','delivery_messages',
  'service_messages','rides_messages','marketplace_messages','rental_messages','alerts','friends','xp_rules']) t;

-- 2) Função award_xp
select 'award_xp' as funcao, exists(select 1 from pg_proc where proname='award_xp') as ok;

-- 3) Regras de XP usadas pelo app
select a as acao, exists(select 1 from public.xp_rules where action_type = a) as ok
from unnest(array['JOIN_CLUB','REQUEST_SERVICE','REVIEW_SERVICE','REGISTER_SERVICE','OFFER_RIDE',
  'REQUEST_RIDE','MEET_RIDE','CREATE_RENTAL','SEND_SOS_INVITE','ACCEPT_SOS','DELIVERY_COMPLETE']) a;

-- 4) Políticas RLS (revise se cada tabela tem políticas e RLS ligado)
select c.relname as tabela, c.relrowsecurity as rls_ligado, count(p.policyname) as politicas
from pg_class c
join pg_namespace n on n.oid = c.relnamespace and n.nspname='public'
left join pg_policies p on p.tablename = c.relname and p.schemaname='public'
where c.relname in ('service_messages','rides_messages','marketplace_messages','rental_messages',
  'alerts','friends','deliveries','delivery_messages','user_blocks','content_reports')
group by c.relname, c.relrowsecurity order by 1;
