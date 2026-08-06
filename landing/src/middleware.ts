import { defineMiddleware } from "astro:middleware";
import { createClient } from "@/lib/supabase";
import { getLocale, localizePath } from "@/i18n/utils";

const PROTECTED_ROUTES = ["/dashboard", "/en/dashboard"];

export const onRequest = defineMiddleware(async (context, next) => {
  const supabase = createClient(context.request.headers, context.cookies);
  context.locals.supabase = supabase;

  if (supabase) {
    const {
      data: { user },
    } = await supabase.auth.getUser();
    context.locals.user = user ?? null;
  } else {
    context.locals.user = null;
  }

  if (PROTECTED_ROUTES.some((route) => context.url.pathname.startsWith(route))) {
    if (!context.locals.user) {
      const locale = getLocale(context.url);
      return context.redirect(localizePath(locale, "/auth/signin"));
    }
  }

  return next();
});
