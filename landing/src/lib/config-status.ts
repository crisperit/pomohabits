import { SUPABASE_URL, SUPABASE_KEY } from "astro:env/server";

/** Stable id the layout maps to its `config.{id}.message` / `.docsLabel`
 * dictionary keys -- this module computes WHICH configs are missing, not
 * the copy shown for them (that's locale-dependent, see src/i18n/{pl,en}.ts). */
export type ConfigId = "supabase";

export interface ConfigStatus {
  id: ConfigId;
  name: string;
  configured: boolean;
  docsUrl?: string;
}

export const configStatuses: ConfigStatus[] = [
  {
    id: "supabase",
    name: "Supabase",
    configured: Boolean(SUPABASE_URL && SUPABASE_KEY),
    docsUrl: "https://github.com/crisperit/pomohabits/blob/main/SETUP.md",
  },
];

export const missingConfigs = configStatuses.filter((s) => !s.configured);
