# Production checklist before inviting the team

## Must do
- [ ] Apply `supabase/schema.sql` to the intended production Supabase project.
- [ ] Create the five unique Auth users and profile rows.
- [ ] Verify RLS using separate user sessions, including direct API attempts.
- [ ] Disable public sign-up after staff accounts are provisioned.
- [ ] Configure password reset and account recovery.
- [ ] Confirm timezone expectations (India Standard Time) for appointment entry and display.
- [ ] Add server-side validation for appointment collisions before relying on this for scheduling.
- [ ] Add an immutable audit log for every status/assignment change.
- [x] Add admin-only reassignment RPC and screen (v1.1 migration).
- [x] Add reschedule date/time prompt, next-action date, quotation/invoice/payment fields (v1.1).
- [ ] Add CSV/XLSX export and backups.
- [ ] Test mobile layout on actual employee devices.
- [ ] Add privacy notice, retention policy and employee access policy.

## Not yet included in this starter
- Atomic duplicate appointment prevention / school-level conflict check.
- Calendar sync and automated reminders.
- Route optimization, live traffic, Google Maps directions.
- WhatsApp/SMS/email notifications.
- Quotation and invoice file storage.
- Detailed activity timeline and admin reassignment UI.
- Advanced billing reconciliation and implementation checklist.

## Suggested next development sprint
1. Add database RPC for atomic appointment conflict checking across all telecallers.
2. Add `appointments` table so reschedules preserve history rather than overwriting one timestamp.
3. Add audit triggers and activity timeline.
4. Add daily sales agenda and route sequence planning using verified address coordinates.
5. Add invoice/payment fields and onboarding checklist.
