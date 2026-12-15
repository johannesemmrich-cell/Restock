// Aus dem Healthy-Habits-Dienst (server/src/oauth-provider.ts @ d3888a1, dort aus loose-ends @ 24a6da6); angepasst (#284, D4): Scope restock statt habits; die zwei Umgebungsnamen als Literalzugriff statt über eine Konstante
import { createPrivateKey } from "node:crypto";
import type { IncomingMessage, ServerResponse } from "node:http";
import { type AuthInfo, OAuthError, OAuthErrorCode, type OAuthTokenVerifier } from "@modelcontextprotocol/server";
import Provider, { type ClientMetadata, type Configuration, errors, type JWK, type KoaContextWithOIDC } from "oidc-provider";
import type pg from "pg";
import { isBlocked } from "./accounts.ts";
import { PgAdapter } from "./oauth-adapter.ts";
import { resourceFor } from "./oauth-resource.ts";
import type { ReturnHandler } from "./oauth-return.ts";

// The OAuth issuer for /mcp (#621 S3): oidc-provider with Client ID Metadata Documents, opaque tokens, PKCE S256.
export type OAuthKeys = { cookieKeys: string[]; signingJwk: JsonWebKey };
export type Interaction = (provider: Provider, req: IncomingMessage, res: ServerResponse) => Promise<void>;
export type ProviderOptions = {
  publicUrl: string; pool: pg.Pool; now: () => Date; fetch: typeof fetch; keys: OAuthKeys; interaction?: Interaction;
  appleReturn?: ReturnHandler;
};

const SCOPE = "restock";
const INTERACTION_PATH = "/oauth/interaction/";
const RETURN_PATH = "/oauth/apple/return";
const DAY = 24 * 3600;
const TTL = { AuthorizationCode: 60, Interaction: 600, AccessToken: 3600, RefreshToken: 30 * DAY, Grant: 30 * DAY, Session: 14 * DAY };
const ROUTES = {
  authorization: "/oauth/auth", backchannel_authentication: "/oauth/backchannel", code_verification: "/oauth/device",
  challenge: "/oauth/challenge", device_authorization: "/oauth/device/auth", end_session: "/oauth/session/end",
  introspection: "/oauth/token/introspection", jwks: "/oauth/jwks", pushed_authorization_request: "/oauth/request",
  registration: "/oauth/reg", revocation: "/oauth/token/revocation", token: "/oauth/token", userinfo: "/oauth/me",
  credential: "/oauth/credential",
};
const COOKIE_VAR = "OAUTH_COOKIE_KEYS";
const JWK_VAR = "OAUTH_SIGNING_JWK";

// A fixed answer without values, the interaction never ends with an account. Since S4b-1 the fallback without an Apple
// web client id and for every prompt but login (consent until S5).
export const productInteraction: Interaction = async (_provider, _req, res) => {
  res.writeHead(501, { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" }).end("sign-in not available");
};

// Fixed list of further AI programs (#375): found before the adapter and before CIMD, so nothing is fetched for them.
// Public clients only (method none, PKCE), each with exactly its own redirect.
export const STATIC_CLIENTS: ClientMetadata[] = [
  {
    client_id: "https://chatgpt.com/oauth/client.json",
    token_endpoint_auth_method: "none",
    redirect_uris: ["https://chatgpt.com/connector_platform_oauth_redirect"],
    grant_types: ["authorization_code", "refresh_token"],
    response_types: ["code"],
  },
];

// Claude comes in via CIMD; the static list above takes precedence over it.
// Only https documents on claude.ai are fetched; everything else is refused before any request.
async function allowFetch(_ctx: KoaContextWithOIDC, clientId: string): Promise<boolean> {
  const url = URL.parse(clientId);
  return url?.protocol === "https:" && url.hostname === "claude.ai";
}

// One fixed page with the error code only: no description, no value from the request or the database.
async function renderError(ctx: KoaContextWithOIDC, out: { error: string }): Promise<void> {
  ctx.type = "html";
  ctx.body = `<!DOCTYPE html><title>error</title><p>${out.error.replace(/[^a-z_]/g, "")}</p>`;
}

// Exactly one resource: <publicUrl>/mcp with the scope "restock", opaque tokens; any other indicator is invalid_target.
function resourceIndicators(publicUrl: string) {
  const resource = resourceFor(publicUrl).href;
  return {
    enabled: true,
    defaultResource: async () => resource,
    getResourceServerInfo: async (_ctx: KoaContextWithOIDC, indicator: string) => {
      if (indicator !== resource) throw new errors.InvalidTarget();
      return { scope: SCOPE, audience: resource, accessTokenFormat: "opaque" as const, accessTokenTTL: TTL.AccessToken };
    },
  };
}

// The account model: an account exists while its row in accounts exists and is not blocked (#310).
function findAccount(pool: pg.Pool) {
  return async (_ctx: KoaContextWithOIDC, sub: string) => {
    const found = await pool.query("SELECT 1 FROM accounts WHERE id = $1 AND blocked_at IS NULL", [sub]);
    return found.rowCount === 1 ? { accountId: sub, claims: async () => ({ sub }) } : undefined;
  };
}

// #393: a used connection lasts. Before a refresh token is issued the grant ends TTL.Grant from now. Never grant.save():
// its upsert would bring back a grant revoked in the meantime. No row left = invalid_grant.
function extendGrant(pool: pg.Pool, now: () => Date) {
  const grants = new PgAdapter(pool, "Grant", now);
  return async (ctx: KoaContextWithOIDC): Promise<void> => {
    const id = ctx.oidc.entities.Grant?.jti;
    if (id === undefined || !(await grants.extend(id, TTL.Grant))) throw new errors.InvalidGrant("grant not found");
  };
}

function configuration({ publicUrl, pool, now, fetch, keys }: ProviderOptions): Configuration {
  const extend = extendGrant(pool, now);
  return {
    adapter: (name: string) => new PgAdapter(pool, name, now),
    fetch,
    routes: ROUTES,
    ttl: TTL,
    cookies: { keys: keys.cookieKeys },
    jwks: { keys: [keys.signingJwk as JWK] },
    // Copies: the library may annotate the objects it is given.
    clients: STATIC_CLIENTS.map((client) => ({ ...client })),
    clientAuthMethods: ["none"],
    // The default RS256 has no key here; a client would be refused as invalid metadata.
    clientDefaults: { id_token_signed_response_alg: "ES256" },
    pkce: { required: () => true },
    // Tokens do not end with the browser session (#393); the library's default would bind them to it.
    expiresWithSession: async () => false,
    // Always rotates. The library asks after all its checks and before it consumes the old token.
    rotateRefreshToken: async (ctx) => {
      await extend(ctx);
      return true;
    },
    issueRefreshToken: async (ctx, client) => {
      if (!client.grantTypeAllowed("refresh_token") || client.clientAuthMethod !== "none") return false;
      await extend(ctx);
      return true;
    },
    interactions: { url: async (_ctx, interaction) => `${INTERACTION_PATH}${interaction.uid}` },
    findAccount: findAccount(pool),
    renderError,
    features: {
      devInteractions: { enabled: false },
      // Nothing needs them: no userinfo, no RP-initiated logout page, no pushed authorization requests (claude.ai sends none).
      userinfo: { enabled: false },
      rpInitiatedLogout: { enabled: false },
      pushedAuthorizationRequests: { enabled: false },
      // The consent page promises that the access can be ended in Claude at any time: revocation is on (the library's default is off).
      // Only the client a token was issued to may revoke it; any other (all are public) gets 200 without effect. Set
      // explicitly: the library's default does the same but prints an unformatted notice on its first call.
      revocation: { enabled: true, allowedPolicy: async (_ctx, client, token) => token.clientId === client.clientId },
      clientIdMetadataDocument: { enabled: true, ack: "draft-03", allowFetch },
      resourceIndicators: resourceIndicators(publicUrl),
    },
  };
}

const CLIENT_SECRETS = ["client_assertion", "client_assertion_type", "client_secret"];

// Wraps the body reader the library uses (req.iterator): after the last chunk the form is checked for any client authentication but none.
function refuseClientSecrets(req: IncomingMessage): void {
  const read = req.iterator.bind(req);
  req.iterator = async function* (options): AsyncGenerator<Buffer, undefined> {
    const chunks: Buffer[] = [];
    for await (const chunk of { [Symbol.asyncIterator]: () => read(options) }) {
      chunks.push(Buffer.from(chunk));
      yield chunk;
    }
    const form = new URLSearchParams(Buffer.concat(chunks).toString("utf8"));
    if (CLIENT_SECRETS.some((name) => form.has(name))) throw new Error("client authentication other than none");
    return undefined;
  };
}

// The issuer is the public URL's origin (= authorization_servers[0]); TLS ends at nginx, so x-forwarded-proto counts.
export function createProvider(options: ProviderOptions): Provider {
  const provider = new Provider(new URL(options.publicUrl).origin, configuration(options));
  provider.proxy = true;
  const handle = options.interaction ?? productInteraction;
  const host = new URL(options.publicUrl).host;
  // The interaction writes to the raw response; a throw goes to Koa (status text only, "error" event, no value).
  provider.use(async (ctx, next) => {
    // With proxy = true the library builds every endpoint address from Host or X-Forwarded-Host: both are pinned to the
    // configured host before it reads them. X-Forwarded-Proto stays (it decides the Secure cookie behind nginx).
    ctx.req.headers.host = host;
    delete ctx.req.headers["x-forwarded-host"];
    // An absolute request URI (GET http://other.example/path) would win over the Host header: reduced to path and query.
    const target = ctx.req.url ?? "/";
    if (/^[a-z][a-z0-9+.-]*:/i.test(target)) {
      const parsed = URL.parse(target);
      ctx.req.url = ctx.originalUrl = ctx.request.originalUrl = parsed === null ? "/" : `${parsed.pathname}${parsed.search}`;
    }
    // Only "none" exists, so the library drops client_assertion/client_secret as unknown and would answer as if they were
    // absent: such a request is refused instead (#375, AC-7). The check runs while the library reads the body (its reader
    // fails, the answer is invalid_request); no value is logged.
    if (ctx.method === "POST" && (ctx.path === ROUTES.token || ctx.path === ROUTES.revocation)) refuseClientSecrets(ctx.req);
    // Apple's way back (S4b-2a): exactly this path, only with a handler; without one the issuer's 404 stays.
    if (ctx.path === RETURN_PATH && options.appleReturn !== undefined) {
      ctx.respond = false;
      return options.appleReturn(ctx.req, ctx.res);
    }
    if (!ctx.path.startsWith(INTERACTION_PATH)) return next();
    ctx.respond = false;
    await handle(provider, ctx.req, ctx.res);
  });
  return provider;
}

// A token counts only if the store knows it, it is unexpired, issued for <publicUrl>/mcp and carries an account that is not blocked (#310).
export function providerVerifier(provider: Provider, publicUrl: string, pool: pg.Pool): OAuthTokenVerifier {
  const resource = resourceFor(publicUrl);
  return {
    verifyAccessToken: async (token: string): Promise<AuthInfo> => {
      const found = await provider.AccessToken.find(token);
      const { accountId: account, clientId } = found ?? {};
      if (found === undefined || found.isExpired || found.aud !== resource.href || !account || !clientId || (await isBlocked(pool, account))) {
        throw new OAuthError(OAuthErrorCode.InvalidToken, "invalid token");
      }
      return { token, clientId, scopes: [...found.scopes], expiresAt: found.exp, resource, extra: { account } };
    },
  };
}

// A private ES256 key (P-256 with d) that node:crypto accepts; anything else throws naming only the variable.
function signingJwk(value: string): JsonWebKey {
  let jwk: JsonWebKey;
  try {
    jwk = JSON.parse(value);
    if (jwk === null || typeof jwk !== "object" || jwk.kty !== "EC" || jwk.crv !== "P-256" || typeof jwk.d !== "string") throw new Error();
    createPrivateKey({ key: jwk, format: "jwk" });
  } catch {
    throw new Error(JWK_VAR);
  }
  return jwk;
}

// Neither set (blank counts as unset) → undefined; one missing or a value invalid → a throw naming only the variable.
export function oauthKeysFromEnv(env: NodeJS.ProcessEnv | Record<string, string | undefined>): OAuthKeys | undefined {
  const cookies = env.OAUTH_COOKIE_KEYS?.trim();
  const jwk = env.OAUTH_SIGNING_JWK?.trim();
  if (!cookies && !jwk) return undefined;
  if (!cookies) throw new Error(COOKIE_VAR);
  if (!jwk) throw new Error(JWK_VAR);
  const cookieKeys = cookies.split(",").map((key) => key.trim());
  if (cookieKeys.some((key) => key.length < 32)) throw new Error(COOKIE_VAR);
  return { cookieKeys, signingJwk: signingJwk(jwk) };
}
