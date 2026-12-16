import { defineConfig } from "vite";

const authRoutes = /^\/api\/auth\/v1\/(token\?grant_type=password|user|logout\?scope=local|factors\/[\da-f-]{36}\/(challenge|verify))$/;
const reviewRoutes = /^\/api\/rest\/v1\/rpc\/sm_(staff_review_access|claim_staff_profile_review|staff_profile_reviews|staff_profile_review|decide_staff_profile_review)$/;
const photoRoutes = /^\/api\/rest\/v1\/rpc\/sm_(staff_review_photos|moderate_staff_review_photo)$/;
const photoDownload = /^\/api\/storage\/v1\/object\/authenticated\/profile-media\/member-photo\/[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}\/normalized\.jpg$/;

function localTarget(name, fallback) {
  const url = new URL(process.env[name] ?? fallback);
  if (url.protocol !== "http:" || url.hostname !== "127.0.0.1" || !url.port ||
      url.username || url.password || url.pathname !== "/" || url.search || url.hash) {
    throw new Error(`${name} must be an HTTP origin on 127.0.0.1 with a port.`);
  }
  return url.origin;
}

function proxy(target) {
  return {
    target,
    changeOrigin: true,
    rewrite: (path) => path.replace(/^\/api\/(auth|rest|storage)\/v1/, ""),
    configure(server) {
      server.on("proxyRes", (response) => {
        delete response.headers["set-cookie"];
        response.headers["cache-control"] = "no-store";
      });
    },
  };
}

export default defineConfig(({ mode }) => {
  const photos = mode === "photo-fixture";
  const auth = localTarget("STAFF_LOCAL_AUTH_URL", photos ? "http://127.0.0.1:55441" : "http://127.0.0.1:55431");
  const rest = localTarget("STAFF_LOCAL_REST_URL", photos ? "http://127.0.0.1:55446" : "http://127.0.0.1:55436");
  const routes = { [authRoutes.source]: proxy(auth), [reviewRoutes.source]: proxy(rest) };
  if (photos) {
    routes[photoRoutes.source] = proxy(rest);
    routes[photoDownload.source] = proxy(localTarget("STAFF_LOCAL_STORAGE_URL", "http://127.0.0.1:55437"));
  }
  return {
    server: {
      host: "127.0.0.1",
      port: 4175,
      strictPort: true,
      cors: false,
      headers: { "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
      proxy: routes,
    },
    plugins: [{
      name: "staff-loopback-only",
      configureServer(server) {
        server.middlewares.use((request, response, next) => {
          const path = request.url ?? "";
          if (!path.startsWith("/api/")) return next();
          const address = server.httpServer?.address();
          const origin = typeof address === "object" && address ? `http://127.0.0.1:${address.port}` : "";
          const allowedDownload = photos && photoDownload.test(path);
          const allowed = authRoutes.test(path) || reviewRoutes.test(path) || (photos && photoRoutes.test(path)) || allowedDownload;
          const validMethod = request.method === (path === "/api/auth/v1/user" || allowedDownload ? "GET" : "POST");
          const sameOrigin = !request.headers.origin || request.headers.origin === origin;
          if (allowed && validMethod && sameOrigin && request.headers["sec-fetch-site"] !== "cross-site") return next();
          response.writeHead(403, { "Cache-Control": "no-store" });
          response.end();
        });
      },
    }],
  };
});
