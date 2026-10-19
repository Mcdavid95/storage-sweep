// unclejabs downloads: serves app files from R2 and counts each download in D1.
//
// R2 layout:  <app>/latest                    → text, e.g. "1.0"
//             <app>/<version>/<file>          → the file itself
//             <app>/<version>/release.json    → signed update manifest
// Routes:     /<app>               latest version (counted as a download)
//             /<app>?v=1.0         a specific version (counted)
//             /<app>?v=1.1&src=update   in-app update (counted as an update, not a new download)
//             /<app>/latest.json   update feed for the app (never counted)
//             /stats            private dashboard (HTTP Basic auth, password = STATS_PASSWORD)
//             /stats.json       same numbers as JSON

const APPS = {
  "storage-sweep": { name: "Storage Sweep", file: "StorageSweep.dmg", type: "application/x-apple-diskimage" },
};

const SKIP = /bot|crawl|spider|preview|facebookexternalhit|slack|discord|whatsapp|telegram|skype|curl\/|wget|python|go-http|headless|monitor/i;

export default {
  async fetch(req, env, ctx) {
    const url = new URL(req.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (path === "/") return Response.redirect("https://unclejabs.com", 302);
    if (path === "/stats" || path === "/stats.json") return stats(req, env, path.endsWith(".json"));

    const feedSlug = path.match(/^\/([a-z0-9-]+)\/latest\.json$/)?.[1];
    if (feedSlug && APPS[feedSlug]) return feed(env, feedSlug);

    const slug = path.slice(1).replace(/\/download$/, "").replace(/\.dmg$/, "");
    if (APPS[slug] && (req.method === "GET" || req.method === "HEAD")) return download(req, env, ctx, slug, url);
    return new Response("Not found", { status: 404 });
  },
};

// MARK: Downloads

async function download(req, env, ctx, slug, url) {
  const app = APPS[slug];
  const version = url.searchParams.get("v") || (await (await env.FILES.get(`${slug}/latest`))?.text())?.trim();
  if (!version) return new Response("No release published yet", { status: 404 });

  const obj = await env.FILES.get(`${slug}/${version}/${app.file}`, { range: req.headers, onlyIf: req.headers });
  if (!obj) return new Response("Version not found", { status: 404 });

  const headers = new Headers({
    "content-type": app.type,
    "content-disposition": `attachment; filename="${app.file}"`,
    "accept-ranges": "bytes",
    "etag": obj.httpEtag,
    "cache-control": "private, max-age=0",
  });
  if (!("body" in obj)) return new Response(null, { status: 304, headers });

  let status = 200;
  let start = 0;
  if (obj.range && req.headers.has("range")) {
    const r = obj.range;
    const suffix = r.suffix !== undefined;   // R2 includes the key even when unused
    start = suffix ? obj.size - r.suffix : r.offset ?? 0;
    const length = suffix ? r.suffix : r.length ?? obj.size - start;
    headers.set("content-range", `bytes ${start}-${start + length - 1}/${obj.size}`);
    headers.set("content-length", String(length));
    status = 206;
  } else {
    headers.set("content-length", String(obj.size));
  }

  // Count real downloads once: GET only, from the first byte (not resumed chunks), not bots.
  const ua = req.headers.get("user-agent") || "";
  const kind = url.searchParams.get("src") === "update" ? "update" : "download";
  if (req.method === "GET" && start === 0 && !SKIP.test(ua)) {
    ctx.waitUntil(record(env, slug, version, req, ua, kind));
  }
  return new Response(req.method === "HEAD" ? null : obj.body, { status, headers });
}

function record(env, slug, version, req, ua, kind) {
  let referrer = null;
  try { referrer = new URL(req.headers.get("referer")).hostname; } catch {}
  const platform = kind === "update" || /Mac OS X|Macintosh|Darwin|CFNetwork/.test(ua) ? "macOS"
    : /iPhone|iPad/.test(ua) ? "iOS" : /Windows/.test(ua) ? "Windows" : /Android/.test(ua) ? "Android"
    : /Linux/.test(ua) ? "Linux" : "Other";
  return env.DB.prepare(
    "INSERT INTO downloads (ts, app, version, country, referrer, platform, kind) VALUES (?, ?, ?, ?, ?, ?, ?)"
  ).bind(Date.now(), slug, version, req.cf?.country ?? null, referrer, platform, kind).run();
}

// The app's update feed: the signed manifest of the latest version. Never counted.
async function feed(env, slug) {
  const version = (await (await env.FILES.get(`${slug}/latest`))?.text())?.trim();
  const manifest = version && (await env.FILES.get(`${slug}/${version}/release.json`));
  if (!manifest) return new Response("No update feed published yet", { status: 404 });
  return new Response(manifest.body, {
    headers: { "content-type": "application/json", "cache-control": "public, max-age=300" },
  });
}

// MARK: Stats

async function authorized(req, env) {
  const header = req.headers.get("authorization") || "";
  if (!env.STATS_PASSWORD || !header.startsWith("Basic ")) return false;
  let pass = "";
  try { pass = atob(header.slice(6)).split(":").slice(1).join(":"); } catch { return false; }
  const a = new TextEncoder().encode(pass), b = new TextEncoder().encode(env.STATS_PASSWORD);
  return a.byteLength === b.byteLength && crypto.subtle.timingSafeEqual(a, b);
}

async function stats(req, env, json) {
  if (!(await authorized(req, env))) {
    return new Response("Sign in to see download stats", {
      status: 401, headers: { "www-authenticate": 'Basic realm="unclejabs downloads"' },
    });
  }
  const app = new URL(req.url).searchParams.get("app") || "storage-sweep";
  const now = Date.now(), day = 86_400_000;
  const db = env.DB;
  const [totals, updates, daily, countries, versions, referrers, platforms] = await db.batch([
    db.prepare(`SELECT COUNT(*) AS all_time, SUM(ts > ?2) AS d1, SUM(ts > ?3) AS d7, SUM(ts > ?4) AS d30
                FROM downloads WHERE app = ?1 AND kind = 'download'`).bind(app, now - day, now - 7 * day, now - 30 * day),
    db.prepare(`SELECT COUNT(*) AS all_time, SUM(ts > ?2) AS d30
                FROM downloads WHERE app = ?1 AND kind = 'update'`).bind(app, now - 30 * day),
    db.prepare(`SELECT strftime('%Y-%m-%d', ts / 1000, 'unixepoch') AS day, COUNT(*) AS n
                FROM downloads WHERE app = ?1 AND kind = 'download' AND ts > ?2 GROUP BY day ORDER BY day`).bind(app, now - 30 * day),
    group(db, "country", app), group(db, "version", app), group(db, "referrer", app), group(db, "platform", app),
  ]);
  const data = {
    app, totals: totals.results[0], updates: updates.results[0], daily: daily.results,
    countries: countries.results, versions: versions.results, referrers: referrers.results, platforms: platforms.results,
  };
  if (json) return Response.json(data, { headers: { "cache-control": "no-store" } });
  return new Response(page(data), { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}

function group(db, column, app) {
  return db.prepare(`SELECT COALESCE(${column}, 'Unknown') AS label, COUNT(*) AS n FROM downloads
                     WHERE app = ?1 AND kind = 'download' GROUP BY label ORDER BY n DESC LIMIT 12`).bind(app);
}

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const flag = (cc) => /^[A-Z]{2}$/.test(cc) ? String.fromCodePoint(...[...cc].map((c) => 127397 + c.charCodeAt(0))) + " " : "";

function page(d) {
  const t = d.totals;
  // last 30 days, including days with zero downloads
  const counts = Object.fromEntries(d.daily.map((r) => [r.day, r.n]));
  const days = Array.from({ length: 30 }, (_, i) => {
    const day = new Date(Date.now() - (29 - i) * 86_400_000).toISOString().slice(0, 10);
    return { day, n: counts[day] || 0 };
  });
  const peak = Math.max(1, ...days.map((x) => x.n));
  const bars = days.map((x) => `<div class="bar" style="--h:${(x.n / peak) * 100}%"
      title="${x.day}: ${x.n} download${x.n === 1 ? "" : "s"}" aria-label="${x.day}: ${x.n}"></div>`).join("");
  const list = (title, rows, fmt = (s) => esc(s)) => {
    const max = Math.max(1, ...rows.map((r) => r.n));
    return `<section><h2>${title}</h2>${rows.length ? rows.map((r) => `
      <div class="row"><span class="label">${fmt(r.label)}</span>
      <span class="track"><span class="fill" style="width:${(r.n / max) * 100}%"></span></span>
      <span class="n">${r.n}</span></div>`).join("") : `<p class="muted">No downloads yet</p>`}</section>`;
  };
  return `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>Downloads · ${esc(APPS[d.app]?.name ?? d.app)}</title>
<style>
:root{--bg:#f9f9f7;--card:#fcfcfb;--ink:#0b0b0b;--ink2:#52514e;--grid:#e1e0d9;--bar:#2a78d6;color-scheme:light}
@media (prefers-color-scheme:dark){:root{--bg:#0d0d0d;--card:#1a1a19;--ink:#fff;--ink2:#c3c2b7;--grid:#2c2c2a;--bar:#3987e5;color-scheme:dark}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.4 system-ui,-apple-system,sans-serif}
main{max-width:860px;margin:0 auto;padding:24px 16px 48px}h1{font-size:22px;margin:0 0 4px}h2{font-size:14px;margin:0 0 10px;color:var(--ink2);font-weight:600}
.muted{color:var(--ink2)}.tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:12px;margin:20px 0}
.tile,section{background:var(--card);border:1px solid var(--grid);border-radius:12px;padding:14px 16px}
.tile b{display:block;font-size:30px;font-weight:650}.tile span{color:var(--ink2);font-size:13px}
.chart{display:flex;align-items:flex-end;gap:2px;height:140px;border-bottom:1px solid var(--grid);margin-bottom:6px}
.bar{flex:1;height:var(--h);min-height:1px;background:var(--bar);border-radius:4px 4px 0 0}.bar:hover{opacity:.75}
.axis{display:flex;justify-content:space-between;color:var(--ink2);font-size:12px}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px;margin-top:12px}
.row{display:grid;grid-template-columns:minmax(0,1fr) 90px 44px;gap:8px;align-items:center;padding:3px 0}
.label{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.track{height:8px;background:var(--grid);border-radius:4px;overflow:hidden}
.fill{display:block;height:100%;background:var(--bar);border-radius:0 4px 4px 0}.n{text-align:right;font-variant-numeric:tabular-nums}
</style></head><body><main>
<h1>${esc(APPS[d.app]?.name ?? d.app)} downloads</h1><p class="muted">Counted once per download (resumed and bot requests excluded). Times in UTC.</p>
<div class="tiles">
  <div class="tile"><b>${t.all_time ?? 0}</b><span>All time</span></div>
  <div class="tile"><b>${t.d30 ?? 0}</b><span>Last 30 days</span></div>
  <div class="tile"><b>${t.d7 ?? 0}</b><span>Last 7 days</span></div>
  <div class="tile"><b>${t.d1 ?? 0}</b><span>Last 24 hours</span></div>
  <div class="tile"><b>${d.updates?.all_time ?? 0}</b><span>In-app updates (${d.updates?.d30 ?? 0} in 30 days)</span></div>
</div>
<section><h2>Downloads per day · last 30 days (peak ${peak})</h2><div class="chart">${bars}</div>
<div class="axis"><span>${days[0].day}</span><span>${days[29].day}</span></div></section>
<div class="grid2">${list("Countries", d.countries, (s) => flag(s) + esc(s))}${list("Versions", d.versions)}
${list("Where they came from", d.referrers)}${list("Platform", d.platforms)}</div>
</main></body></html>`;
}
