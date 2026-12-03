-- =====================================================================
--  Born To Leave DZ — tables de l'agence (même projet Supabase que BTL)
--  À exécuter une fois : Supabase > SQL Editor > New query > Run.
--  Peut être relancé sans risque : rien n'est supprimé.
-- =====================================================================

create extension if not exists pgcrypto;

-- Clients de l'agence
create table if not exists public.ag_clients (
  id             uuid primary key default gen_random_uuid(),
  full_name      text not null,
  phone          text,
  email          text,
  birth_date     date,
  passport_no    text,
  city           text,
  education      text,
  source         text,
  btl_student_id uuid references public.students(id) on delete set null,
  notes          text,
  status         text not null default 'active' check (status in ('active','archived')),
  created_at     timestamptz not null default now()
);

-- Catalogue des prestations (modèles)
create table if not exists public.ag_services (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  kind         text not null default 'etudes'
               check (kind in ('etudes','immigration','visa','autre')),
  country      text,
  payment_mode text not null default 'installments'
               check (payment_mode in ('installments','stages')),
  price        numeric(12,2) not null default 0 check (price >= 0),
  installments int not null default 1 check (installments >= 1),
  description  text,
  active       boolean not null default true,
  created_at   timestamptz not null default now()
);

create table if not exists public.ag_service_stages (
  id         uuid primary key default gen_random_uuid(),
  service_id uuid not null references public.ag_services(id) on delete cascade,
  position   int not null default 0,
  name       text not null,
  amount     numeric(12,2) not null default 0 check (amount >= 0)
);

create table if not exists public.ag_service_documents (
  id         uuid primary key default gen_random_uuid(),
  service_id uuid not null references public.ag_services(id) on delete cascade,
  position   int not null default 0,
  name       text not null,
  required   boolean not null default true
);

-- Dossiers (un client peut avoir plusieurs dossiers)
create table if not exists public.ag_dossiers (
  id            uuid primary key default gen_random_uuid(),
  client_id     uuid not null references public.ag_clients(id) on delete cascade,
  service_id    uuid references public.ag_services(id) on delete set null,
  title         text not null,
  kind          text not null default 'etudes'
                check (kind in ('etudes','immigration','visa','autre')),
  country       text,
  payment_mode  text not null default 'installments'
                check (payment_mode in ('installments','stages')),
  price         numeric(12,2) not null default 0 check (price >= 0),
  installments  int not null default 1 check (installments >= 1),
  agreed_price  numeric(12,2) check (agreed_price is null or agreed_price >= 0),
  discount      numeric(12,2) not null default 0 check (discount >= 0),
  status        text not null default 'open'
                check (status in ('open','in_progress','accepted','visa_ok','refused','cancelled','done')),
  target_intake text,
  opened_at     date not null default current_date,
  closed_at     date,
  notes         text,
  created_at    timestamptz not null default now()
);

create table if not exists public.ag_dossier_stages (
  id         uuid primary key default gen_random_uuid(),
  dossier_id uuid not null references public.ag_dossiers(id) on delete cascade,
  position   int not null default 0,
  name       text not null,
  amount     numeric(12,2) not null default 0 check (amount >= 0),
  done       boolean not null default false,
  done_at    date
);

create table if not exists public.ag_dossier_documents (
  id          uuid primary key default gen_random_uuid(),
  dossier_id  uuid not null references public.ag_dossiers(id) on delete cascade,
  position    int not null default 0,
  name        text not null,
  required    boolean not null default true,
  received    boolean not null default false,
  received_at date,
  note        text
);

-- Rendez-vous et échéances
create table if not exists public.ag_appointments (
  id         uuid primary key default gen_random_uuid(),
  dossier_id uuid not null references public.ag_dossiers(id) on delete cascade,
  title      text not null,
  kind       text not null default 'autre'
             check (kind in ('rdv_visa','depot','entretien','test','deadline','autre')),
  starts_at  timestamptz not null,
  place      text,
  done       boolean not null default false,
  note       text,
  created_at timestamptz not null default now()
);

-- Paiements des clients (chaque paiement = un reçu numéroté)
create table if not exists public.ag_payments (
  id         uuid primary key default gen_random_uuid(),
  receipt_no bigint generated always as identity (start with 5001) unique,
  dossier_id uuid not null references public.ag_dossiers(id) on delete restrict,
  client_id  uuid not null references public.ag_clients(id) on delete restrict,
  stage_id   uuid references public.ag_dossier_stages(id) on delete set null,
  amount     numeric(12,2) not null check (amount > 0),
  paid_at    date not null default current_date,
  method     text not null default 'cash'
             check (method in ('cash','ccp','baridimob','virement','autre')),
  note       text,
  created_at timestamptz not null default now()
);

-- Prospects (Instagram, TikTok, WhatsApp…)
create table if not exists public.ag_leads (
  id              uuid primary key default gen_random_uuid(),
  full_name       text not null,
  phone           text,
  source          text not null default 'instagram'
                  check (source in ('instagram','tiktok','facebook','whatsapp','telephone','visite','site','autre')),
  destination     text,
  service_interest text,
  status          text not null default 'new'
                  check (status in ('new','contacted','meeting','client','lost')),
  follow_up_date  date,
  note            text,
  created_at      timestamptz not null default now()
);

create index if not exists ag_clients_name_idx   on public.ag_clients (lower(full_name));
create index if not exists ag_dossiers_client_idx on public.ag_dossiers (client_id);
create index if not exists ag_dossiers_status_idx on public.ag_dossiers (status);
create index if not exists ag_dstages_dossier_idx on public.ag_dossier_stages (dossier_id, position);
create index if not exists ag_ddocs_dossier_idx   on public.ag_dossier_documents (dossier_id, position);
create index if not exists ag_appt_dossier_idx    on public.ag_appointments (dossier_id);
create index if not exists ag_appt_date_idx       on public.ag_appointments (starts_at);
create index if not exists ag_payments_dossier_idx on public.ag_payments (dossier_id);
create index if not exists ag_payments_date_idx   on public.ag_payments (paid_at);
create index if not exists ag_sstages_service_idx on public.ag_service_stages (service_id, position);
create index if not exists ag_sdocs_service_idx   on public.ag_service_documents (service_id, position);
create index if not exists ag_leads_status_idx    on public.ag_leads (status);

-- ---------------------------------------------------------------------
--  Vue : situation de chaque dossier
--  total     : prix convenu, sinon prix de la prestation
--              (mode « par étape » : somme des montants des étapes) − remise
--  due_now   : mode « par étape » = étapes terminées ; sinon = total
-- ---------------------------------------------------------------------
create or replace view public.v_ag_dossiers
with (security_invoker = on) as
select
  d.*,
  c.full_name as client_name,
  c.phone     as client_phone,
  t.total,
  case when d.payment_mode = 'stages'
       then least(t.total, greatest(0, st.done_amount - d.discount))
       else t.total end as due_now,
  coalesce(p.paid, 0) as paid,
  t.total - coalesce(p.paid, 0) as balance,
  greatest(0, (case when d.payment_mode = 'stages'
       then least(t.total, greatest(0, st.done_amount - d.discount))
       else t.total end) - coalesce(p.paid, 0)) as balance_now,
  st.stages_total,
  st.stages_done,
  st.current_stage,
  dc.docs_total,
  dc.docs_received,
  dc.docs_missing,
  ap.next_appointment
from public.ag_dossiers d
join public.ag_clients c on c.id = d.client_id
cross join lateral (
  select count(*)::int as stages_total,
         count(*) filter (where s.done)::int as stages_done,
         coalesce(sum(s.amount), 0) as all_amount,
         coalesce(sum(s.amount) filter (where s.done), 0) as done_amount,
         (select s2.name from public.ag_dossier_stages s2
           where s2.dossier_id = d.id and not s2.done
           order by s2.position limit 1) as current_stage
  from public.ag_dossier_stages s where s.dossier_id = d.id
) st
cross join lateral (
  select greatest(0, coalesce(d.agreed_price,
           case when d.payment_mode = 'stages' then st.all_amount else d.price end)
         - d.discount) as total
) t
cross join lateral (
  select count(*)::int as docs_total,
         count(*) filter (where x.received)::int as docs_received,
         count(*) filter (where x.required and not x.received)::int as docs_missing
  from public.ag_dossier_documents x where x.dossier_id = d.id
) dc
left join lateral (
  select min(a.starts_at) as next_appointment
  from public.ag_appointments a
  where a.dossier_id = d.id and not a.done and a.starts_at >= now() - interval '1 day'
) ap on true
left join (
  select dossier_id, sum(amount) as paid from public.ag_payments group by dossier_id
) p on p.dossier_id = d.id;

-- Vue : clients avec leurs totaux
create or replace view public.v_ag_clients
with (security_invoker = on) as
select
  c.*,
  count(v.id)::int as dossiers,
  count(v.id) filter (where v.status not in ('done','cancelled','refused'))::int as open_dossiers,
  coalesce(sum(v.balance) filter (where v.status <> 'cancelled'), 0) as balance,
  string_agg(distinct v.country, ', ') as countries
from public.ag_clients c
left join public.v_ag_dossiers v on v.client_id = c.id
group by c.id;

-- Statistiques du tableau de bord
create or replace function public.ag_dashboard_stats()
returns json
language sql
stable
security invoker
set search_path = public
as $$
  select json_build_object(
    'open_dossiers', (select count(*) from ag_dossiers
                      where status not in ('done','cancelled','refused')),
    'visa_ok',       (select count(*) from ag_dossiers where status = 'visa_ok'),
    'clients',       (select count(*) from ag_clients where status = 'active'),
    'income_month',  (select coalesce(sum(amount), 0) from ag_payments
                      where date_trunc('month', paid_at) = date_trunc('month', current_date)),
    'income_today',  (select coalesce(sum(amount), 0) from ag_payments where paid_at = current_date),
    'unpaid_total',  (select coalesce(sum(balance), 0) from v_ag_dossiers
                      where status <> 'cancelled' and balance > 0),
    'unpaid_dossiers', (select count(*) from v_ag_dossiers
                      where status <> 'cancelled' and balance > 0),
    'docs_missing',  (select coalesce(sum(docs_missing), 0) from v_ag_dossiers
                      where status not in ('done','cancelled','refused')),
    'appointments_week', (select count(*) from ag_appointments
                      where not done and starts_at >= now()
                        and starts_at < now() + interval '7 days'),
    'new_leads',     (select count(*) from ag_leads where status = 'new'),
    'by_country',    (select coalesce(json_agg(x order by x.n desc), '[]'::json) from (
                        select coalesce(country, 'Autre') as country, count(*) as n
                        from ag_dossiers
                        where status not in ('done','cancelled','refused')
                        group by coalesce(country, 'Autre')) x)
  );
$$;

create or replace function public.ag_income_by_month(months int default 6)
returns table (period text, total numeric)
language sql
stable
security invoker
set search_path = public
as $$
  select to_char(m, 'YYYY-MM') as period,
         coalesce((select sum(amount) from ag_payments
                   where date_trunc('month', paid_at) = m), 0) as total
  from generate_series(
         date_trunc('month', current_date) - make_interval(months => months - 1),
         date_trunc('month', current_date),
         interval '1 month') as m
  order by m;
$$;

-- ---------------------------------------------------------------------
--  Prestations de départ (prix à 0 : à compléter dans l'application)
-- ---------------------------------------------------------------------
do $$
declare sid uuid;
begin
  if not exists (select 1 from public.ag_services) then
    insert into public.ag_services (name, kind, country, description)
    values ('Entrée express — Canada', 'immigration', 'Canada',
            'Accompagnement résidence permanente (Entrée express)')
    returning id into sid;
    insert into public.ag_service_stages (service_id, position, name) values
      (sid, 1, 'Évaluation de l''admissibilité'),
      (sid, 2, 'Préparation au test de langue (IELTS / TCF Canada)'),
      (sid, 3, 'Évaluation des diplômes (EDE)'),
      (sid, 4, 'Création du profil Entrée express'),
      (sid, 5, 'Invitation à présenter une demande'),
      (sid, 6, 'Demande de résidence permanente');
    insert into public.ag_service_documents (service_id, position, name) values
      (sid, 1, 'Passeport'),
      (sid, 2, 'Résultats IELTS ou TCF Canada'),
      (sid, 3, 'Évaluation des diplômes (EDE)'),
      (sid, 4, 'Diplômes et relevés de notes'),
      (sid, 5, 'Attestations de travail'),
      (sid, 6, 'Preuve de fonds'),
      (sid, 7, 'Certificats de police'),
      (sid, 8, 'Examen médical'),
      (sid, 9, 'Photos d''identité');

    insert into public.ag_services (name, kind, country, description)
    values ('Études en France (Campus France)', 'etudes', 'France',
            'Orientation, admission et visa études')
    returning id into sid;
    insert into public.ag_service_stages (service_id, position, name) values
      (sid, 1, 'Orientation'),
      (sid, 2, 'Candidature et admission'),
      (sid, 3, 'Entretien Campus France'),
      (sid, 4, 'Dossier de visa études'),
      (sid, 5, 'Rendez-vous visa'),
      (sid, 6, 'Suivi personnalisé');
    insert into public.ag_service_documents (service_id, position, name) values
      (sid, 1, 'Passeport'),
      (sid, 2, 'Baccalauréat et relevés de notes'),
      (sid, 3, 'Diplômes et relevés de notes'),
      (sid, 4, 'Test de langue (TCF / DELF)'),
      (sid, 5, 'CV'),
      (sid, 6, 'Lettre de motivation'),
      (sid, 7, 'Justificatif de ressources'),
      (sid, 8, 'Attestation d''hébergement'),
      (sid, 9, 'Assurance'),
      (sid, 10, 'Photos d''identité');

    insert into public.ag_services (name, kind, description)
    values ('Études à l''étranger', 'etudes',
            'Italie, Pologne, Belgique, Hongrie, Royaume-Uni, États-Unis…')
    returning id into sid;
    insert into public.ag_service_stages (service_id, position, name) values
      (sid, 1, 'Orientation'),
      (sid, 2, 'Candidature et admission'),
      (sid, 3, 'Dossier de visa études'),
      (sid, 4, 'Rendez-vous visa'),
      (sid, 5, 'Suivi personnalisé');
    insert into public.ag_service_documents (service_id, position, name) values
      (sid, 1, 'Passeport'),
      (sid, 2, 'Diplômes et relevés de notes'),
      (sid, 3, 'Test de langue'),
      (sid, 4, 'CV'),
      (sid, 5, 'Lettre de motivation'),
      (sid, 6, 'Justificatif de ressources'),
      (sid, 7, 'Photos d''identité');
  end if;
end $$;

-- ---------------------------------------------------------------------
--  Sécurité : seul un utilisateur connecté peut lire et écrire.
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['ag_clients','ag_services','ag_service_stages',
                           'ag_service_documents','ag_dossiers','ag_dossier_stages',
                           'ag_dossier_documents','ag_appointments','ag_payments','ag_leads']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "btl_auth_all" on public.%I', t);
    execute format('create policy "btl_auth_all" on public.%I for all to authenticated using (true) with check (true)', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

revoke all on public.v_ag_dossiers, public.v_ag_clients from anon;
grant select on public.v_ag_dossiers, public.v_ag_clients to authenticated;

revoke execute on function public.ag_dashboard_stats() from public, anon;
revoke execute on function public.ag_income_by_month(int) from public, anon;
grant execute on function public.ag_dashboard_stats() to authenticated;
grant execute on function public.ag_income_by_month(int) to authenticated;

notify pgrst, 'reload schema';
