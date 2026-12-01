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
  active boolean not null default true,
  badge text,
  status text not null default 'available'
    check (status in ('available', 'coming_soon'))
);

alter table public.partnership_plans add column if not exists badge text;
alter table public.partnership_plans add column if not exists status text not null default 'available';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'partnership_plans_status_check'
      and conrelid = 'public.partnership_plans'::regclass
  ) then
    alter table public.partnership_plans
      add constraint partnership_plans_status_check
      check (status in ('available', 'coming_soon'));
  end if;
end
$$;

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

-- Refresh the portal deals while keeping old rows available for historical
-- interest records. Rows outside the current offer are hidden from investors.
update public.partnership_plans
set active = false
where id not in (
  'growth-capital', 'strategic-capital', 'accelerated-capital', 'premium-capital',
  'high-growth-capital', 'elite-capital', 'institutional-capital', 'supreme-capital'
);

insert into public.partnership_plans
  (id, name, capital_range, duration, summary, details, sort_order, badge, status)
values
  (
    'growth-capital',
    'Growth Capital Partnership',
    '$50,000 to $100,000',
    '6 months to 1 year',
    'A moderate capital option for investors seeking a balanced approach.',
    'Ideal for investors looking to enter forex trading with a moderate capital allocation. Suitable for those who prefer a balanced approach, steady trading opportunities, and a manageable level of risk.',
    1,
    null,
    'available'
  ),
  (
    'strategic-capital',
    'Strategic Capital Partnership',
    '$100,000 to $1,000,000 (with possibility of withdrawal on a fixed time period based on agreement)',
    '1 year',
    'A higher capital option for investors comfortable with active forex trading.',
    'For investors with a higher risk appetite who are comfortable exposing a substantial amount of capital to active forex trading. Suitable for those who understand the possibility of significant gains as well as significant losses.',
    2,
    'Most Popular',
    'available'
  ),
  (
    'accelerated-capital',
    'Accelerated Capital Partnership',
    '$50,000 to $200,000',
    '3 to 6 months',
    'An option with a more aggressive trading approach and shorter investment period.',
    'Suitable for investors seeking a shorter investment period with a more aggressive trading approach. Best for those who are comfortable with higher risk and potential fluctuations in their capital.',
    3,
    null,
    'available'
  ),
  (
    'premium-capital',
    'Premium Capital Partnership',
    '$150,000 to $500,000',
    '1 year',
    'A structured option for investors committing larger capital for one year.',
    'Designed for investors looking to commit a larger amount of capital over a longer period. Suitable for those who prefer a structured trading approach without the pressure of frequent withdrawals.',
    4,
    null,
    'available'
  ),
  (
    'high-growth-capital',
    'High Growth Capital Partnership',
    '$300,000 to $2,000,000',
    '6 to 12 months',
    'A higher capital option for investors comfortable with extended commitments.',
    'Designed for investors with substantial capital who are comfortable with extended commitments and understand that larger trading opportunities also come with significant risks. Suitable for those willing to take a more active position in a high capital trading partnership.',
    5,
    null,
    'available'
  ),
  (
    'elite-capital',
    'Elite Capital Partnership',
    '$500,000 to $1,000,000 (with possibility of withdrawal every 3 months based on agreement)',
    '1 to 2 years',
    'An extended partnership for experienced investors with considerable financial capacity.',
    'Tailored for experienced investors with considerable financial capacity who can commit capital for an extended period. Suitable for investors who prioritize extended partnership opportunities over earlier access to their funds.',
    6,
    null,
    'available'
  ),
  (
    'institutional-capital',
    'Institutional Capital Partnership',
    '$750,000 to $3,000,000+ (with possibility of withdrawal every 3 months based on agreement)',
    '1 to 2 years',
    'A substantial partnership option for high net worth investors and institutions.',
    'Reserved for high net worth investors and institutions willing to commit substantial capital to a professionally managed trading partnership. Best suited for investors with a strong understanding of trading risks and the financial capacity to withstand potential losses.',
    7,
    null,
    'available'
  ),
  (
    'supreme-capital',
    'Supreme Capital Partnership',
    '$20,000 to $1,000,000',
    '6 months',
    'Coming soon: A six month option for investors interested in an aggressive approach.',
    'Designed for bold investors with a high risk appetite who are willing to commit low capital to an aggressive forex trading approach. Suitable for investors who understand the possibility of significant market fluctuations and are financially prepared to take on substantial risk in pursuit of higher potential returns. Tagline: For investors willing to take bigger risks and embrace bigger opportunities.',
    8,
    'Most Requested',
    'coming_soon'
  )
on conflict (id) do update set
  name = excluded.name,
  capital_range = excluded.capital_range,
  duration = excluded.duration,
  summary = excluded.summary,
  details = excluded.details,
  sort_order = excluded.sort_order,
  badge = excluded.badge,
  status = excluded.status,
  active = true;

-- ADMIN ACTIVATION (run in SQL Editor only after verification):
-- update public.partner_profiles
-- set full_name = 'Investor name', access_status = 'active'
-- where email = 'investor@example.com';
-- Then add rows to investor_partnerships and partner_community_access as needed.
