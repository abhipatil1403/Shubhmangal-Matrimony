import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";

const auth = /^\/api\/auth\/v1\/(?:token\?grant_type=password|user|logout\?scope=local|factors\/[\da-f-]{36}\/(?:challenge|verify))$/;
const rest = /^\/api\/rest\/v1\/rpc\/sm_(?:founder_review_staff|set_founder_review_staff|founder_enquiry_queue|read_founder_enquiry|set_founder_enquiry_status)$/;
const origin = "http://127.0.0.1:4177";

function proxy(variable, fallback) {
  const url = new URL(process.env[variable] ?? fallback);
  if (url.protocol !== "http:" || url.hostname !== "127.0.0.1" || !url.port ||
      url.username || url.password || url.pathname !== "/" || url.search || url.hash) {
    throw new Error(`${variable} must be an HTTP origin on 127.0.0.1 with a port.`);
  }
  return {
    target: url.origin,
    changeOrigin: true,
    rewrite: (path) => path.replace(/^\/api\/(auth|rest)\/v1/, ""),
    configure(server) {
      server.on("proxyRes", (response) => {
        delete response.headers["set-cookie"];
        response.headers["cache-control"] = "no-store";
      });
    },
  };
}

export default defineConfig({
  server: {
    host: "127.0.0.1", port: 4177, strictPort: true, cors: false,
    fs: { allow: [fileURLToPath(new URL(".", import.meta.url)), fileURLToPath(new URL("../web-staff/src/api.ts", import.meta.url))] },
    headers: { "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
    proxy: {
      [auth.source]: proxy("FOUNDER_LOCAL_AUTH_URL", "http://127.0.0.1:55431"),
      [rest.source]: proxy("FOUNDER_LOCAL_REST_URL", "http://127.0.0.1:55436"),
    },
  },
  plugins: [{
    name: "founder-local-api-allowlist",
    configureServer(server) {
      server.middlewares.use((request, response, next) => {
        const path = request.url ?? "";
        if (!path.startsWith("/api/")) return next();
        const method = path === "/api/auth/v1/user" ? "GET" : "POST";
        if ((auth.test(path) || rest.test(path)) && request.method === method &&
            (!request.headers.origin || request.headers.origin === origin) &&
            request.headers["sec-fetch-site"] !== "cross-site") return next();
        response.writeHead(403, { "Cache-Control": "no-store" });
        response.end();
      });
    },
  }],
});
