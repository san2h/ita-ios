-- OPCIONAL — só rode se quiser que cada comerciante veja apenas as PRÓPRIAS notas.
-- Hoje o painel (web e iOS) lê TODAS as linhas de financial_receipts, e a coluna do dono não existe.
-- Eu não vi as policies atuais da tabela: confira em Authentication > Policies antes de rodar.
-- Notas já gravadas ficam com user_id nulo (só admin enxerga).

alter table public.financial_receipts
  add column if not exists user_id uuid default auth.uid() references auth.users(id) on delete set null;

alter table public.financial_receipts enable row level security;

drop policy if exists "receipts_owner_select" on public.financial_receipts;
create policy "receipts_owner_select" on public.financial_receipts
  for select to authenticated using (user_id = auth.uid() or public.is_app_admin());

drop policy if exists "receipts_owner_insert" on public.financial_receipts;
create policy "receipts_owner_insert" on public.financial_receipts
  for insert to authenticated with check (user_id = auth.uid() or public.is_app_admin());

drop policy if exists "receipts_admin_delete" on public.financial_receipts;
create policy "receipts_admin_delete" on public.financial_receipts
  for delete to authenticated using (public.is_app_admin());
