// PUBLIC_URL nach publicUrlFromEnv aus dem Healthy-Habits-Dienst (server/src/oauth-resource.ts @ d3888a1); angepasst: Pflicht ohne
// Vorgabewert (fehlt die Variable, ist das ein Fehler), der Fehler nennt nur den Variablennamen.

const LOCAL_HOSTS = new Set(["127.0.0.1", "localhost", "[::1]"]);

// The public origin of the service: an absolute URL without userinfo, path, query or fragment; https, http only on loopback.
// Missing, blank or invalid throws an Error whose message is only the variable name, never the value.
export function publicUrlFromEnv(env: NodeJS.ProcessEnv | Record<string, string | undefined>): string {
  const value = env.PUBLIC_URL?.trim();
  if (!value) throw new Error("PUBLIC_URL");
  const url = URL.parse(value);
  const secure = url?.protocol === "https:" || (url?.protocol === "http:" && LOCAL_HOSTS.has(url.hostname));
  const bare = url !== null && url.pathname === "/" && url.search === "" && url.hash === "" && !url.username && !url.password
    && !value.includes("?") && !value.includes("#");
  if (url === null || !secure || !bare) throw new Error("PUBLIC_URL");
  return url.origin;
}
