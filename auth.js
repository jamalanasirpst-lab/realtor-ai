// ============================================================
// RealtorAI — shared/auth.js
// ------------------------------------------------------------
// Imported as an ES module by every internal page:
//   <script type="module">
//     import { requireAuth, renderNav, loadAgency, showTrialBanner, signOut }
//       from './shared/auth.js';
//   </script>
//
// Centralizes: Supabase client creation, session guarding,
// sidebar rendering, trial-status banner, and sign-out.
// ============================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// ---- Your live Supabase project ----
export const SUPABASE_URL = 'https://ieotxbfhxtgqezxstnkc.supabase.co';
export const SUPABASE_ANON_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imllb3R4YmZoeHRncWV6eHN0bmtjIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM3MDM5ODUsImV4cCI6MjA5OTI3OTk4NX0.1gXysAZKERWTqNP2PYAnynBMOo2iIafHip2VEQKK8dA';
export const SUPABASE_FUNCTIONS_URL = 'https://ieotxbfhxtgqezxstnkc.functions.supabase.co';

export const supabase = createClient(SUPABASE_URL, SUPABASE_ANON_KEY);

const NAV_ITEMS = [
  { key: 'dashboard', href: 'dashboard.html', label: 'Pipeline' },
  { key: 'listings', href: 'listings.html', label: 'Listings' },
  { key: 'followups', href: 'followups.html', label: 'Follow-ups' },
  { key: 'widget', href: 'widget.html', label: 'Chat widget' },
  { key: 'billing', href: 'billing.html', label: 'Billing' },
];

/**
 * Redirects to login.html if there's no active session.
 * Call this at the top of every protected page.
 * Returns the session + agent row (joined) on success.
 */
export async function requireAuth() {
  const { data: { session } } = await supabase.auth.getSession();
  if (!session) {
    window.location.href = 'login.html';
    return null;
  }

  const { data: agent, error } = await supabase
    .from('agents')
    .select('*, agencies(*)')
    .eq('id', session.user.id)
    .single();

  if (error || !agent) {
    // Signed in, but hasn't finished setting up their agency/profile yet.
    window.location.href = 'onboarding.html';
    return null;
  }

  return { session, agent, agency: agent.agencies };
}

/**
 * Lighter check for onboarding.html: just needs a session, not a full
 * agent/agency profile (since that's what onboarding creates).
 */
export async function requireSession() {
  const { data: { session } } = await supabase.auth.getSession();
  if (!session) {
    window.location.href = 'login.html';
    return null;
  }
  return session;
}

export async function signOut() {
  await supabase.auth.signOut();
  window.location.href = 'login.html';
}

/**
 * Renders the sidebar into #app-nav and highlights the active page.
 */
export function renderNav(activeKey, agent, agency) {
  const nav = document.getElementById('app-nav');
  if (!nav) return;

  nav.innerHTML = `
    <div class="nav-logo">Realtor<span>AI</span></div>
    <div class="nav-links">
      ${NAV_ITEMS.map(item => `
        <a class="nav-link ${item.key === activeKey ? 'active' : ''}" href="${item.href}">
          ${item.label}
        </a>
      `).join('')}
    </div>
    <div class="nav-footer">
      <div class="agency-name">${agency?.name ?? ''}</div>
      <div class="plan-badge">${agency?.plan ?? 'solo'} · ${agency?.subscription_status ?? ''}</div><br>
      <span style="opacity:0.8;">${agent?.full_name ?? ''}</span><br>
      <button class="nav-signout" id="nav-signout-btn">Sign out</button>
      <div style="margin-top:12px;font-size:10.5px;opacity:0.45;">Developed and designed by Jamal Abdul Nasir</div>
    </div>
  `;

  document.getElementById('nav-signout-btn')?.addEventListener('click', signOut);
}

/**
 * Shows a top banner with days left in trial, or a past-due warning,
 * linking to billing.html.
 */
export function showTrialBanner(agency) {
  const banner = document.getElementById('trial-banner');
  if (!banner || !agency) return;

  if (agency.subscription_status === 'trialing' && agency.trial_ends_at) {
    const daysLeft = Math.max(
      0,
      Math.ceil((new Date(agency.trial_ends_at) - new Date()) / (1000 * 60 * 60 * 24)),
    );
    banner.innerHTML = `${daysLeft} day${daysLeft === 1 ? '' : 's'} left in your trial — <a href="billing.html">choose a plan</a>`;
    banner.classList.add('visible');
  } else if (agency.subscription_status === 'past_due') {
    banner.innerHTML = `Your last payment failed — <a href="billing.html">update billing</a> to avoid losing access.`;
    banner.style.background = 'var(--danger)';
    banner.classList.add('visible');
  }
}
