import assert from "node:assert/strict";
import { test } from "node:test";
import { RequestError, staffApi } from "../src/api.ts";

const principal = { token: "synthetic-token", expiresAt: Date.now() + 60_000 };
const factor = "57240000-0000-4000-a000-000000000001";
const photoId = "57240000-0000-4000-a000-000000000002";
const pendingPhoto = { photo_id: photoId, slot: 0, status: "pending", download_path: `member-photo/${photoId}/normalized.jpg` };
const jpeg = new Uint8Array([255, 216, 1, 2, 255, 217]);

function transport(responses) {
  const calls = [];
  const api = staffApi(async (path, request) => {
    calls.push({ path, ...request });
    const next = responses.shift();
    if (!next) throw new Error("Unexpected request");
    return next;
  });
  return { api, calls };
}

test("staff authentication returns only a short lived memory session and uses verified TOTP", async () => {
  const { api, calls } = transport([
    Response.json({ access_token: "first", refresh_token: "discard", expires_in: 60 }),
    Response.json({ factors: [{ id: factor, status: "verified", factor_type: "totp" }, { status: "unverified", factor_type: "totp" }, { status: "verified", factor_type: "phone" }] }),
    Response.json({ id: "challenge" }),
    Response.json({ access_token: "stepped", refresh_token: "discard", expires_in: 60 }),
    Response.json({ can_review: true }),
    new Response(null, { status: 204 }),
  ]);
  const first = await api.signIn("verifier@example.test", "synthetic password");
  assert.deepEqual(Object.keys(first), ["token", "expiresAt"]);
  assert.equal((await api.factors(first))[0].id, factor);
  const stepped = await api.stepUp(first, factor, "123456");
  await api.checkAccess(stepped);
  await api.signOut(stepped);
  assert.deepEqual(calls.map(({ path }) => path), [
    "/api/auth/v1/token?grant_type=password", "/api/auth/v1/user", `/api/auth/v1/factors/${factor}/challenge`,
    `/api/auth/v1/factors/${factor}/verify`, "/api/rest/v1/rpc/sm_staff_review_access", "/api/auth/v1/logout?scope=local",
  ]);
  assert.deepEqual(JSON.parse(calls[3].body), { challenge_id: "challenge", code: "123456" });
  assert.equal(calls[4].headers.get("Authorization"), "Bearer stepped");
  assert.ok(calls.every((call) => call.credentials === "omit" && call.redirect === "error" && call.cache === "no-store"));
});

test("review transitions carry server version, exact outcome and constrained reason", async () => {
  const review = { review_id: "review", profile_id: "profile", profile_version: 4 };
  const { api, calls } = transport([Response.json([]), Response.json(review), Response.json(review), Response.json({ profile_status: "correction_required" })]);
  assert.deepEqual(await api.reviews(principal), []);
  await api.claim(principal);
  const detail = await api.detail(principal, "review");
  assert.equal((await api.decide(principal, detail, "correction_required", "policy_consent")).profile_status, "correction_required");
  assert.deepEqual(JSON.parse(calls[2].body), { p_review: "review" });
  assert.deepEqual(JSON.parse(calls[3].body), { p_review: "review", p_version: 4, p_decision: "correction_required", p_reason: "policy_consent" });
});

test("denied scope, expired sessions, invalid factor data and conflicts fail closed", async () => {
  const { api, calls } = transport([Response.json({ can_review: false }), Response.json({ code: "40001", message: "private internal detail" }, { status: 500 })]);
  await assert.rejects(api.checkAccess(principal), { code: "42501" });
  await assert.rejects(api.reviews({ ...principal, expiresAt: 0 }), { status: 401 });
  await assert.rejects(api.stepUp(principal, "../logout", "123456"), { status: 400 });
  await assert.rejects(api.claim(principal), (error) => error instanceof RequestError && error.code === "40001" && !error.message.includes("private"));
  assert.equal(calls.length, 2);
});

test("staff photos use the exact normalized object and matching decision RPC", async () => {
  const approvedPhoto = { ...pendingPhoto, status: "approved" };
  const { api, calls } = transport([
    Response.json([pendingPhoto]), new Response(jpeg, { headers: { "Content-Type": "image/jpeg" } }), Response.json(approvedPhoto),
  ]);
  const [photo] = await api.reviewPhotos(principal, factor);
  const preview = await api.reviewPhoto(principal, photo, new AbortController().signal);
  assert.equal(preview.type, "image/jpeg");
  assert.deepEqual(new Uint8Array(await preview.arrayBuffer()), jpeg);
  assert.equal(calls[1].path, `/api/storage/v1/object/authenticated/profile-media/${photo.download_path}`);
  assert.equal(calls[1].headers.Authorization, "Bearer synthetic-token");
  assert.equal(calls[1].headers.Accept, "image/jpeg");
  assert.equal(calls[1].cache, "no-store");
  assert.equal(calls[1].credentials, "omit");
  assert.equal(calls[1].redirect, "error");
  assert.deepEqual(await api.moderatePhoto(principal, factor, photo, "approve"), approvedPhoto);
  assert.deepEqual(JSON.parse(calls[2].body), { p_review: factor, p_photo: photoId, p_decision: "approve" });
});

test("staff photo transport rejects tampered keys before fetching any object", async () => {
  const badPath = { ...pendingPhoto, download_path: `member-photo/${photoId}/incoming.jpg` };
  const { api, calls } = transport([Response.json([badPath])]);
  await assert.rejects(api.reviewPhotos(principal, factor), { status: 502 });
  for (const key of [badPath.download_path, `member-photo/${factor}/normalized.jpg`, `${pendingPhoto.download_path}?signed=x`, "/object/public/image"]) {
    await assert.rejects(api.reviewPhoto(principal, { ...pendingPhoto, download_path: key }, new AbortController().signal), { status: 502 });
  }
  await assert.rejects(api.reviewPhoto(principal, { ...pendingPhoto, status: "rejected", download_path: null }, new AbortController().signal), { status: 400 });
  assert.equal(calls.length, 1);
});

test("staff photo transport rejects incorrect media and enforces the byte cap while streaming", async () => {
  const jpegHeaders = { "Content-Type": "image/jpeg" };
  const { api } = transport([
    new Response(jpeg, { headers: { "Content-Type": "text/html" } }),
    new Response(new Uint8Array(2 * 1024 * 1024 + 1), { headers: jpegHeaders }),
    new Response(new Uint8Array([255, 216, 0, 0]), { headers: jpegHeaders }),
    new Response(jpeg, { headers: { ...jpegHeaders, "Content-Length": "1024" } }),
  ]);
  const signal = new AbortController().signal;
  for (let attempt = 0; attempt < 4; attempt++) {
    await assert.rejects(api.reviewPhoto(principal, pendingPhoto, signal), { status: 502 });
  }
});
