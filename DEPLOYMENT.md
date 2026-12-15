# Deployment guide — lowest-cost practical route

## Recommended first deployment
Use Supabase for authentication/database and Vercel for the Next.js frontend. Both offer entry-level/free tiers, subject to their current quotas, terms and project activity limits. A custom domain can be connected later.

## A. Supabase setup
1. Create a project at https://supabase.com.
2. Choose a strong database password and store it securely.
3. Open SQL Editor → New query → paste and run `supabase/schema.sql`.
4. Open Project Settings → API. Copy:
   - Project URL
   - anon / publishable public key
5. Open Authentication → Providers → Email. Enable email/password. For an internal team app, consider disabling public signups after the five accounts are created.
6. Authentication → Users → Add user. Create the five unique email/password accounts:
   - Admin
   - Telecaller 1
   - Telecaller 2
   - Sales 2
   - Sales 3
7. Copy each user's UUID from Authentication → Users.
8. Replace the five placeholder UUIDs in `supabase/seed_profiles_template.sql`; run it in SQL Editor.
9. Test with each account in a separate private/incognito browser session. Verify telecaller 1 cannot read telecaller 2 leads, Sales 2 cannot read Sales 3 leads, and admin can read all leads.

## B. Run locally
1. Install Node.js 20 LTS from https://nodejs.org.
2. Extract the project ZIP.
3. Copy `.env.example` to `.env.local`.
4. Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
5. Run `npm install`, then `npm run dev`.
6. Open `http://localhost:3000`.

## C. Deploy to Vercel
1. Push this project to a private GitHub repository.
2. Sign in at https://vercel.com and import the repository.
3. Framework preset: Next.js.
4. Add environment variables in Vercel Project → Settings → Environment Variables:
   - `NEXT_PUBLIC_SUPABASE_URL`
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY`
5. Deploy. Test the generated Vercel URL.
6. In Supabase Authentication → URL Configuration, set the Site URL to your Vercel production URL and add the production URL to allowed redirect URLs.
7. Connect your domain in Vercel when ready. Update DNS records at your domain registrar/DNS provider exactly as Vercel instructs.

## D. Team onboarding
- Give each employee their own login. Do not share credentials.
- Use unique, strong passwords and enable MFA where practical.
- Remove/deactivate access immediately when a team member leaves.
- Admin account should be held by management only.
- Keep a separate secure record of account recovery details.

## Costs
Supabase and Vercel have free/entry tiers, but quotas and pricing can change. Check the current pricing pages before production use:
- https://supabase.com/pricing
- https://vercel.com/pricing
Domain registration and optional Maps/WhatsApp APIs may cost extra. Google Maps Platform can require billing even where usage has free monthly allowances.

## Domain note
Your remembered corrected domain was `amconnectbusinesssolution.in` (singular “solution”). Confirm that you still control it before changing DNS. Do not change existing website DNS records until you know what currently uses them.


## Version 1.1 database upgrade
If you already ran `schema.sql`, open Supabase SQL Editor and run `supabase/v1_1_migration.sql` once.
Do not rerun the base schema as a substitute for this migration. Back up the project before applying production migrations.
After migration, sign in as each role and verify:
- A second active appointment for the same normalized school on the same India calendar date is rejected.
- Rescheduling records the old appointment as Rescheduled and creates a new appointment history row.
- Sales 2 and Sales 3 only see their own assigned leads.
- Telecallers cannot change sales-owned appointment status or sales pipeline.
- Only admin can reassign leads.
