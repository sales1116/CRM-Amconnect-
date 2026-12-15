-- AMCONNECT CRM database schema
-- Run this entire script in Supabase Dashboard > SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null check (role in ('admin','telecaller','sales')),
  sales_code text unique check (sales_code in ('sales2','sales3') or sales_code is null),
  created_at timestamptz not null default now()
);

create table if not exists public.leads (
  id uuid primary key default gen_random_uuid(),
  school_name text not null,
  school_name_normalized text generated always as (lower(regexp_replace(trim(school_name), '\s+', ' ', 'g'))) stored,
  contact_name text,
  contact_phone text not null,
  category text not null check (category in ('ERP','Uniform','Smartboards')),
  school_location text not null,
  conversation text,
  mode text not null check (mode in ('Online','Offline')),
  appointment_at timestamptz,
  status text not null default 'Appointment booked'
    check (status in ('Appointment booked','Assigned','Accepted by Sales','Demo pending','Demo completed','Rescheduled','Cancelled')),
  sales_stage text not null default 'Appointment received'
    check (sales_stage in ('Appointment received','Demo completed','Interested','Quotation sent','Follow-up','Commercial confirmation','Onboarding','Implementation coordination','Invoice raised','Payment pending','Payment received','Live','Lost','Not interested','On hold')),
  assigned_sales_code text not null check (assigned_sales_code in ('sales2','sales3')),
  created_by uuid not null references public.profiles(id),
  next_action_at timestamptz,
  quotation_amount numeric(12,2),
  invoice_number text,
  invoice_amount numeric(12,2),
  amount_paid numeric(12,2) not null default 0,
  implementation_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint mode_assignment_match check (
    (mode='Online' and assigned_sales_code='sales2') or
    (mode='Offline' and assigned_sales_code='sales3')
  )
);

create table if not exists public.activities (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references public.leads(id) on delete cascade,
  actor_id uuid not null references public.profiles(id),
  activity_type text not null,
  old_value jsonb,
  new_value jsonb,
  notes text,
  created_at timestamptz not null default now()
);

create index if not exists leads_created_by_idx on public.leads(created_by);
create index if not exists leads_assigned_sales_idx on public.leads(assigned_sales_code);
create index if not exists leads_appointment_idx on public.leads(appointment_at);
create index if not exists leads_school_norm_idx on public.leads(school_name_normalized);
create index if not exists activities_lead_idx on public.activities(lead_id, created_at desc);

create or replace function public.current_role()
returns text language sql stable security definer set search_path=public
as $$ select role from public.profiles where id=auth.uid() $$;

create or replace function public.current_sales_code()
returns text language sql stable security definer set search_path=public
as $$ select sales_code from public.profiles where id=auth.uid() $$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at=now(); return new; end $$;
drop trigger if exists leads_touch_updated_at on public.leads;
create trigger leads_touch_updated_at before update on public.leads
for each row execute function public.touch_updated_at();

alter table public.profiles enable row level security;
alter table public.leads enable row level security;
alter table public.activities enable row level security;

-- Profiles: users can read their own profile; admins can read all.
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
using (id=auth.uid() or public.current_role()='admin');
drop policy if exists profiles_admin_write on public.profiles;
create policy profiles_admin_write on public.profiles for all to authenticated
using (public.current_role()='admin') with check (public.current_role()='admin');

-- Leads: telecallers see only records they created; sales see only their assigned queue; admin sees all.
drop policy if exists leads_select on public.leads;
create policy leads_select on public.leads for select to authenticated
using (
  public.current_role()='admin'
  or (public.current_role()='telecaller' and created_by=auth.uid())
  or (public.current_role()='sales' and assigned_sales_code=public.current_sales_code())
);
drop policy if exists leads_insert on public.leads;
create policy leads_insert on public.leads for insert to authenticated
with check (
  public.current_role()='telecaller'
  and created_by=auth.uid()
  and ((mode='Online' and assigned_sales_code='sales2') or (mode='Offline' and assigned_sales_code='sales3'))
);
drop policy if exists leads_update on public.leads;
create policy leads_update on public.leads for update to authenticated
using (
  public.current_role()='admin'
  or (public.current_role()='telecaller' and created_by=auth.uid())
  or (public.current_role()='sales' and assigned_sales_code=public.current_sales_code())
)
with check (
  public.current_role()='admin'
  or (public.current_role()='telecaller' and created_by=auth.uid())
  or (public.current_role()='sales' and assigned_sales_code=public.current_sales_code())
);
drop policy if exists leads_delete on public.leads;
create policy leads_delete on public.leads for delete to authenticated
using (public.current_role()='admin');


-- Telecallers may update their own contact/appointment notes, but cannot change
-- ownership or the sales-owned pipeline. Admins retain full control.
create or replace function public.protect_lead_fields()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
  if public.current_role()='telecaller' then
    if new.created_by <> old.created_by
       or new.assigned_sales_code <> old.assigned_sales_code
       or new.mode <> old.mode
       or new.appointment_at is distinct from old.appointment_at
       or new.status <> old.status
       or new.sales_stage <> old.sales_stage then
      raise exception 'Telecallers cannot change appointment ownership, appointment status, or sales pipeline fields';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists leads_protect_fields on public.leads;
create trigger leads_protect_fields before update on public.leads
for each row execute function public.protect_lead_fields();

-- Activities follow the visibility of their parent lead.
drop policy if exists activities_select on public.activities;
create policy activities_select on public.activities for select to authenticated
using (exists(select 1 from public.leads l where l.id=lead_id));
drop policy if exists activities_insert on public.activities;
create policy activities_insert on public.activities for insert to authenticated
with check (actor_id=auth.uid() and exists(select 1 from public.leads l where l.id=lead_id));

-- SECURITY NOTE: Do not expose the service_role key in the browser.
-- Create auth users in Supabase first, then insert their matching profiles as admin
-- using SQL Editor. Replace the UUIDs and names with the real auth user IDs.
