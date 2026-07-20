# RealtorAI — Product Spec
### An AI assistant SaaS for Canadian real estate agents & brokerages

---

## 1. The Pitch

A subscription tool that gives individual realtors and small brokerages an AI-powered
back office: lead capture, CMA generation, listing copy, follow-up automation, and
client CRM — all in one dashboard. Positioned as "give yourself back 5-10 hours a week,"
which is the exact time-savings figure Canadian realtors already report from using AI tools.

**You are not the real estate dealer. You are the tool the dealer pays for.** This keeps
you fully clear of provincial licensing requirements (RECO, BCFSA, RECA, etc.) since you're
selling software, not trading in real estate.

---

## 2. Target Customer

- Solo agents and small teams (2-10 agents) in Atlantic Canada and Ontario first —
  smaller markets are underserved by expensive enterprise tools (kvCORE, Follow Up Boss)
- Flat-fee MLS brokerages (FSBO.ca, ComFree-style) who need to serve high listing volume
  with lean staff
- Newcomer-friendly brokerages that work with relocating families (a niche you understand firsthand)

---

## 3. MVP Feature Set (Phase 1 — build this first)

| Feature | What it does | Why it's MVP |
|---|---|---|
| **Lead inbox + AI chat widget** | Embeddable chat widget for agent websites; qualifies leads, captures contact info, hands off to agent | Highest perceived value, easiest to demo |
| **Listing description generator** | Input property details → polished MLS-ready description + social captions | Fast win, easy to build with Claude API |
| **Follow-up sequence automation** | Auto-drafted email/SMS sequences triggered by lead status changes | Directly matches the "hours saved" pitch |
| **Simple CRM** | Contacts, notes, status pipeline (New → Contacted → Showing → Offer → Closed) | Table stakes; keeps agents in one tool |
| **CMA draft generator** | Agent inputs comps manually or pulls from a connected data source → AI drafts a CMA summary | High value, but flag as "draft for your review," not a valuation service (avoid regulatory overreach) |

**Explicitly out of scope for MVP:** MLS integration (expensive, requires board-by-board
data agreements), e-signature/legal document generation, payment/escrow handling.

---

## 4. Phase 2 (post-traction)

- Realtor.ca / MLS data integration (per-board licensing — costly, do this once you have paying customers to justify it)
- Virtual staging (AI image editing on listing photos)
- Neighborhood report generator (schools, walkability, transit) — useful cross-sell to newcomer-focused agents
- Mobile PWA version (you already have this pattern down from Adan Runner/EMEM)
- Multi-agent brokerage accounts with admin roles

---

## 5. Tech Stack (all stuff you already know)

- **Frontend:** React + PWA, deployed on Netlify or Vercel (you've hit Netlify bandwidth
  limits before — budget for that or start on Vercel)
- **Backend/DB:** Supabase (Postgres + Auth + Edge Functions) — same as EMEM Co
- **AI:** Anthropic API (Claude) for chat widget, listing copy, CMA drafting, follow-up drafting
- **Payments:** Stripe subscriptions (monthly/annual tiers) — same pattern as EMEM Co
- **Comms:** Twilio (SMS) + Resend or Postmark (email) for the follow-up automation piece

You're reusing ~80% of the EMEM Co architecture. This is a strong reason to build this
next — the marginal build cost is low relative to what you'd charge.

---

## 6. Pricing (draft)

| Tier | Price (CAD/mo) | Includes |
|---|---|---|
| Solo Agent | $49 | Chat widget, CRM, listing generator, 1 user |
| Team | $149 | Everything above + follow-up automation, 5 users |
| Brokerage | $399+ | Everything + CMA drafts, admin roles, priority support |

Undercuts kvCORE (~$500+/mo) and Follow Up Boss (~$69-$1,000+/mo) significantly —
your price advantage as a solo builder with low overhead is real.

---

## 7. Legal/compliance guardrails to build in from day one

- Every AI-generated CMA or valuation output must be labeled "draft — for licensee
  review" — never presented as a formal appraisal
- Listing copy generator should include a checklist reminder for RECO/provincial
  advertising rules (brokerage name, registration number, no misleading value claims)
- Data handling: don't store client PII longer than needed; publish a plain privacy
  policy (PIPEDA-compliant) since you're processing Canadian consumer data
- Terms of service should be explicit: "this is a productivity tool for licensed
  professionals, not a real estate brokerage"

---

## 8. Go-to-market (as a Pakistan-based freelance builder)

- Cold outreach to solo agents/small brokerages in Atlantic Canada via LinkedIn and
  local Facebook realtor groups — offer a free 14-day trial
- Fiverr/Upwork isn't the right channel for SaaS (that's project-based); instead this
  is a product you market directly and support remotely
- Consider a narrow beachhead: newcomer-relocation-focused agents in NS/NB first,
  since you understand that client journey personally and can speak to it credibly
  in outreach
- Get 3-5 free pilot users before charging anyone — real feedback beats a polished
  feature list

---

## 9. Suggested build order

1. Landing page + waitlist (1-2 days)
2. Supabase schema: users, leads, properties, messages (2-3 days)
3. Chat widget + Claude API integration for lead qualification (1 week)
4. CRM pipeline view (3-4 days)
5. Listing description generator (2-3 days)
6. Stripe subscription billing (2-3 days)
7. Follow-up automation (email/SMS triggers) (1 week)
8. Pilot with 3-5 real agents, iterate

Realistic solo build time to a sellable MVP: **6-8 weeks** part-time, given your
existing Supabase/Stripe experience.
