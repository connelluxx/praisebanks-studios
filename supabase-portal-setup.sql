-- Praisebanks Studios investor portal: Supabase setup
-- Run this once in Supabase Dashboard > SQL Editor.
-- Investors can create an email/password account, but their profile starts as
-- pending. Set access_status to 'active' only after approval and payment review.

create table if not exists public.partner_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  full_name text not null default '',
  access_status text not null default 'pending'
    check (access_status in ('pending', 'active', 'suspended')),
  created_at timestamptz not null default now()
);

create table if not exists public.partnership_plans (
  id text primary key,
  name text not null,
  capital_range text not null,
  duration text not null,
  summary text not null,
  details text not null,
  sort_order integer not null default 0,
  active boolean not null default true
);

create table if not exists public.partnership_interests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  plan_id text not null references public.partnership_plans(id),
  status text not null default 'submitted'
    check (status in ('submitted', 'reviewed', 'withdrawn')),
  created_at timestamptz not null default now(),
  unique (user_id, plan_id)
);

create table if not exists public.investor_partnerships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  plan_id text references public.partnership_plans(id),
  plan_name text not null,
  capital_amount numeric(16, 2),
  status text not null default 'active'
    check (status in ('active', 'on_hold', 'completed')),
  start_date date,
  end_date date,
  created_at timestamptz not null default now()
);

create table if not exists public.partner_community_access (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  community_name text not null,
  community_url text not null,
  description text not null default '',
  created_at timestamptz not null default now()
);

-- New accounts receive a private profile in the pending state. An admin fills
-- in the name and changes the status after approval/payment are verified.
create or replace function public.create_pending_partner_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.partner_profiles (user_id, email, access_status)
  values (new.id, new.email, 'pending')
  on conflict (user_id) do update set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_partner_profile on auth.users;
create trigger on_auth_user_created_partner_profile
  after insert on auth.users
  for each row execute function public.create_pending_partner_profile();

revoke all on function public.create_pending_partner_profile() from public, anon, authenticated;

-- Remove the broad default API grants before adding the narrow permissions below.
revoke all on table public.partner_profiles from anon, authenticated;
revoke all on table public.partnership_plans from anon, authenticated;
revoke all on table public.partnership_interests from anon, authenticated;
revoke all on table public.investor_partnerships from anon, authenticated;
revoke all on table public.partner_community_access from anon, authenticated;

grant select on table public.partner_profiles to authenticated;
grant select on table public.partnership_plans to authenticated;
grant select on table public.partnership_interests to authenticated;
grant insert (user_id, plan_id) on table public.partnership_interests to authenticated;
grant select on table public.investor_partnerships to authenticated;
grant select on table public.partner_community_access to authenticated;

alter table public.partner_profiles enable row level security;
alter table public.partnership_plans enable row level security;
alter table public.partnership_interests enable row level security;
alter table public.investor_partnerships enable row level security;
alter table public.partner_community_access enable row level security;

drop policy if exists "Investors can read their own profile" on public.partner_profiles;
create policy "Investors can read their own profile"
  on public.partner_profiles for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Active investors can read available plans" on public.partnership_plans;
create policy "Active investors can read available plans"
  on public.partnership_plans for select to authenticated
  using (
    active
    and exists (
      select 1 from public.partner_profiles p
      where p.user_id = (select auth.uid()) and p.access_status = 'active'
    )
  );

drop policy if exists "Investors can read their own interests" on public.partnership_interests;
create policy "Investors can read their own interests"
  on public.partnership_interests for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "Active investors can submit their own interest" on public.partnership_interests;
create policy "Active investors can submit their own interest"
  on public.partnership_interests for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.partner_profiles p
      where p.user_id = (select auth.uid()) and p.access_status = 'active'
    )
  );

drop policy if exists "Active investors can read their own partnerships" on public.investor_partnerships;
create policy "Active investors can read their own partnerships"
  on public.investor_partnerships for select to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.partner_profiles p
      where p.user_id = (select auth.uid()) and p.access_status = 'active'
    )
  );

drop policy if exists "Active investors can read their community access" on public.partner_community_access;
create policy "Active investors can read their community access"
  on public.partner_community_access for select to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.partner_profiles p
      where p.user_id = (select auth.uid()) and p.access_status = 'active'
    )
  );

-- These are the two options currently shown in the application. You can edit
-- descriptions and availability from Table Editor after this initial seed.
insert into public.partnership_plans
  (id, name, capital_range, duration, summary, details, sort_order)
values
  (
    'strategic-capital',
    'Strategic Capital Partnership',
    '$100,000–$1,000,000',
    '1 year',
    'A larger capital partnership pathway for approved investors.',
    'The proposed allocation, trading approach, responsibilities, reporting, risk arrangements, and exit terms must be confirmed in your individual written partnership agreement before you commit.',
    1
  ),
  (
    'growth-capital',
    'Growth Capital Partnership',
    '$50,000–$100,000',
    '6 months to 1 year',
    'A partnership pathway for approved investors considering a smaller allocation.',
    'The proposed allocation, trading approach, responsibilities, reporting, risk arrangements, and exit terms must be confirmed in your individual written partnership agreement before you commit.',
    2
  )
on conflict (id) do nothing;

-- ADMIN ACTIVATION (run in SQL Editor only after verification):
-- update public.partner_profiles
-- set full_name = 'Investor name', access_status = 'active'
-- where email = 'investor@example.com';
-- Then add rows to investor_partnerships and partner_community_access as needed.
