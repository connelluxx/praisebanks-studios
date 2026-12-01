-- Run once in Supabase Dashboard > SQL Editor to replace the existing portal deals.
-- Existing plan IDs are retained so historical interest rows remain valid.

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
