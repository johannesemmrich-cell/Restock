// Aus dem Healthy-Habits-Dienst (server/src/oauth-resource.ts @ d3888a1, dort aus loose-ends @ 24a6da6); angepasst (#284, D4): ohne publicUrlFromEnv (steht in config.ts, PUBLIC_URL ist dort Pflicht)
import {
  type AuthInfo, getOAuthProtectedResourceMetadataUrl, OAuthError, OAuthErrorCode, type OAuthTokenVerifier, requireBearerAuth,
} from "@modelcontextprotocol/server";
import type { Route } from "./main.ts";

// The service as an OAuth protected resource (RFC 9728, RFC 8707, RFC 6750).
export const METADATA_PATH = "/.well-known/oauth-protected-resource/mcp";

// The resource comes from the configuration, never from the request's Host.
export function resourceFor(publicUrl: string): URL {
  return new URL("/mcp", publicUrl);
}

// Without an issuer no token is valid; keeps app session tokens away from /mcp.
export const rejectAll: OAuthTokenVerifier = {
  verifyAccessToken: async () => { throw new OAuthError(OAuthErrorCode.InvalidToken, "no issuer"); },
};

// GET only; any other method 405 with Allow: GET and no body. The issuer is the public URL's origin.
export function metadataRoute(publicUrl: string): Route {
  const body = JSON.stringify({
    resource: resourceFor(publicUrl).href,
    authorization_servers: [new URL(publicUrl).origin],
    bearer_methods_supported: ["header"],
  });
  return async (request) => request.method === "GET"
    ? new Response(body, { status: 200, headers: { "content-type": "application/json" } })
    : new Response(null, { status: 405, headers: { allow: "GET" } });
}

// A Response is a finished refusal, an AuthInfo a checked token.
export function bearerGate(publicUrl: string, verifier: OAuthTokenVerifier): (request: Request) => Promise<AuthInfo | Response> {
  const resource = resourceFor(publicUrl);
  return requireBearerAuth({ verifier, expectedResource: resource, resourceMetadataUrl: getOAuthProtectedResourceMetadataUrl(resource) });
}
