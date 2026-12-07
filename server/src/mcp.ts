// Muster aus dem Healthy-Habits-Dienst (server/src/mcp.ts @ d3888a1, dort aus loose-ends @ 24a6da6): zustandslos, createMcpHandler,
// frischer McpServer je Anfrage; angepasst (#284, D4, E1): ohne Werkzeuge und ohne Datenbank, Name restock.
import { createMcpHandler, McpServer, type McpHttpHandler } from "@modelcontextprotocol/server";

// The smallest MCP handler: it answers initialize (and the protocol's own requests) and offers nothing else. It exists so
// that a token of the issuer can be checked at the real door /mcp. The tools follow in D5 (#285); until then the handler
// needs neither the pool nor the account from the checked token.
// Stateless: a fresh server per request, nothing is kept between requests.
export function mcpHandler(): McpHttpHandler {
  return createMcpHandler(() => new McpServer({ name: "restock", version: "1" }));
}
