-- =====================================================================
--  BTL Gestion — base de données Supabase (PostgreSQL)
--  À coller en entier dans Supabase > SQL Editor > New query > Run.
--  On peut le relancer sans risque : rien n'est supprimé.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
--  Enseignants
-- ---------------------------------------------------------------------
create table if not exists public.teachers (
  id            uuid primary key default gen_random_uuid(),
  full_name     text not null,
  phone         text,
  email         text,
  specialty     text,
  share_percent numeric(5,2) not null default 50
                check (share_percent >= 0 and share_percent <= 100),
  active        boolean not null default true,
  notes         text,
  created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------
--  Formations (cours)
--  payment_mode : 'monthly' = mensuel, 'full' = prix total (en tranches)
-- ---------------------------------------------------------------------
create table if not exists public.courses (
  id              uuid primary key default gen_random_uuid(),
  name            text not null,
  category        text,
  payment_mode    text not null default 'monthly'
                  check (payment_mode in ('monthly','full')),
  monthly_fee     numeric(12,2) not null default 0 check (monthly_fee >= 0),
  full_price      numeric(12,2) not null default 0 check (full_price >= 0),
  installments    int not null default 1 check (installments >= 1),
  duration_months int check (duration_months is null or duration_months >= 1),
  description     text,
  active          boolean not null default true,
  created_at      timestamptz not null default now()
);

-- ---------------------------------------------------------------------
--  Salles
-- ---------------------------------------------------------------------
create table if not exists public.rooms (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  capacity   int,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
--  Groupes
-- ---------------------------------------------------------------------
create table if not exists public.groups (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  course_id  uuid not null references public.courses(id) on delete restrict,
  teacher_id uuid references public.teachers(id) on delete set null,
  room_id    uuid references public.rooms(id) on delete set null,
  level      text,
  start_date date,
  end_date   date,
  capacity   int,
  status     text not null default 'active'
             check (status in ('planned','active','finished')),
  created_at timestamptz not null default now()
);

-- Emploi du temps : weekday 1 = lundi … 7 = dimanche
create table if not exists public.schedules (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid not null references public.groups(id) on delete cascade,
  weekday    int not null check (weekday between 1 and 7),
  start_time time not null,
  end_time   time not null,
  check (end_time > start_time)
);

-- ---------------------------------------------------------------------
--  Élèves
-- ---------------------------------------------------------------------
create table if not exists public.students (
  id           uuid primary key default gen_random_uuid(),
  full_name    text not null,
  phone        text,
  parent_phone text,
  email        text,
  birth_date   date,
  gender       text check (gender is null or gender in ('M','F')),
  address      text,
  level        text,
  notes        text,
  status       text not null default 'active'
               check (status in ('active','inactive')),
  created_at   timestamptz not null default now()
);

-- Inscription d'un élève dans un groupe
create table if not exists public.enrollments (
  id           uuid primary key default gen_random_uuid(),
  student_id   uuid not null references public.students(id) on delete cascade,
  group_id     uuid not null references public.groups(id) on delete cascade,
  enrolled_at  date not null default current_date,
  ended_at     date,
  status       text not null default 'active'
               check (status in ('active','finished','dropped')),
  agreed_price numeric(12,2) check (agreed_price is null or agreed_price >= 0),
  discount     numeric(12,2) not null default 0 check (discount >= 0),
  created_at   timestamptz not null default now(),
  unique (student_id, group_id)
);

-- ---------------------------------------------------------------------
--  Paiements des élèves (chaque paiement = un reçu numéroté)
-- ---------------------------------------------------------------------
create table if not exists public.payments (
  id            uuid primary key default gen_random_uuid(),
  receipt_no    bigint generated always as identity (start with 1001) unique,
  enrollment_id uuid not null references public.enrollments(id) on delete restrict,
  student_id    uuid not null references public.students(id) on delete restrict,
  amount        numeric(12,2) not null check (amount > 0),
  paid_at       date not null default current_date,
  method        text not null default 'cash'
                check (method in ('cash','ccp','baridimob','virement','autre')),
  period        text,
  note          text,
  created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------
--  Séances et présences
-- ---------------------------------------------------------------------
create table if not exists public.sessions (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references public.groups(id) on delete cascade,
  teacher_id   uuid references public.teachers(id) on delete set null,
  session_date date not null default current_date,
  topic        text,
  created_at   timestamptz not null default now(),
  unique (group_id, session_date)
);

create table if not exists public.attendance (
  id         uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  status     text not null default 'present'
             check (status in ('present','absent','late','excused')),
  unique (session_id, student_id)
);

-- ---------------------------------------------------------------------
--  Paiements versés aux enseignants
-- ---------------------------------------------------------------------
create table if not exists public.teacher_payouts (
  id         uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.teachers(id) on delete cascade,
  period     text not null,              -- 'AAAA-MM'
  amount     numeric(12,2) not null check (amount > 0),
  paid_at    date not null default current_date,
  note       text,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
--  Prospects (demandes d'information, Instagram, Facebook…)
-- ---------------------------------------------------------------------
create table if not exists public.leads (
  id              uuid primary key default gen_random_uuid(),
  full_name       text not null,
  phone           text,
  source          text not null default 'instagram'
                  check (source in ('instagram','facebook','whatsapp','telephone','visite','autre')),
  course_interest text,
  status          text not null default 'new'
                  check (status in ('new','contacted','test','enrolled','lost')),
  follow_up_date  date,
  note            text,
  created_at      timestamptz not null default now()
);

-- ---------------------------------------------------------------------
--  Index pour les recherches rapides (plus de 300 élèves)
-- ---------------------------------------------------------------------
create index if not exists students_name_idx   on public.students (lower(full_name));
create index if not exists students_status_idx on public.students (status);
create index if not exists enroll_student_idx  on public.enrollments (student_id);
create index if not exists enroll_group_idx    on public.enrollments (group_id);
create index if not exists payments_student_idx on public.payments (student_id);
create index if not exists payments_enroll_idx on public.payments (enrollment_id);
create index if not exists payments_date_idx   on public.payments (paid_at);
create index if not exists groups_course_idx   on public.groups (course_id);
create index if not exists groups_teacher_idx  on public.groups (teacher_id);
create index if not exists schedules_group_idx on public.schedules (group_id, weekday);
create index if not exists sessions_group_idx  on public.sessions (group_id, session_date);
create index if not exists attendance_sess_idx on public.attendance (session_id);
create index if not exists leads_status_idx    on public.leads (status);

-- ---------------------------------------------------------------------
--  Vue : solde de chaque inscription (dû, payé, reste)
--  Mensuel : tarif × nombre de mois depuis l'inscription
--            (jusqu'à aujourd'hui, la fin du groupe ou la fin de l'inscription,
--             plafonné par la durée de la formation).
--  Total   : prix de la formation (ou prix convenu) − remise.
-- ---------------------------------------------------------------------
create or replace view public.v_enrollments
with (security_invoker = on) as
with base as (
  select
    e.*,
    s.full_name  as student_name,
    s.phone      as student_phone,
    g.name       as group_name,
    g.teacher_id as teacher_id,
    c.id         as course_id,
    c.name       as course_name,
    c.payment_mode,
    c.monthly_fee,
    c.full_price,
    c.installments,
    c.duration_months,
    least(current_date,
          coalesce(e.ended_at, current_date),
          coalesce(g.end_date, current_date)) as until_date
  from public.enrollments e
  join public.students s on s.id = e.student_id
  join public.groups   g on g.id = e.group_id
  join public.courses  c on c.id = g.course_id
),
calc as (
  select
    b.*,
    case when b.payment_mode = 'monthly' then
      least(
        greatest(1,
          ((extract(year  from b.until_date) - extract(year  from b.enrolled_at)) * 12
          + extract(month from b.until_date) - extract(month from b.enrolled_at) + 1)::int),
        coalesce(b.duration_months, 1000))
    else null end as months_due
  from base b
)
select
  c.*,
  greatest(0,
    case when c.payment_mode = 'monthly'
      then coalesce(c.agreed_price, c.monthly_fee) * c.months_due
      else coalesce(c.agreed_price, c.full_price)
    end - c.discount) as amount_due,
  coalesce(p.paid, 0) as amount_paid,
  greatest(0,
    case when c.payment_mode = 'monthly'
      then coalesce(c.agreed_price, c.monthly_fee) * c.months_due
      else coalesce(c.agreed_price, c.full_price)
    end - c.discount) - coalesce(p.paid, 0) as balance
from calc c
left join (
  select enrollment_id, sum(amount) as paid
  from public.payments group by enrollment_id
) p on p.enrollment_id = c.id;

-- ---------------------------------------------------------------------
--  Vue : solde par élève (pour la liste « impayés »)
-- ---------------------------------------------------------------------
create or replace view public.v_student_balances
with (security_invoker = on) as
select
  s.id, s.full_name, s.phone, s.status, s.level, s.created_at,
  coalesce(sum(v.amount_due)  filter (where v.status = 'active'), 0) as amount_due,
  coalesce(sum(v.amount_paid) filter (where v.status = 'active'), 0) as amount_paid,
  coalesce(sum(v.balance)     filter (where v.status = 'active'), 0) as balance,
  count(v.id) filter (where v.status = 'active') as active_enrollments
from public.students s
left join public.v_enrollments v on v.student_id = s.id
group by s.id;

-- ---------------------------------------------------------------------
--  Vue : gains des enseignants par mois et par groupe
--  = encaissements du groupe dans le mois × pourcentage de l'enseignant
-- ---------------------------------------------------------------------
create or replace view public.v_teacher_earnings
with (security_invoker = on) as
select
  t.id   as teacher_id,
  t.full_name as teacher_name,
  g.id   as group_id,
  g.name as group_name,
  to_char(p.paid_at, 'YYYY-MM') as period,
  sum(p.amount) as collected,
  t.share_percent,
  round(sum(p.amount) * t.share_percent / 100, 2) as earned
from public.payments p
join public.enrollments e on e.id = p.enrollment_id
join public.groups g      on g.id = e.group_id
join public.teachers t    on t.id = g.teacher_id
group by t.id, t.full_name, g.id, g.name, to_char(p.paid_at, 'YYYY-MM'), t.share_percent;

-- ---------------------------------------------------------------------
--  Statistiques du tableau de bord
-- ---------------------------------------------------------------------
create or replace function public.dashboard_stats()
returns json
language sql
stable
security invoker
set search_path = public
as $$
  select json_build_object(
    'active_students', (select count(*) from students where status = 'active'),
    'active_groups',   (select count(*) from groups where status = 'active'),
    'teachers',        (select count(*) from teachers where active),
    'income_month',    (select coalesce(sum(amount), 0) from payments
                        where date_trunc('month', paid_at) = date_trunc('month', current_date)),
    'income_today',    (select coalesce(sum(amount), 0) from payments where paid_at = current_date),
    'unpaid_total',    (select coalesce(sum(balance), 0) from v_enrollments
                        where status = 'active' and balance > 0),
    'unpaid_students', (select count(distinct student_id) from v_enrollments
                        where status = 'active' and balance > 0),
    'new_leads',       (select count(*) from leads where status = 'new'),
    'new_students_month', (select count(*) from students
                        where date_trunc('month', created_at) = date_trunc('month', now()))
  );
$$;

-- Encaissements des 6 derniers mois (graphique du tableau de bord)
create or replace function public.income_by_month(months int default 6)
returns table (period text, total numeric)
language sql
stable
security invoker
set search_path = public
as $$
  select to_char(m, 'YYYY-MM') as period,
         coalesce((select sum(amount) from payments
                   where date_trunc('month', paid_at) = m), 0) as total
  from generate_series(
         date_trunc('month', current_date) - make_interval(months => months - 1),
         date_trunc('month', current_date),
         interval '1 month') as m
  order by m;
$$;

-- ---------------------------------------------------------------------
--  Sécurité : seul un utilisateur connecté (vous) peut lire et écrire.
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['teachers','courses','rooms','groups','schedules',
                           'students','enrollments','payments','sessions',
                           'attendance','teacher_payouts','leads']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "btl_auth_all" on public.%I', t);
    execute format('create policy "btl_auth_all" on public.%I for all to authenticated using (true) with check (true)', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

revoke all on public.v_enrollments, public.v_student_balances, public.v_teacher_earnings from anon;
grant select on public.v_enrollments, public.v_student_balances, public.v_teacher_earnings to authenticated;

revoke execute on function public.dashboard_stats() from public, anon;
revoke execute on function public.income_by_month(int) from public, anon;
grant execute on function public.dashboard_stats() to authenticated;
grant execute on function public.income_by_month(int) to authenticated;
