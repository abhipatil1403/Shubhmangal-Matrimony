import assert from "node:assert/strict";
import { Readable } from "node:stream";
import { test } from "node:test";
import { enquiryGateway } from "../gateway.mjs";

const origin = "http://127.0.0.1:4180";
const rest = "http://127.0.0.1:55876";
const payload = { request: "1bc446e9-0b5c-4b08-8b06-a36042e26ee1", email: "Synthetic@example.test", name: "Test visitor",
  topic: "getting_started", message: "This is a synthetic enquiry.", consent: true, website: "" };

function token(issuer = "shubhmangal-public-enquiry-fixture") {
  const claims = Buffer.from(JSON.stringify({ iss: issuer, role: "service_role", exp: Math.floor(Date.now() / 1000) + 600 })).toString("base64url");
  return `fixture.${claims}.signature`;
}

function gateway(send, clock) {
  return enquiryGateway({ siteOrigin: origin, restOrigin: rest, token: token(), send, clock });
}

function call(handler, values = payload, { headers, url = "/api/enquiries", method = "POST" } = {}) {
  const body = Buffer.from(JSON.stringify(values));
  const request = Object.assign(Readable.from([body]), { url, method, headers: { origin, host: "127.0.0.1:4180", "content-type": "application/json", "content-length": `${body.length}`, ...headers } });
  return new Promise((resolve, reject) => {
    let status;
    void handler(request, { writeHead(code) { status = code; }, end(data) { resolve([status, JSON.parse(data)]); } }, () => reject(new Error("Unexpected next handler"))).catch(reject);
  });
}

test("persists through one allowed RPC and returns only a redacted receipt", async () => {
  let transmitted;
  const handler = gateway(async (url, request) => {
    transmitted = { url, ...request };
    return Response.json({ received: true, unexpected: "must not be echoed" });
  });
  assert.deepEqual(await call(handler), [200, { received: true }]);
  assert.equal(transmitted.url, `${rest}/rpc/sm_submit_public_enquiry`);
  assert.ok(transmitted.headers.Authorization.startsWith("Bearer "));
  assert.equal(transmitted.redirect, "error");
  assert.deepEqual(JSON.parse(transmitted.body), { p_request: payload.request, p_email: "synthetic@example.test", p_name: "Test visitor",
    p_topic: "getting_started", p_message: payload.message, p_consent_version: "public-enquiry-1" });
});

test("rejects cross-origin, path, method, body size, consent and unexpected fields", async () => {
  const handler = gateway(async () => assert.fail("Must reject before sending to REST"));
  assert.deepEqual(await call(handler, payload, { headers: { origin: "https://example.test" } }), [403, { error: "denied" }]);
  assert.deepEqual(await call(handler, payload, { url: "/api/rpc/other" }), [403, { error: "denied" }]);
  assert.deepEqual(await call(handler, payload, { method: "GET" }), [403, { error: "denied" }]);
  assert.deepEqual(await call(handler, { ...payload, message: "x".repeat(4097) }), [413, { error: "invalid" }]);
  assert.deepEqual(await call(handler, { ...payload, consent: false }), [400, { error: "invalid" }]);
  assert.deepEqual(await call(handler, { ...payload, phone: "private additional field" }), [400, { error: "invalid" }]);
  assert.deepEqual(await call(handler, { ...payload, email: "visitor@example.com" }), [400, { error: "invalid" }]);
  assert.deepEqual(await call(handler, { ...payload, website: "automated trap" }), [200, { received: true }]);
  assert.throws(() => enquiryGateway({ token: token("other"), siteOrigin: origin, restOrigin: rest }), /disposable enquiry fixture token/);
  assert.throws(() => enquiryGateway({ token: token(), siteOrigin: origin, restOrigin: "https://example.test" }), /127.0.0.1/);
});

test("limits repeated submissions before sending to the API and permits a later retry", async () => {
  let now = 10_000;
  let requests = 0;
  const handler = gateway(async () => { requests++; return Response.json({ received: true }); }, () => now);
  for (let count = 0; count < 12; count++) assert.equal((await call(handler))[0], 200);
  assert.deepEqual(await call(handler, payload, { headers: { "x-forwarded-for": "192.0.2.5" } }), [429, { error: "limited" }]);
  assert.equal(requests, 12);
  now += 60_000;
  assert.equal((await call(handler))[0], 200);
  assert.equal(requests, 13);
});

test("redacts upstream failures, rate and retry errors", async () => {
  const handler = gateway(async () => Response.json({ message: "private database detail" }, { status: 500 }));
  assert.deepEqual(await call(handler), [503, { error: "unavailable" }]);
  const conflict = gateway(async () => Response.json({ code: "40001", message: "private conflict" }, { status: 409 }));
  assert.deepEqual(await call(conflict), [409, { error: "changed" }]);
  const limited = gateway(async () => Response.json({ code: "54000", message: "private limit detail" }, { status: 400 }));
  assert.deepEqual(await call(limited), [429, { error: "limited" }]);
});
