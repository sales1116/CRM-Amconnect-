# AmConnect CRM — starter application

A mobile-friendly Next.js + Supabase starter for AmConnect's school lead workflow.

## Included
- Email/password sign-in
- Five-role starter model: admin, two telecallers, Sales 2, Sales 3
- Telecaller lead capture for ERP, Uniform, Smartboards
- Online → Sales 2 and Offline → Sales 3 assignment
- Role-scoped lead reads enforced with Supabase Row Level Security (RLS)
- Sales pipeline stage updates and appointment status updates
- Search, basic dashboard counters, admin deletion
- SQL schema and profile setup template

## Important scope / production hardening
This is a working starter scaffold, not a fully finished production CRM.
Before live use, complete the items in `DEPLOYMENT.md` and `PRODUCTION_CHECKLIST.md`.
The current UI's duplicate-appointment warning and route optimization are not yet implemented. The schema has the normalized school name and appointment fields needed for those next features. The first release should not be represented as having route optimization, WhatsApp alerts, file uploads, or full audit history until those modules are added and tested.

## Local setup
1. Install Node.js 20 LTS.
2. Create a Supabase project.
3. In Supabase SQL Editor, run `supabase/schema.sql`.
4. Create five users in Supabase Authentication > Users (email/password).
5. Copy each auth user UUID into `supabase/seed_profiles_template.sql`, replace placeholder UUIDs, and run it.
6. Copy `.env.example` to `.env.local` and fill in the Supabase Project URL and anon/publishable key.
7. Run:
   ```bash
   npm install
   npm run dev
   ```
8. Open http://localhost:3000.

## Role model
- `admin`: all leads and profile administration
- `telecaller`: only leads created by that telecaller
- `sales` + `sales_code=sales2`: online assigned leads
- `sales` + `sales_code=sales3`: offline assigned leads

RLS is enforced in PostgreSQL. UI filtering is not the security boundary.

## Do not
- Put the Supabase `service_role` secret in `.env.local` variables prefixed with `NEXT_PUBLIC_`.
- Share one login across employees.
- turn off RLS.
- use real student/child records in the lead CRM unless there is a documented need and appropriate privacy controls.


## Version 1.1 additions
- `supabase/v1_1_migration.sql`: appointment history, atomic duplicate school/day prevention, lead audit trail, admin-only reassignment RPC, billing/implementation metadata.
- Daily appointment agenda and appointment history view.
- Route suggestion link to Google Maps, ordered by appointment time (not live traffic optimized).
- Admin reassignment screen and recent audit view.
- Editable invoice/quotation/payment fields and next-action date.
- Sales rescheduling prompts for a new date and time.
