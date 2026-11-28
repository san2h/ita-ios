-- +iTACARÉ — exclusão de conta (App Store Guideline 5.1.1(v)). Rode no SQL Editor do Supabase. Idempotente.
--
-- O app chama a RPC `delete_my_account()`. Ela apaga os dados do usuário logado em cada tabela conhecida
-- (ignora tabela/coluna que não exista) e, por fim, remove o usuário de auth.users.
-- Se alguma tabela ainda apontar para o usuário sem ON DELETE CASCADE, o último passo falha e a função
-- devolve o nome da restrição: ajuste essa tabela (ou adicione-a na lista) e rode de novo.
-- TESTE com uma conta descartável antes de publicar.

create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  uid uuid := auth.uid();
  pair text[];
  -- {tabela, coluna}: filhos e conteúdo primeiro, perfil por último.
  pairs text[][] := array[
    ['delivery_messages','sender_id'],
    ['service_messages','sender_id'], ['service_messages','receiver_id'],
    ['rides_messages','sender_id'],   ['rides_messages','receiver_id'],
    ['marketplace_messages','sender_id'], ['marketplace_messages','receiver_id'],
    ['rental_messages','sender_id'],  ['rental_messages','receiver_id'],
    ['club_messages','user_id'], ['club_photos','user_id'], ['club_members','user_id'],
    ['service_reviews','user_id'], ['rental_likes','user_id'], ['rental_follows','user_id'],
    ['follows','follower_id'], ['follows','following_id'],
    ['friends','user_id'], ['friends','friend_id'],
    ['alerts','user_id'],
    ['user_blocks','blocker_id'], ['user_blocks','blocked_id'],
    ['content_reports','reporter_id'], ['content_reports','reported_user_id'],
    ['merchant_checkins','user_id'], ['xp_transactions','user_id'], ['itacoin_transactions','user_id'],
    ['device_tokens','user_id'],
    ['deliveries','client_id'],
    ['rides','driver_id'], ['products','seller_id'], ['rentals','host_id'],
    ['service_providers','user_id'],
    ['profiles','id']
  ];
begin
  if uid is null then raise exception 'não autenticado'; end if;

  -- Entregas em que a pessoa era o entregador: mantém o pedido do cliente, só solta o entregador.
  begin
    update public.deliveries set driver_id = null where driver_id = uid;
  exception when undefined_table or undefined_column or others then null;
  end;

  foreach pair slice 1 in array pairs loop
    begin
      execute format('delete from public.%I where %I = $1', pair[1], pair[2]) using uid;
    exception
      when undefined_table or undefined_column then null;           -- tabela/coluna não existe aqui
      when foreign_key_violation then
        raise notice 'não foi possível limpar %.% (referenciado por outra tabela)', pair[1], pair[2];
    end;
  end loop;

  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
