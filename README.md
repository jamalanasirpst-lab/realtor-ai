# RealtorAI — Deployment Guide

Everything you need to take this from files on disk to a live product.
Follow the sections in order — each one depends on the last.

---

## 0. What you have

```
app/                          → the product itself (static site, deploy to Netlify/Vercel)
  index.html                  → public landing page + waitlist
  login.html                  → magic-link sign in
  onboarding.html             → first-run setup (creates agency + agent)
  dashboard.html               → CRM pipeline
  listings.html                → AI listing generator
  followups.html               → follow-up sequence builder
  widget.html                  → chat widget install snippet + live preview
  billing.html                  → Stripe plan selection + billing portal
  shared/app-shell.css         → shared sidebar/topbar styling
  shared/auth.js               → Supabase client, session guard, nav rendering

supabase-schema.sql            → full database schema + RLS policies + triggers

supabase/functions/            → backend logic (Deno Edge Functions)
  lead-chat/                    → powers the chat widget (calls Claude)
  generate-listing/             → powers the listing generator (calls Claude)
  process-followups/            → sends due follow-up emails/SMS (runs on a schedule)
  waitlist-signup/               → landing page waitlist capture
  create-checkout-session/       → starts a Stripe subscription checkout
  customer-portal/                → opens Stripe's billing management portal
  stripe-webhook/                 → keeps subscription status in sync with Stripe

realtor-ai-assistant-spec.md   → the original product spec, for reference
```

---

## 1. Supabase project setup

1. Create a project at supabase.com.
2. In the SQL editor, run `supabase-schema.sql` in full.
3. Install the Supabase CLI (you already have it via Scoop) and link it:
   ```
   supabase login
   supabase link --project-ref YOUR-PROJECT-REF
   ```
4. Deploy every function:
   ```
   supabase functions deploy lead-chat
   supabase functions deploy generate-listing
   supabase functions deploy process-followups
   supabase functions deploy waitlist-signup
   supabase functions deploy create-checkout-session
   supabase functions deploy customer-portal
   supabase functions deploy stripe-webhook --no-verify-jwt
   ```
   (`--no-verify-jwt` on the webhook only — Stripe calls it directly, not a signed-in user.)

5. Set secrets:
   ```
   supabase secrets set ANTHROPIC_API_KEY=sk-ant-...
   supabase secrets set STRIPE_SECRET_KEY=sk_live_...
   supabase secrets set STRIPE_WEBHOOK_SIGNING_SECRET=whsec_...
   supabase secrets set RESEND_API_KEY=re_...
   supabase secrets set TWILIO_ACCOUNT_SID=AC...
   supabase secrets set TWILIO_AUTH_TOKEN=...
   supabase secrets set TWILIO_FROM_NUMBER=+1902...
   ```
   (Resend/Twilio are optional for launch — `process-followups` runs in a
   safe "dry run" log-only mode if those aren't set, so nothing breaks.)

6. Schedule `process-followups` to run every 15 minutes. In the SQL editor:
   ```sql
   select cron.schedule('process-followups', '*/15 * * * *',
     $$ select net.http_post(
          url := 'https://YOUR-PROJECT-REF.functions.supabase.co/process-followups',
          headers := '{"Authorization": "Bearer YOUR_SERVICE_ROLE_KEY"}'::jsonb
        ) $$);
   ```

---

## 2. Stripe setup

1. Create three subscription Products in the Stripe dashboard: **Solo** ($49
   CAD/mo), **Team** ($149 CAD/mo), **Brokerage** ($399 CAD/mo). Copy each
   Price ID (looks like `price_1Nxxxxx`).
2. Replace the placeholders with your real Price IDs in:
   - `app/billing.html` — three `data-price-id="price_..._placeholder"` attributes
   - `supabase/functions/stripe-webhook/index.ts` — the `PRICE_TO_PLAN` map
3. In Stripe → Developers → Webhooks, add an endpoint:
   `https://YOUR-PROJECT-REF.functions.supabase.co/stripe-webhook`
   Subscribe to: `checkout.session.completed`, `customer.subscription.updated`,
   `customer.subscription.deleted`, `invoice.payment_failed`.
   Copy the signing secret into `STRIPE_WEBHOOK_SIGNING_SECRET` above.
4. Turn on Stripe's Customer Portal (Settings → Billing → Customer portal) so
   `customer-portal` has something to open.

---

## 3. Wire the frontend to your real project

Fill in the placeholders in **`app/shared/auth.js`**:
```js
export const SUPABASE_URL = 'https://YOUR-PROJECT-REF.supabase.co';
export const SUPABASE_ANON_KEY = 'YOUR-ANON-KEY';
export const SUPABASE_FUNCTIONS_URL = 'https://YOUR-PROJECT-REF.functions.supabase.co';
```
Both values are in your Supabase project settings → API.

That's the only file with connection details — every page imports from it,
so this is the single place to update if you ever change projects.

---

## 4. Deploy the frontend

The `app/` folder is a static site — deploy it as-is to Netlify or Vercel
(you've done this before with EMEM Co and Adan Runner).

```
cd app
netlify deploy --prod
```
or drag-and-drop the `app/` folder into the Vercel/Netlify dashboard.

Set `app/index.html` as the site root — that's the public landing page.

---

## 5. End-to-end test checklist

Run through this once everything is deployed, using a real email you control:

- [ ] Visit the live landing page, submit the waitlist form — confirm a row
      appears in the `waitlist` table
- [ ] Click "Sign in", enter your email, confirm the magic link arrives and logs you in
- [ ] Complete onboarding — confirm rows appear in `agencies` and `agents`
- [ ] On the dashboard, add a lead manually, drag it between columns
- [ ] On Listings, generate a draft from rough notes — confirm it saves to `properties`
- [ ] On Follow-ups, create a sequence triggered on "new" — then add a new
      lead and confirm a `followup_events` row gets scheduled automatically
- [ ] On the Widget page, send a message in the live preview — confirm it
      replies and a row appears in `leads`/`conversations`/`messages`
- [ ] On Billing, choose a plan — confirm Stripe Checkout opens, complete a
      test payment (use Stripe test mode + card `4242 4242 4242 4242` first),
      and confirm `agencies.subscription_status` flips to `active`
- [ ] Click "Manage billing" — confirm the Stripe portal opens

Once all of those pass in Stripe **test mode**, switch your Stripe keys to
live mode and you're ready for real agents.

---

## 6. What's intentionally not built yet (Phase 2)

- Realtor.ca / MLS data integration (per-board licensing — worth doing once
  you have paying customers to justify the cost)
- Virtual staging / photo editing
- Neighborhood report generator
- Multi-user brokerage admin roles beyond the basic `role` field already in
  the `agents` table

These were flagged as Phase 2 in the original spec — the MVP above is
everything needed to onboard and bill your first real customers.
