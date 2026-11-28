-- Moderação de conteúdo de usuários (Guideline 1.2 da App Store): denúncias e bloqueios.
-- Rodar no SQL Editor do Supabase (projeto jjdrudvqkfqbvayhyfrh). Idempotente.

create table if not exists public.user_blocks (
  blocker_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table if not exists public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  content_type text not null,
  content_id text not null,
  reported_user_id uuid not null references auth.users(id) on delete cascade,
  club_id text,
  reason text not null,
  status text not null default 'open' check (status in ('open', 'reviewed', 'dismissed')),
  created_at timestamptz not null default now()
);

-- Tipos aceitos (Clubes + Serviços, Caronas, Mercado e BnB). Recriada a cada execução para aceitar tipos novos.
alter table public.content_reports drop constraint if exists content_reports_content_type_check;
alter table public.content_reports add constraint content_reports_content_type_check check (content_type in (
  'club_message', 'club_photo', 'user',
  'service', 'ride', 'product', 'rental', 'alert',
  'service_message', 'ride_message', 'product_message', 'rental_message','delivery','delivery_message'
));

create index if not exists content_reports_status_idx on public.content_reports (status, created_at desc);

alter table public.user_blocks enable row level security;
alter table public.content_reports enable row level security;

-- Bloqueios: cada usuário vê, cria e remove só os seus.
drop policy if exists "blocks_select_own" on public.user_blocks;
create policy "blocks_select_own" on public.user_blocks for select to authenticated using (blocker_id = auth.uid());
drop policy if exists "blocks_insert_own" on public.user_blocks;
create policy "blocks_insert_own" on public.user_blocks for insert to authenticated with check (blocker_id = auth.uid());
drop policy if exists "blocks_delete_own" on public.user_blocks;
create policy "blocks_delete_own" on public.user_blocks for delete to authenticated using (blocker_id = auth.uid());

-- Denúncias: qualquer usuário logado cria a sua; ninguém lê pelo app (a equipe vê no painel/SQL do Supabase).
drop policy if exists "reports_insert_own" on public.content_reports;
create policy "reports_insert_own" on public.content_reports for insert to authenticated with check (reporter_id = auth.uid());

-- Revisão das denúncias abertas (rodar no SQL Editor):
--   select r.created_at, r.content_type, r.reason, r.content_id, p.full_name as denunciado
--   from content_reports r left join profiles p on p.id = r.reported_user_id
--   where r.status = 'open' order by r.created_at desc;
