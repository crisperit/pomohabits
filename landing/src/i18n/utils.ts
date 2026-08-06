import pl, { type Dictionary } from "./pl";
import en from "./en";

export type Locale = "pl" | "en";

const dictionaries: Record<Locale, Dictionary> = { pl, en };

export function getLocale(url: URL): Locale {
  const [, first] = url.pathname.split("/");
  return first === "en" ? "en" : "pl";
}

export function useTranslations(locale: Locale) {
  const dict = dictionaries[locale];
  return function t(key: keyof Dictionary): string {
    return dict[key];
  };
}

const pluralRulesByLocale: Record<Locale, Intl.PluralRules> = {
  pl: new Intl.PluralRules("pl-PL"),
  en: new Intl.PluralRules("en-US"),
};

/**
 * Selects the `{baseKey}.one` / `.few` / `.many` dictionary entry for `count`
 * (Intl.PluralRules' "other" category maps onto "many") and interpolates
 * `{count}`. `baseKey` must have all three forms defined in Dictionary --
 * see dash.sessions.count.* / dash.habits.completions.* for the pattern.
 */
export function pluralize(locale: Locale, baseKey: string, count: number): string {
  const category = pluralRulesByLocale[locale].select(count);
  const form = category === "other" ? "many" : category;
  const dict = dictionaries[locale] as unknown as Record<string, string>;
  const template = dict[`${baseKey}.${form}`] ?? dict[`${baseKey}.many`];
  return template.replace("{count}", String(count));
}

export function localizePath(locale: Locale, path: string): string {
  if (locale === "pl") return path;
  return path === "/" ? "/en" : `/en${path}`;
}

/**
 * Maps the current URL to its counterpart in the other locale for the
 * language switcher, preserving the path (minus any /en prefix) and search
 * params: /dashboard?range=7d <-> /en/dashboard?range=7d.
 */
export function alternateHref(locale: Locale, url: URL): string {
  const otherLocale: Locale = locale === "pl" ? "en" : "pl";
  const segments = url.pathname.split("/").filter(Boolean);
  if (segments[0] === "en") segments.shift();
  const basePath = segments.length ? `/${segments.join("/")}` : "/";
  return `${localizePath(otherLocale, basePath)}${url.search}`;
}
