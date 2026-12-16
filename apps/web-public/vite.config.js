import { defineConfig } from "vite";
import { enquiryGateway } from "./gateway.mjs";

export default defineConfig(({ mode }) => ({
  server: { host: "127.0.0.1", port: 4180, strictPort: true, cors: false },
  plugins: mode === "enquiry-fixture" ? [{
    name: "isolated-enquiry-gateway",
    configureServer(server) {
      server.middlewares.use(enquiryGateway({ siteOrigin: "http://127.0.0.1:4180",
        restOrigin: process.env.PUBLIC_ENQUIRY_REST_URL ?? "http://127.0.0.1:55876",
        token: process.env.PUBLIC_ENQUIRY_FIXTURE_TOKEN }));
    },
  }] : [],
}));
