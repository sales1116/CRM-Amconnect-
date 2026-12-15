-- AmConnect CRM v1.1 migration
-- Run AFTER supabase/schema.sql. This adds appointment history, duplicate prevention,
-- lead audit history, admin reassignment, and billing/implementation fields.

create table if not exists public.appointments (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references public.leads(id) on delete cascade,
  school_name text not null,
  school_name_normalized text generated always as
    (lower(regexp_replace(trim(school_name), '\s+', ' ', 'g'))) stored,
  appointment_date date not null,
  appointment_at timestamptz not null,
  mode text not null check (mode in ('Online','Offline')),
  assigned_sales_code text not null check (assigned_sales_code in ('sales2','sales3')),
  status text not null default 'Appointment booked'
    check (status in ('Appointment booked','Accepted by Sales','Demo pending','Demo completed','Rescheduled','Cancelled')),
  created_by uuid not null references public.profiles(id),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists appointments_date_idx on public.appointments(appointment_date, appointment_at);
create index if not exists appointments_lead_idx on public.appointments(lead_id);
create index if not exists appointments_sales_idx on public.appointments(assigned_sales_code, appointment_at);

alter table public.appointments enable row level security;

drop policy if exists appointments_select on public.appointments;
create policy appointments_select on public.appointments for select to authenticated
using (
  public.current_role()='admin'
  or exists (
    select 1 from public.leads l where l.id=lead_id and (
      (public.current_role()='telecaller' and l.created_by=auth.uid())
      or (public.current_role()='sales' and l.assigned_sales_code=public.current_sales_code())
    )
  )
);

drop policy if exists appointments_insert on public.appointments;
create policy appointments_insert on public.appointments for insert to authenticated
with check (
  created_by=auth.uid()
  and exists(select 1 from public.leads l where l.id=lead_id)
);

drop policy if exists appointments_update on public.appointments;
create policy appointments_update on public.appointments for update to authenticated
using (
  public.current_role()='admin'
  or exists(select 1 from public.leads l where l.id=lead_id and
    ((public.current_role()='telecaller' and l.created_by=auth.uid())
     or (public.current_role()='sales' and l.assigned_sales_code=public.current_sales_code())))
with check (
  public.current_role()='admin'
  or exists(select 1 from public.leads l where l.id=lead_id and
    ((public.current_role()='telecaller' and l.created_by=auth.uid())
     or (public.current_role()='sales' and l.assigned_sales_code=public.current_sales_code())))
);

-- Atomic school/day conflict guard. It prevents two active appointments for the same
-- normalized school on the same calendar day, even when two telecallers submit together.
create or replace function public.prevent_duplicate_school_day()
returns trigger language plpgsql security definer set search_path=public
as $$
declare
  normalized_name text;
  appointment_day date;
begin
  if new.appointment_at is null or new.status='Cancelled' then
    return new;
  end if;
  normalized_name := lower(regexp_replace(trim(new.school_name), '\s+', ' ', 'g'));
  appointment_day := (new.appointment_at at time zone 'Asia/Kolkata')::date;
  perform pg_advisory_xact_lock(hashtext(normalized_name), hashtext(appointment_day::text));
  if exists (
    select 1 from public.leads l
    where l.id <> coalesce(new.id, gen_random_uuid())
      and lower(regexp_replace(trim(l.school_name), '\s+', ' ', 'g'))=normalized_name
      and l.appointment_at is not null
      and (l.appointment_at at time zone 'Asia/Kolkata')::date=appointment_day
      and l.status <> 'Cancelled'
  ) then
    raise exception 'This school already has an active appointment on this date. Open the existing lead and reschedule it instead.';
  end if;
  return new;
end $$;

drop trigger if exists leads_duplicate_school_day on public.leads;
create trigger leads_duplicate_school_day
before insert or update of school_name, appointment_at, status on public.leads
for each row execute function public.prevent_duplicate_school_day();

-- Keep an appointment history row on initial lead creation and whenever an appointment changes.
create or replace function public.sync_appointment_history()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
  if tg_op='INSERT' then
    if new.appointment_at is not null and new.status <> 'Cancelled' then
      insert into public.appointments(lead_id,school_name,appointment_date,appointment_at,mode,assigned_sales_code,status,created_by,notes)
      values(new.id,new.school_name,(new.appointment_at at time zone 'Asia/Kolkata')::date,new.appointment_at,new.mode,new.assigned_sales_code,new.status,new.created_by,'Initial appointment');
    end if;
  elsif tg_op='UPDATE' then
    if old.appointment_at is distinct from new.appointment_at
       or old.mode is distinct from new.mode
       or old.assigned_sales_code is distinct from new.assigned_sales_code then
      update public.appointments set status='Rescheduled', updated_at=now()
      where lead_id=new.id and status not in ('Cancelled','Rescheduled');
      if new.appointment_at is not null and new.status <> 'Cancelled' then
        insert into public.appointments(lead_id,school_name,appointment_date,appointment_at,mode,assigned_sales_code,status,created_by,notes)
        values(new.id,new.school_name,(new.appointment_at at time zone 'Asia/Kolkata')::date,new.appointment_at,new.mode,new.assigned_sales_code,new.status,coalesce(auth.uid(),new.created_by),'Rescheduled / reassigned appointment');
      end if;
    elsif old.status is distinct from new.status then
      update public.appointments set status=new.status, updated_at=now()
      where lead_id=new.id and status not in ('Cancelled','Rescheduled')
        and appointment_at=new.appointment_at;
      if new.status='Cancelled' then
        update public.appointments set status='Cancelled',updated_at=now()
        where lead_id=new.id and status not in ('Cancelled','Rescheduled');
      end if;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists leads_sync_appointment_history on public.leads;
create trigger leads_sync_appointment_history
after insert or update of appointment_at, mode, assigned_sales_code, status on public.leads
for each row execute function public.sync_appointment_history();

-- Append-only audit trail for lead field changes.
-- Preserve delete events in the audit log even after the parent lead is removed.
alter table public.activities alter column lead_id drop not null;
alter table public.activities drop constraint if exists activities_lead_id_fkey;
alter table public.activities add constraint activities_lead_id_fkey
  foreign key (lead_id) references public.leads(id) on delete set null;

create or replace function public.audit_lead_changes()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
  if tg_op='INSERT' then
    insert into public.activities(lead_id,actor_id,activity_type,new_value,notes)
    values(new.id,coalesce(auth.uid(),new.created_by),'lead_created',to_jsonb(new),'Lead created');
    return new;
  elsif tg_op='UPDATE' then
    insert into public.activities(lead_id,actor_id,activity_type,old_value,new_value,notes)
    values(new.id,coalesce(auth.uid(),new.created_by),'lead_updated',to_jsonb(old),to_jsonb(new),'Lead updated');
    return new;
  elsif tg_op='DELETE' then
    insert into public.activities(lead_id,actor_id,activity_type,old_value,notes)
    values(null,coalesce(auth.uid(),old.created_by),'lead_deleted',to_jsonb(old),'Lead deleted; original lead ID is in old_value');
    return old;
  end if;
  return null;
end $$;

drop trigger if exists leads_audit_changes on public.leads;
create trigger leads_audit_changes
after insert or update or delete on public.leads
for each row execute function public.audit_lead_changes();

-- Admin-only reassignment RPC. It also preserves a record in the audit table.
create or replace function public.admin_reassign_lead(p_lead_id uuid, p_sales_code text)
returns void language plpgsql security definer set search_path=public
as $$
declare old_row public.leads%rowtype;
begin
  if public.current_role() <> 'admin' then
    raise exception 'Only administrators can reassign leads';
  end if;
  if p_sales_code not in ('sales2','sales3') then
    raise exception 'Invalid sales assignment';
  end if;
  select * into old_row from public.leads where id=p_lead_id for update;
  if not found then raise exception 'Lead not found'; end if;
  update public.leads set assigned_sales_code=p_sales_code,
    mode=case when p_sales_code='sales2' then 'Online' else 'Offline' end
  where id=p_lead_id;
end $$;

grant execute on function public.admin_reassign_lead(uuid,text) to authenticated;

-- Add practical billing and implementation metadata.
alter table public.leads
  add column if not exists quotation_sent_at timestamptz,
  add column if not exists invoice_date date,
  add column if not exists payment_due_date date,
  add column if not exists payment_received_at timestamptz,
  add column if not exists implementation_owner text,
  add column if not exists onboarding_checklist jsonb not null default '{}'::jsonb,
  add column if not exists last_contacted_at timestamptz;

-- Sales users may update sales-owned fields, but telecallers cannot.
-- Existing RLS remains the row-level access boundary.

-- Strengthen ownership protection for all non-admin users.
create or replace function public.protect_lead_fields_v11()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
  if public.current_role() <> 'admin' then
    if new.created_by is distinct from old.created_by
       or new.assigned_sales_code is distinct from old.assigned_sales_code then
      raise exception 'Only administrators can change lead ownership or assignment';
    end if;
  end if;
  if public.current_role()='telecaller' then
    if new.mode is distinct from old.mode
       or new.appointment_at is distinct from old.appointment_at
       or new.status is distinct from old.status
       or new.sales_stage is distinct from old.sales_stage then
      raise exception 'Telecallers cannot change appointment status or sales pipeline fields';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists leads_protect_fields_v11 on public.leads;
create trigger leads_protect_fields_v11 before update on public.leads
for each row execute function public.protect_lead_fields_v11();
