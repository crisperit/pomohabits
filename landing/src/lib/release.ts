interface LatestRelease {
  tag: string;
  zipUrl: string;
}

const REPO = "crisperit/pomohabits";
const FALLBACK_TAG = "v0.3.0";

function zipUrlFor(tag: string): string {
  return `https://github.com/${REPO}/releases/download/${tag}/pomohabits-linux-${tag}.zip`;
}

// Module-level memo, not a build-time constant: the site runs `output:
// "server"` on Cloudflare Workers because Nav needs Astro.locals.user, so
// there is no build step whose output this could be baked into. Fetching at
// module-evaluation time is also out: Workers throws on I/O outside a request
// handler. So the fetch happens inside getLatestRelease(), at request time,
// and this cache just keeps a warm isolate from hitting GitHub more than once.
let cached: LatestRelease | null = null;

export async function getLatestRelease(): Promise<LatestRelease> {
  if (cached) return cached;

  try {
    const res = await fetch(`https://api.github.com/repos/${REPO}/releases/latest`, {
      headers: { "User-Agent": "pomohabits-landing" },
    });
    if (!res.ok) throw new Error(`GitHub API responded ${res.status}`);
    const data = (await res.json()) as { tag_name?: string };
    if (!data.tag_name) throw new Error("Release response missing tag_name");
    cached = { tag: data.tag_name, zipUrl: zipUrlFor(data.tag_name) };
  } catch {
    // GitHub outage or rate limit: never let the page break or block on it.
    cached = { tag: FALLBACK_TAG, zipUrl: zipUrlFor(FALLBACK_TAG) };
  }

  return cached;
}
