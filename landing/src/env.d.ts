declare namespace App {
  interface Locals {
    user: import("@supabase/supabase-js").User | null;
    supabase: import("@supabase/supabase-js").SupabaseClient | null;
  }
}

// Astro v6's Cloudflare adapter removed `Astro.locals.runtime.cf` (it now
// throws); `Astro.request.cf` is the replacement, and the workerd dev server
// does not always populate it, so every level here is optional. Typed
// minimally for the one field the dashboard needs. This file has no
// top-level import/export, so it is already global scope -- no `declare
// global` wrapper needed (and using one here is a no-op that leaves `cf`
// untyped, which is what caused the lint failure this replaced).
interface Request {
  cf?: {
    timezone?: string;
  };
}
