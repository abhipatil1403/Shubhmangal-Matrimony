import { Buffer } from "node:buffer";

const issuer = "shubhmangal-public-enquiry-fixture";
const bodyLimit = 4096;
const address = /^[a-z0-9][a-z0-9._+-]{0,63}@example\.test$/i;
const id = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const topics = new Set(["getting_started", "profile", "privacy", "other"]);
const keys = new Set(["request", "email", "name", "topic", "message", "consent", "website"]);

function localOrigin(value) {
  const match = /^http:\/\/127\.0\.0\.1:([1-9][0-9]{0,4})$/.exec(value);
  if (!match || Number(match[1]) > 65535) throw new Error("Use an explicit HTTP origin on 127.0.0.1.");
  return value;
}

function fixtureCredential(token) {
  try {
    if (typeof token !== "string" || token.length > 4096 || !/^[\w-]+\.[\w-]+\.[\w-]+$/.test(token)) throw new Error();
    const claims = JSON.parse(Buffer.from(token.split(".")[1], "base64url"));
    if (claims.iss !== issuer || claims.role !== "service_role" || !Number.isSafeInteger(claims.exp) || claims.exp * 1000 <= Date.now()) throw new Error();
  } catch {
    throw new Error("A current disposable enquiry fixture token is required.");
  }
  return token;
}

function parseEnquiry(value) {
  if (!value || typeof value !== "object" || Array.isArray(value) || Object.keys(value).some((key) => !keys.has(key))) return null;
  const { request, email, name, topic, message, consent, website } = value;
  if (typeof request !== "string" || !id.test(request) || typeof email !== "string" ||
      typeof name !== "string" || typeof message !== "string" || !topics.has(topic) || consent !== true ||
      typeof website !== "string") return null;
  const reply = email.trim().toLowerCase();
  const contact = name.trim();
  const note = message.replaceAll("\r\n", "\n").trim();
  if (!address.test(reply) || contact.length > 80 || /[\u0000-\u001f\u007f]/.test(contact) ||
      [...note].length < 10 || [...note].length > 600 || /[\u0000-\u0008\u000b-\u001f\u007f]/.test(note)) return null;
  return { trap: website !== "", arguments: { p_request: request, p_email: reply, p_name: contact || null,
    p_topic: topic, p_message: note, p_consent_version: "public-enquiry-1" } };
}

function json(response, status, payload) {
  response.writeHead(status, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" });
  response.end(JSON.stringify(payload));
}

export function enquiryGateway({ siteOrigin, restOrigin, token, send = fetch, clock = Date.now }) {
  const origin = localOrigin(siteOrigin);
  const rpc = `${localOrigin(restOrigin)}/rpc/sm_submit_public_enquiry`;
  const credential = fixtureCredential(token);
  let windowStart = clock();
  let attempts = 0;
  return async (request, response, next) => {
    const path = request.url ?? "";
    if (!path.startsWith("/api/")) return next();
    if (path !== "/api/enquiries" || request.method !== "POST" || request.headers.origin !== origin ||
        request.headers["sec-fetch-site"] === "cross-site" || request.headers.host !== new URL(origin).host) {
      json(response, 403, { error: "denied" });
      return;
    }
    if (request.headers["content-type"]?.split(";")[0]?.trim().toLowerCase() !== "application/json" || request.headers["content-encoding"]) {
      json(response, 415, { error: "invalid" });
      return;
    }
    const size = request.headers["content-length"];
    if (typeof size !== "string" || !/^\d{1,6}$/.test(size) || Number(size) > bodyLimit || request.headers["transfer-encoding"]) {
      json(response, 413, { error: "invalid" });
      return;
    }
    const now = clock();
    if (now - windowStart >= 60_000) {
      windowStart = now;
      attempts = 0;
    }
    // All clients share the same loopback source in this fixture. Do not trust forwarded headers.
    if (++attempts > 12) {
      json(response, 429, { error: "limited" });
      return;
    }
    let candidate;
    try {
      const bytes = [];
      let read = 0;
      for await (const chunk of request) {
        read += chunk.length;
        if (read > Number(size)) throw new Error();
        bytes.push(chunk);
      }
      if (read !== Number(size)) throw new Error();
      candidate = parseEnquiry(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(Buffer.concat(bytes))));
    } catch {
      json(response, 400, { error: "invalid" });
      return;
    }
    if (!candidate) {
      json(response, 400, { error: "invalid" });
      return;
    }
    if (candidate.trap) {
      json(response, 200, { received: true });
      return;
    }
    try {
      const result = await send(rpc, { method: "POST", redirect: "error", cache: "no-store", credentials: "omit",
        headers: { Authorization: `Bearer ${credential}`, "Content-Type": "application/json" },
        body: JSON.stringify(candidate.arguments), signal: AbortSignal.timeout(25_000) });
      const body = await result.json();
      if (result.ok && body?.received === true) json(response, 200, { received: true });
      else if (body?.code === "54000") json(response, 429, { error: "limited" });
      else if (body?.code === "40001") json(response, 409, { error: "changed" });
      else if (body?.code === "22023") json(response, 400, { error: "invalid" });
      else json(response, 503, { error: "unavailable" });
    } catch {
      json(response, 503, { error: "unavailable" });
    }
  };
}
