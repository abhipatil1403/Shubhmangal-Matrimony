import { createHmac, randomBytes, randomUUID } from "node:crypto";
import { spawnSync } from "node:child_process";
import { mkdir, mkdtemp, readdir, rmdir, unlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";

const photoMode = process.env.STAFF_SMOKE_PHOTOS === "1";
const sitePort = photoMode ? 4176 : 4175;
const requestTimeout = photoMode ? 25_000 : 6_000;
const ports = photoMode ? { auth: 55461, mail: 55464, rest: 55466, storage: 55457 } : { auth: 55431, mail: 55434, rest: 55436 };
const site = `http://127.0.0.1:${sitePort}`;
const auth = `http://127.0.0.1:${ports.auth}`;
const mail = `http://127.0.0.1:${ports.mail}`;
const rest = `http://127.0.0.1:${ports.rest}`;
const database = process.env.STAFF_SMOKE_DB ?? "";
const suffix = randomBytes(5).toString("hex");
const fixture = { terms: randomUUID(), privacy: randomUUID(), state: randomUUID(), district: randomUUID(), city: randomUUID() };
let step = "check fixture arguments";
let browser;

class FixtureError extends Error {}

function check(condition, message) {
  if (!condition) throw new FixtureError(message);
}

function runDocker(args, input) {
  const result = spawnSync("docker", args, { input, encoding: "utf8", timeout: 15_000, windowsHide: true });
  check(result.status === 0, "Disposable Docker command failed");
  return result.stdout.trim();
}

function sql(statement) {
  return runDocker(["exec", "-i", database, "psql", "-XAtqw", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1", "-U", "postgres", "-d", "shubhmangal_m02_test"], statement);
}

async function request(origin, path, body, token) {
  const response = await fetch(`${origin}${path}`, {
    method: body === undefined ? "GET" : "POST",
    headers: { ...(body === undefined ? {} : { "Content-Type": "application/json" }), ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
    redirect: "manual",
    signal: AbortSignal.timeout(requestTimeout),
  });
  const result = await response.json().catch(() => null);
  return [response, result];
}

async function ok(origin, path, body, token) {
  const [response, result] = await request(origin, path, body, token);
  check(response.ok, `An isolated HTTP response returned ${response.status}`);
  return result;
}

const rpc = (name, body, token) => ok(rest, `/rpc/${name}`, body, token);

function totp(secret, window = Math.floor(Date.now() / 30_000)) {
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  const bytes = [];
  let bits = 0;
  let accumulator = 0;
  for (const symbol of secret.replaceAll("=", "").toUpperCase()) {
    const index = alphabet.indexOf(symbol);
    check(index >= 0, "TOTP secret was malformed");
    accumulator = (accumulator << 5) | index;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes.push((accumulator >>> bits) & 255);
    }
  }
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(window));
  const digest = createHmac("sha1", Buffer.from(bytes)).update(counter).digest();
  const offset = digest.at(-1) & 15;
  return String((digest.readUInt32BE(offset) & 0x7fffffff) % 1_000_000).padStart(6, "0");
}

async function account(name) {
  const email = `${name}-${suffix}@example.test`;
  const password = randomBytes(20).toString("base64url");
  await ok(auth, "/signup", { email, password });
  let message;
  for (let attempt = 0; attempt < 20 && !message; attempt++) {
    const { messages } = await ok(mail, "/api/v1/messages");
    message = messages.find((entry) => entry.To.some((recipient) => recipient.Address === email));
    if (!message) await delay(200);
  }
  check(message, "Confirmation email did not arrive");
  const content = await ok(mail, `/api/v1/message/${message.ID}`);
  const links = (content.HTML + " " + content.Text).replaceAll("&amp;", "&").match(/https?:\/\/[^\s<>"']+/g) ?? [];
  const link = links.map((value) => new URL(value)).find((url) => url.origin === auth && url.pathname === "/verify");
  check(link, "Confirmation link was missing");
  const [confirmation] = await request(auth, link.pathname + link.search);
  check(confirmation.status === 302 || confirmation.status === 303, "Confirmation did not redirect");
  const session = await ok(auth, "/token?grant_type=password", { email, password });
  check(/^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/.test(session.user.id), "Fixture account ID was malformed");
  return { email, password, id: session.user.id, token: session.access_token };
}

async function enroll(user) {
  const factor = await ok(auth, "/factors", { factor_type: "totp", friendly_name: "Synthetic workspace factor" }, user.token);
  const endpoint = `/factors/${factor.id}`;
  const challenge = await ok(auth, `${endpoint}/challenge`, {}, user.token);
  const window = Math.floor(Date.now() / 30_000);
  await ok(auth, `${endpoint}/verify`, { challenge_id: challenge.id, code: totp(factor.totp.secret, window) }, user.token);
  return { secret: factor.totp.secret, window };
}

async function syntheticJpeg() {
  const codec = fileURLToPath(new URL("../../../tools/photo-worker/NormalizePhoto.java", import.meta.url));
  const fixtureCode = fileURLToPath(new URL("../../../tools/photo-worker/NormalizePhotoTest.java", import.meta.url));
  const build = await mkdtemp(join(tmpdir(), "staff-photo-browser-"));
  try {
    const compile = spawnSync("javac", ["--release", "17", "-d", build, codec, fixtureCode], { timeout: 30_000, windowsHide: true });
    check(compile.status === 0, "The JDK 17 synthetic JPEG test helper did not compile");
    const output = spawnSync("java", ["-Djava.awt.headless=true", "-cp", build, "NormalizePhotoTest", "--fixture"], { timeout: 15_000, windowsHide: true });
    check(output.status === 0 && output.stdout.length > 0, "The synthetic JPEG helper failed");
    return output.stdout;
  } finally {
    for (const file of await readdir(build)) await unlink(join(build, file));
    await rmdir(build);
  }
}

async function uploadSyntheticPhotos(member, profile) {
  step = "generate synthetic JPEG bytes";
  const bytes = await syntheticJpeg();
  for (const slot of [0, 1]) {
    step = "reserve a synthetic private photo upload";
    const reservation = await rpc("sm_reserve_member_photo", { p_profile: profile, p_slot: slot, p_request: randomUUID() }, member.token);
    check(reservation.bucket === "profile-media" && /^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/.test(reservation.photo_id) &&
      reservation.upload_path === `member-photo/${reservation.photo_id}/incoming.jpg`, "Unexpected synthetic upload reservation");
    step = "write a synthetic JPEG through isolated Storage";
    const upload = await fetch(`http://127.0.0.1:${ports.storage}/object/profile-media/${reservation.upload_path}`, {
      method: "POST", body: bytes, redirect: "error", signal: AbortSignal.timeout(requestTimeout),
      headers: { "Content-Type": "image/jpeg", "x-upsert": "false", Authorization: `Bearer ${member.token}` },
    });
    check(upload.ok, `Synthetic photo upload returned ${upload.status}`);
    step = "finalize a synthetic private upload";
    await rpc("sm_finalize_member_photo", { p_photo: reservation.photo_id }, member.token);
  }
  step = "wait for isolated worker normalization";
  const deadline = Date.now() + 45_000;
  while (Date.now() < deadline) {
    const photos = await rpc("sm_member_photos", { p_profile: profile }, member.token);
    if (photos.length === 2 && photos.every((photo) => photo.status === "pending")) return;
    await delay(500);
  }
  check(false, "Photo worker did not finish normalizing both synthetic uploads");
}

async function submit(member, displayName) {
  const profile = await rpc("sm_save_member_draft", {
    p_profile: null, p_version: null, p_display_name: displayName, p_birth_date: "1990-02-02", p_about: "Synthetic browser review fixture.",
  }, member.token);
  const language = sql("SELECT id FROM catalog.languages WHERE code = 'mr';");
  const version = await rpc("sm_save_member_onboarding_basics", {
    p_profile: profile, p_version: 1, p_gender: "female", p_marital: "never_married",
    p_language: language, p_city: fixture.city, p_height: null,
  }, member.token);
  for (const policy of [fixture.terms, fixture.privacy]) {
    await rpc("sm_accept_member_policy", { p_profile: profile, p_policy: policy }, member.token);
  }
  const declaration = await rpc("sm_member_community_declaration", { p_profile: profile }, member.token);
  await rpc("sm_record_member_community_declaration", {
    p_profile: profile, p_declaration_version: declaration.declaration_version, p_declared: true,
  }, member.token);
  if (photoMode) await uploadSyntheticPhotos(member, profile);
  step = "submit the synthetic profile for staff review";
  await rpc("sm_submit_member_profile", { p_profile: profile, p_version: version }, member.token);
  return profile;
}

async function enter(page, user, factor) {
  await page.goto(site);
  await page.getByLabel("Work email").fill(user.email);
  await page.getByLabel("Password", { exact: true }).fill(user.password);
  await page.getByRole("button", { name: "Continue", exact: true }).click();
  const code = page.getByLabel("Authenticator code");
  await code.waitFor();
  if (Math.floor(Date.now() / 30_000) === factor.window) await delay(30_500 - (Date.now() % 30_000));
  await code.fill(totp(factor.secret));
  await page.getByRole("button", { name: "Verify and continue" }).click();
}

try {
  const databaseName = photoMode ? /^sm-photo-[\da-f]{10}-db$/ : /^sm-auth-[\da-f]{10}-db$/;
  check(databaseName.test(database), "Require an exact disposable fixture database name");
  const prefix = database.slice(0, -3);
  check(runDocker(["port", `${prefix}-api`, "9999"]) === `127.0.0.1:${ports.auth}`, "Fixture Auth port mismatch");
  check(runDocker(["port", `${prefix}-mail`, "8025"]) === `127.0.0.1:${ports.mail}`, "Fixture Mailpit port mismatch");
  check(runDocker(["port", `${prefix}-rest`, "3000"]) === `127.0.0.1:${ports.rest}`, "Fixture REST port mismatch");
  if (photoMode) {
    check(runDocker(["port", `${prefix}-storage`, "5000"]) === `127.0.0.1:${ports.storage}`, "Fixture Storage port mismatch");
  }
  check(sql("SELECT count(*) FROM matrimony.matrimonial_profiles WHERE status IN ('submitted', 'under_review');") === "0", "Use a fresh disposable review queue");

  step = "create and confirm synthetic accounts";
  const member = await account("member");
  const reviewer = await account("reviewer");
  const other = await account("non-reviewer");

  step = "provision isolated catalog and verifier permission";
  sql(`BEGIN;
    INSERT INTO security.permissions (code) VALUES ('profile_review') ON CONFLICT DO NOTHING;
    INSERT INTO security.role_permissions (role_id, permission_id)
      SELECT r.id, p.id FROM security.roles r CROSS JOIN security.permissions p
      WHERE r.code = 'verifier' AND p.code = 'profile_review' ON CONFLICT DO NOTHING;
    INSERT INTO security.role_assignments (account_id, role_id)
      SELECT '${reviewer.id}', id FROM security.roles WHERE code = 'verifier';
    INSERT INTO catalog.states (id, country_id, name)
      SELECT '${fixture.state}', id, 'Workspace state ${suffix}' FROM catalog.countries WHERE code = 'IN';
    INSERT INTO catalog.districts (id, state_id, name) VALUES ('${fixture.district}', '${fixture.state}', 'Workspace district');
    INSERT INTO catalog.cities (id, district_id, name) VALUES ('${fixture.city}', '${fixture.district}', 'Workspace city');
    INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
      VALUES ('${fixture.terms}', 'terms', '${suffix}', 'https://example.test/terms', repeat('a', 64), now()),
             ('${fixture.privacy}', 'privacy', '${suffix}', 'https://example.test/privacy', repeat('b', 64), now());
    COMMIT;`);

  step = "reject password-only staff entry and enroll local TOTP";
  const [aal1, denial] = await request(rest, "/rpc/sm_staff_review_access", {}, reviewer.token);
  check(aal1.status === 403 && denial.code === "42501", "Password-only reviewer reached the workspace");
  const reviewerFactor = await enroll(reviewer);
  const otherFactor = await enroll(other);

  step = "submit member profile using the real member RPCs";
  const name = "Synthetic review member";
  const profile = await submit(member, name);
  check(/^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/.test(profile), "Fixture profile ID was malformed");

  step = "deny a browser session with TOTP and no review scope";
  browser = await chromium.launch({ executablePath: process.env.STAFF_SMOKE_BROWSER, headless: true });
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  page.setDefaultTimeout(photoMode ? 25_000 : 12_000);
  await enter(page, other, otherFactor);
  const alert = page.getByRole("alert");
  await alert.waitFor();
  check((await alert.textContent()).includes("does not have access"), "Wrong-role staff denial was not reported");

  step = "enter scoped browser workspace and request a correction";
  await enter(page, reviewer, reviewerFactor);
  await page.getByRole("heading", { name: "Profile reviews" }).waitFor();
  await page.getByRole("button", { name: "Claim next profile" }).click();
  await page.getByRole("heading", { name, exact: true }).waitFor();
  const reason = photoMode ? "profile_information" : "profile_photograph";
  if (photoMode) {
    step = "view and reject the second authorized normalized photograph";
    const second = page.locator(".photo-item").filter({ hasText: "Photograph 2" });
    await second.getByRole("button", { name: "View photograph" }).click();
    await page.waitForFunction(() => Array.from(document.querySelectorAll(".photo-preview img")).some((img) => img.naturalWidth > 0));
    check((await second.getByRole("img").getAttribute("src")).startsWith("blob:"), "Staff photo preview did not use an in-memory URL");
    if (process.env.STAFF_SMOKE_SCREENSHOTS === "1") {
      await mkdir("test-results", { recursive: true });
      await second.screenshot({ path: "test-results/staff-photo-preview.png" });
    }
    await second.getByRole("button", { name: "Reject photograph" }).click();
    await page.getByText("Photograph rejected.", { exact: true }).waitFor();
    await second.getByText("Rejected", { exact: true }).waitFor();
    check(await second.getByRole("img").count() === 0, "Rejected photograph remained visible");
  }
  await page.getByLabel("Correction reason").selectOption(reason);
  await page.getByRole("button", { name: "Send correction request" }).click();
  await page.getByText("Correction requested. The review is closed.", { exact: true }).waitFor();
  let outcome = await rpc("sm_member_review_outcome", { p_profile: profile }, member.token);
  check(outcome.profile_status === "correction_required" && outcome.reason === reason, "Member could not read own correction outcome");

  step = "resubmit and activate the corrected profile through the browser";
  if (!photoMode) {
    const media = randomUUID();
    sql(`BEGIN;
    INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, moderation_status)
      VALUES ('${media}', '${member.id}', 'profile-media', 'synthetic/${suffix}.jpg', 'image/jpeg', 40, 'approved');
    INSERT INTO media.profile_photos (profile_id, media_asset_id, display_order, is_primary, status)
      VALUES ('${profile}', '${media}', 1, true, 'approved');
    INSERT INTO storage.objects (bucket_id, name) VALUES ('profile-media', 'synthetic/${suffix}.jpg');
    COMMIT;`);
  }
  await rpc("sm_submit_member_profile", { p_profile: profile, p_version: outcome.profile_version }, member.token);
  await page.getByRole("button", { name: "Claim next profile" }).click();
  await page.getByRole("heading", { name, exact: true }).waitFor();
  if (photoMode) {
    step = "preview and approve the primary photograph after resubmission";
    const primary = page.locator(".photo-item").filter({ hasText: "Primary photograph" });
    await primary.getByRole("button", { name: "View photograph" }).click();
    await page.waitForFunction(() => Array.from(document.querySelectorAll(".photo-preview img")).some((img) => img.naturalWidth > 0));
    const url = await primary.getByRole("img").getAttribute("src");
    await primary.getByRole("button", { name: "Close preview" }).click();
    check(await page.evaluate((blob) => fetch(blob).then(() => false, () => true), url), "Closed preview blob remained readable");
    await primary.getByRole("button", { name: "View photograph" }).click();
    await primary.getByRole("button", { name: "Approve photograph" }).click();
    await page.getByText("Photograph approved.", { exact: true }).waitFor();
    const memberPhotos = await rpc("sm_member_photos", { p_profile: profile }, member.token);
    check(memberPhotos.some((photo) => photo.slot === 0 && photo.status === "approved") &&
      memberPhotos.some((photo) => photo.slot === 1 && photo.status === "rejected"), "Member could not read recorded photo decisions");
  }
  if (process.env.STAFF_SMOKE_SCREENSHOTS === "1") {
    await mkdir("test-results", { recursive: true });
    await page.screenshot({ path: "test-results/review-desktop.png" });
    await page.setViewportSize({ width: 390, height: 844 });
    await page.screenshot({ path: "test-results/review-narrow.png", fullPage: true });
    await page.setViewportSize({ width: 1280, height: 900 });
  }
  await page.getByLabel("Outcome").selectOption("approve");
  await page.getByRole("button", { name: "Approve and activate", exact: true }).click();
  await page.getByText("Profile approved and activated.", { exact: true }).waitFor();
  outcome = await rpc("sm_member_review_outcome", { p_profile: profile }, member.token);
  check(outcome.profile_status === "active", "Member could not read its active outcome");

  step = "verify memory-only browser session";
  check(await page.evaluate(() => localStorage.length === 0 && sessionStorage.length === 0 && document.cookie === ""), "Browser retained workspace credentials");
  await page.reload();
  await page.getByRole("heading", { name: "Sign in", exact: true }).waitFor();
  console.log("Staff browser smoke passed: AAL1 and wrong-role denial, TOTP access, real correction and activation, member outcomes and memory-only session.");
  if (photoMode) console.log("Staff photo smoke passed: real private upload, worker normalization, memory-only display and revocation, moderation and member-visible photo results.");
} catch (error) {
  const reason = error instanceof FixtureError ? error.message : error.name === "TimeoutError" ?
    "The isolated request or browser action timed out." : "Check local fixture setup and browser outcomes.";
  console.error(`Staff browser smoke failed during ${step}. ${reason}`);
  process.exitCode = 1;
} finally {
  await browser?.close();
}
