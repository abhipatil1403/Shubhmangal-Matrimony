import { createHmac, randomBytes, randomUUID } from "node:crypto";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { setTimeout as delay } from "node:timers/promises";

const require = createRequire(new URL("../../web-staff/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const database = process.env.FOUNDER_SMOKE_DB ?? "";
const site = "http://127.0.0.1:4177";
function origin(variable, fallback) {
  const port = Number(process.env[variable] ?? fallback);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error("Expected a local fixture port.");
  return `http://127.0.0.1:${port}`;
}
const auth = origin("FOUNDER_SMOKE_AUTH_PORT", 55431);
const mail = origin("FOUNDER_SMOKE_MAIL_PORT", 55434);
const rest = origin("FOUNDER_SMOKE_REST_PORT", 55436);
const suffix = randomBytes(5).toString("hex");
const testEnquiries = process.env.FOUNDER_SMOKE_ENQUIRIES === "1";
let stage = "fixture arguments";
let browser;

class SmokeFailure extends Error {}

function check(condition, detail = "") {
  if (!condition) throw new SmokeFailure(`Founder browser smoke failed during ${stage}.${detail ? ` ${detail}` : ""}`);
}

function sql(input) {
  const result = spawnSync("docker", ["exec", "-i", database, "psql", "-Xqw", "-v", "ON_ERROR_STOP=1",
    "-h", "127.0.0.1", "-U", "postgres", "-d", "shubhmangal_m02_test"], { input, timeout: 30_000, windowsHide: true });
  check(result.status === 0);
}

async function request(origin, endpoint, body, token) {
  const response = await fetch(`${origin}${endpoint}`, {
    method: body ? "POST" : "GET",
    headers: { ...(body ? { "Content-Type": "application/json" } : {}), ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    redirect: "manual",
    signal: AbortSignal.timeout(8_000),
  });
  return [response, await response.json().catch(() => null)];
}

async function ok(origin, endpoint, body, token, action = "Request") {
  const [response, data] = await request(origin, endpoint, body, token);
  check(response.ok, `${action} returned HTTP ${response.status}.`);
  return data;
}

function totp(secret, window) {
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  let bits = 0;
  let accumulator = 0;
  const bytes = [];
  for (const symbol of secret.replaceAll("=", "").toUpperCase()) {
    check(alphabet.includes(symbol));
    accumulator = (accumulator << 5) | alphabet.indexOf(symbol);
    bits += 5;
    if (bits >= 8) { bits -= 8; bytes.push((accumulator >>> bits) & 255); }
  }
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(window));
  const hash = createHmac("sha1", Buffer.from(bytes)).update(counter).digest();
  return String((hash.readUInt32BE(hash.at(-1) & 15) & 0x7fffffff) % 1_000_000).padStart(6, "0");
}

async function account(name) {
  const email = `${name}-${suffix}@example.test`;
  const password = randomBytes(20).toString("base64url");
  await ok(auth, "/signup", { email, password }, undefined, "Synthetic signup");
  let message;
  for (let attempt = 0; attempt < 35 && !message; attempt++) {
    const { messages } = await ok(mail, "/api/v1/messages", undefined, undefined, "Mailpit inbox");
    message = messages.find((entry) => entry.To.some((address) => address.Address === email));
    if (!message) await delay(200);
  }
  check(message, "Synthetic confirmation email did not arrive.");
  const content = await ok(mail, `/api/v1/message/${message.ID}`);
  const links = (content.HTML + " " + content.Text).replaceAll("&amp;", "&").match(/https?:\/\/[^\s<>"']+/g) ?? [];
  const verification = links.map((link) => new URL(link)).find((url) => url.origin === auth && url.pathname === "/verify");
  check(verification, "Mailpit did not contain a local confirmation link.");
  const [confirmation] = await request(auth, verification.pathname + verification.search);
  check(confirmation.status === 302 || confirmation.status === 303, `Email confirmation returned HTTP ${confirmation.status}.`);
  const token = await ok(auth, "/token?grant_type=password", { email, password }, undefined, "Password sign-in");
  check(/^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i.test(token.user.id));
  const factor = await ok(auth, "/factors", { factor_type: "totp", friendly_name: "Synthetic test factor" }, token.access_token, "TOTP enrollment");
  const endpoint = `/factors/${factor.id}`;
  const challenge = await ok(auth, `${endpoint}/challenge`, {}, token.access_token, "TOTP challenge");
  const window = Math.floor(Date.now() / 30_000);
  const verified = await ok(auth, `${endpoint}/verify`, { challenge_id: challenge.id, code: totp(factor.totp.secret, window) }, token.access_token, "TOTP verification");
  return { email, password, id: token.user.id, token: token.access_token, verified: verified.access_token, secret: factor.totp.secret, window };
}

try {
  check(/^sm-auth-[a-f0-9]{10}-db$/.test(database));
  const portBinding = spawnSync("docker", ["port", database], { encoding: "utf8", timeout: 10_000, windowsHide: true });
  check(portBinding.status === 0 && !portBinding.stdout.trim());
  stage = "candidate install";
  sql(readFileSync(new URL("../../../supabase/candidates/20261217000600_founder_staff.sql", import.meta.url), "utf8"));
  if (testEnquiries) {
    sql(readFileSync(new URL("../../../supabase/candidates/20261217000800_public_enquiries.sql", import.meta.url), "utf8"));
    sql(readFileSync(new URL("../../../supabase/candidates/20261217001000_founder_enquiries.sql", import.meta.url), "utf8"));
  }
  sql("NOTIFY pgrst, 'reload schema';");

  stage = "confirmed founder account and TOTP enrollment";
  const founder = await account("founder");
  stage = "confirmed reviewer account and TOTP enrollment";
  const reviewer = await account("verifier");
  stage = "synthetic founder and staff provisioning";
  sql(`INSERT INTO security.founder_operators (account_id) VALUES ('${founder.id}');
       INSERT INTO security.staff_review_roster (account_id) VALUES ('${reviewer.id}');
       INSERT INTO security.roles (code) VALUES ('verifier') ON CONFLICT (code) DO NOTHING;
       INSERT INTO security.permissions (code) VALUES ('profile_review') ON CONFLICT (code) DO NOTHING;
       INSERT INTO security.role_permissions (role_id, permission_id)
       SELECT r.id, p.id FROM security.roles r, security.permissions p WHERE r.code = 'verifier' AND p.code = 'profile_review'
       ON CONFLICT DO NOTHING;`);

  stage = "password-only and non-founder access denial";
  for (const token of [founder.token, reviewer.verified]) {
    const [denied] = await request(rest, "/rpc/sm_founder_review_staff", {}, token);
    check(denied.status === 403);
  }

  stage = "browser founder sign-in and verification";
  browser = await chromium.launch({ executablePath: process.env.FOUNDER_BROWSER_PATH, headless: true });
  const page = await browser.newPage({ viewport: { width: 1280, height: 850 } });
  await page.goto(site, { waitUntil: "networkidle" });
  await page.getByLabel("Email").fill(founder.email);
  await page.getByLabel("Password").fill(founder.password);
  await page.getByRole("button", { name: "Continue to verification" }).click();
  await page.getByRole("heading", { name: "Verify your identity" }).waitFor();
  while (Math.floor(Date.now() / 30_000) <= founder.window) await delay(250);
  await page.getByLabel("Authenticator code").fill(totp(founder.secret, Math.floor(Date.now() / 30_000)));
  await page.getByRole("button", { name: "Verify and open console" }).click();
  await page.getByRole("heading", { name: "Staff access" }).waitFor();
  check(await page.getByRole("listitem").count() === 1);
  check((await page.getByRole("listitem").innerText()).includes(reviewer.email));

  stage = "browser grant and revoke with the same staff token";
  await page.getByRole("button", { name: "Grant access" }).click();
  check(await page.getByText(reviewer.id, { exact: true }).isVisible());
  await page.getByRole("button", { name: "Confirm grant" }).click();
  await page.getByText("Profile review access granted.").waitFor();
  check((await ok(rest, "/rpc/sm_staff_review_access", {}, reviewer.verified)).can_review === true);
  await page.getByRole("button", { name: "Revoke access" }).click();
  await page.getByRole("button", { name: "Confirm revocation" }).click();
  await page.getByText("Profile review access revoked.").waitFor();
  const [denied] = await request(rest, "/rpc/sm_staff_review_access", {}, reviewer.verified);
  check(denied.status === 403);

  if (testEnquiries) {
    stage = "public intake and scoped queue summaries";
    const email = `founder-enquiry-${suffix}@example.test`;
    const privateMessage = "Synthetic enquiry body for the private triage browser test.";
    sql(`BEGIN;
         SET LOCAL ROLE service_role;
         SELECT set_config('request.jwt.claims','{"role":"service_role","iss":"shubhmangal-public-enquiry-fixture"}',true);
         SELECT public.sm_submit_public_enquiry('${randomUUID()}', '${email}', 'Synthetic Enquirer', 'privacy',
             '${privateMessage}', 'public-enquiry-1');
         COMMIT;`);
    const cursor = { p_before_time: null, p_before_id: null };
    for (const token of [founder.token, reviewer.verified]) {
      const [deniedQueue] = await request(rest, "/rpc/sm_founder_enquiry_queue", cursor, token);
      check(deniedQueue.status === 403);
    }
    const [summary] = await ok(rest, "/rpc/sm_founder_enquiry_queue", cursor, founder.verified);
    check(Object.keys(summary).length === 4 && summary.topic === "privacy" && summary.status === "new");
    await page.getByRole("button", { name: "Public enquiries" }).click();
    await page.getByRole("heading", { name: "Public enquiries" }).waitFor();
    check(await page.getByText(email, { exact: true }).count() === 0);
    check(await page.getByText(privateMessage, { exact: true }).count() === 0);
    await page.getByRole("button", { name: "Open enquiry" }).click();
    await page.getByText(privateMessage, { exact: true }).waitFor();
    check(await page.getByText(email, { exact: true }).isVisible());

    stage = "concurrent triage state and persistent decision";
    await ok(rest, "/rpc/sm_set_founder_enquiry_status", {
      p_lead: summary.lead_id, p_version: 1, p_expected_status: "new", p_status: "closed",
    }, founder.verified);
    await page.getByRole("button", { name: "Mark do not contact" }).click();
    await page.getByRole("button", { name: "Confirm decision" }).click();
    await page.getByText("This enquiry changed or is unavailable. Refresh the queue before continuing.", { exact: true }).waitFor();
    await page.getByRole("button", { name: "Refresh queue" }).click();
    await page.getByText(/· Closed$/).waitFor();
    await page.getByRole("button", { name: "Open enquiry" }).click();
    await page.getByRole("button", { name: "Mark do not contact" }).click();
    await page.getByRole("button", { name: "Confirm decision" }).click();
    await page.getByText("Enquiry marked do not contact.").waitFor();
    const [detail] = await ok(rest, "/rpc/sm_read_founder_enquiry", { p_lead: summary.lead_id }, founder.verified);
    check(detail.status === "do_not_contact" && detail.triage_version === 3);
    console.log("Founder enquiry browser smoke passed private scope, stale decision handling and persisted status.");
  }

  stage = "mobile layout and sign-out";
  await page.setViewportSize({ width: 390, height: 844 });
  check(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
  await page.getByRole("button", { name: "Sign out" }).click();
  await page.getByRole("heading", { name: "Founder sign-in" }).waitFor();
  check(await page.getByRole("listitem").count() === 0);
  console.log("Founder browser smoke passed password, TOTP, scoped roster, grant, revoke, existing token denial and sign-out.");
} catch (failure) {
  console.error(failure instanceof SmokeFailure ? failure.message : `Founder browser smoke failed during ${stage}.`);
  process.exitCode = 1;
} finally {
  await browser?.close();
}
