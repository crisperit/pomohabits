# Pomohabits landing and dashboard

The Pomohabits marketing site plus a signed-in, read-only dashboard (habits, focus-session history, and stats) for users of the Flutter app. Astro SSR on Cloudflare Workers, with React islands for interactive pieces and Supabase for auth.

## Tech stack

- [Astro](https://astro.build/) v6, server-rendered (`output: "server"`)
- [React](https://react.dev/) v19 islands
- [TypeScript](https://www.typescriptlang.org/) v5
- [Tailwind CSS](https://tailwindcss.com/) v4
- [Supabase](https://supabase.com/) SSR auth (`@supabase/ssr`)
- [Cloudflare Workers](https://workers.cloudflare.com/) via the `@astrojs/cloudflare` adapter

## Prerequisites

- Node.js as pinned in `.nvmrc` (24.15.0)
- npm

## Setup

1. Install dependencies:

   ```bash
   npm install
   ```

2. Create a `.env` file with the Supabase credentials for the shared backend:

   ```bash
   cp .env.example .env
   ```

   Fill in `SUPABASE_URL` and `SUPABASE_KEY`. These are declared via Astro's `astro:env` schema as server-only secrets (see `astro.config.mjs`) and are never exposed to the client.

3. Run the dev server:

   ```bash
   npm run dev
   ```

## Scripts

- `npm run dev` - start the dev server (Cloudflare workerd runtime)
- `npm run build` - build for production
- `npm run lint` - run ESLint
- `npm run test:e2e` - run the Playwright e2e suite

## Environment variables

| Variable | Description |
| --- | --- |
| `SUPABASE_URL` | Supabase project URL, shared with the Flutter client's backend |
| `SUPABASE_KEY` | Supabase publishable/anon key |

When running the e2e suite, Playwright's `webServer` config (`playwright.config.ts`) also sets `CLOUDFLARE_INCLUDE_PROCESS_ENV=true`. Without it, `@astrojs/cloudflare`'s dev server runs in workerd and `process.env` never reaches `astro:env/server`, so `SUPABASE_URL`/`SUPABASE_KEY` would be invisible to the app during local e2e runs.

The e2e suite also has a sign-in spec (`e2e/auth-signin.spec.ts`) that needs `E2E_EMAIL` and `E2E_PASSWORD` for a real test account. These are only configured as CI secrets, not for local runs.

## Database

Schema and RPCs live in `supabase/migrations/` (`YYYYMMDDHHmmss_short_description.sql` naming). This is the schema source of truth for both this app and the Flutter client, which reads and writes through the migrations' PostgREST RPCs.

## Locales

Polish is the default locale, served unprefixed. English pages live under `/en/`, mirroring the default routes (see `astro.config.mjs`'s `i18n` config and `src/i18n/`).

## Deployment

The project targets Cloudflare Workers (see `wrangler.jsonc`), but a deploy procedure is not yet defined in this repo's CI.
