import { useEffect, useRef, useState } from "react";
import type { FormEvent } from "react";
import { createRoot } from "react-dom/client";
import { founderApi, RequestError } from "./api.ts";
import type { Factor, Session, StaffAccess } from "./api.ts";
import "./style.css";

const api = founderApi();
type Screen = "sign-in" | "totp" | "staff";

function App() {
  const [screen, setScreen] = useState<Screen>("sign-in");
  const [factors, setFactors] = useState<Factor[]>([]);
  const [staff, setStaff] = useState<StaffAccess[]>([]);
  const [selected, setSelected] = useState<StaffAccess | null>(null);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  const session = useRef<Session | null>(null);
  const timer = useRef<number>(undefined);
  const generation = useRef(0);
  const pending = useRef(false);
  const heading = useRef<HTMLHeadingElement>(null);
  const confirmHeading = useRef<HTMLHeadingElement>(null);
  const refreshButton = useRef<HTMLButtonElement>(null);

  function clear() {
    window.clearTimeout(timer.current);
    generation.current++;
    session.current = null;
    pending.current = false;
    setBusy(false);
    setScreen("sign-in");
    setFactors([]);
    setStaff([]);
    setSelected(null);
    setError("");
    setNotice("");
  }

  useEffect(() => {
    window.addEventListener("pagehide", clear);
    return () => {
      window.removeEventListener("pagehide", clear);
      window.clearTimeout(timer.current);
    };
  }, []);
  useEffect(() => { heading.current?.focus(); }, [screen]);
  useEffect(() => { if (selected) confirmHeading.current?.focus(); }, [selected]);

  function remember(active: Session) {
    window.clearTimeout(timer.current);
    session.current = active;
    timer.current = window.setTimeout(() => {
      clear();
      setError("Your session ended. Sign in again to continue.");
    }, Math.max(0, active.expiresAt - Date.now()));
  }

  async function perform(operation: "sign-in" | "verify" | "roster", run: (current: () => boolean) => Promise<void>) {
    if (pending.current) return;
    const started = generation.current;
    const current = () => generation.current === started;
    pending.current = true;
    setBusy(true);
    setError("");
    setNotice("");
    try {
      await run(current);
    } catch (failure) {
      if (!current()) return;
      if (failure instanceof RequestError) {
        if (failure.code === "42501" || failure.status === 403 || (failure.status === 401 && operation === "roster")) {
          const former = session.current;
          clear();
          if (former) void api.signOut(former).catch(() => undefined);
          setError("Founder access could not be verified. Sign in with an authorized account.");
        } else if (failure.code === "40001") {
          setSelected(null);
          setError("This assignment changed. Refresh staff access before making another change.");
        } else if (failure.code === "55000") {
          setError("Verification access needs an operator review. No change was saved.");
        } else if (failure.status === 429) {
          setError("Too many requests. Wait before trying again.");
        } else if (operation === "sign-in" && failure.status < 500) {
          setError("Sign-in failed. Check your email and password.");
        } else if (operation === "verify" && failure.status < 500) {
          setError("Enter a current code from your authenticator.");
        } else {
          setError("The request could not be completed. Try again.");
        }
      } else {
        setError("The service could not be reached. Check your connection and try again.");
      }
    } finally {
      if (current()) {
        pending.current = false;
        setBusy(false);
      }
    }
  }

  function signIn(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const values = new FormData(form);
    form.reset();
    void perform("sign-in", async (current) => {
      const active = await api.signIn(String(values.get("email")).trim(), String(values.get("password")));
      if (!current()) return;
      remember(active);
      const enrolled = await api.factors(active);
      if (!current()) return;
      if (!enrolled.length) {
        clear();
        void api.signOut(active).catch(() => undefined);
        setError("A verified authenticator is required. Complete founder setup before signing in.");
        return;
      }
      setFactors(enrolled);
      setScreen("totp");
    });
  }

  function verify(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const values = new FormData(form);
    form.reset();
    const active = session.current;
    if (!active) return;
    void perform("verify", async (current) => {
      const upgraded = await api.stepUp(active, String(values.get("factor")), String(values.get("code")));
      if (!current()) return;
      remember(upgraded);
      const rows = await api.roster(upgraded);
      if (!current()) return;
      setStaff(rows);
      setScreen("staff");
    });
  }

  function refresh() {
    const active = session.current;
    if (!active) return;
    setSelected(null);
    void perform("roster", async (current) => {
      const rows = await api.roster(active);
      if (current()) setStaff(rows);
    });
  }

  function save() {
    const active = session.current;
    if (!active || !selected) return;
    const account = selected;
    void perform("roster", async (current) => {
      const [change] = await api.updateAccess(active, account);
      if (!current()) return;
      setStaff((rows) => rows.flatMap((row) => row.account_id === account.account_id ? (change ? [change] : []) : [row]));
      setSelected(null);
      setNotice(account.assigned ? "Profile review access revoked." : "Profile review access granted.");
      refreshButton.current?.focus();
    });
  }

  async function signOut() {
    const active = session.current;
    clear();
    const started = generation.current;
    try {
      if (active) await api.signOut(active);
    } catch {
      if (generation.current === started) setNotice("Signed out here. Server sign-out could not be confirmed.");
    }
  }

  return <div className="layout">
    <header className="bar">
      <div className="wordmark">Shubhmangal <span>Matrimony</span></div>
      {screen !== "sign-in" && <button className="quiet" onClick={() => void signOut()}>Sign out</button>}
    </header>
    <main className={screen === "staff" ? "workspace" : "entry"} aria-busy={busy}>
      <p className="context">Founder console</p>
      <h1 tabIndex={-1} ref={heading}>{screen === "sign-in" ? "Founder sign-in" : screen === "totp" ? "Verify your identity" : "Staff access"}</h1>
      {error && <p className="alert" role="alert">{error}</p>}
      {notice && <p className="notice" role="status">{notice}</p>}
      {screen === "sign-in" && <form onSubmit={signIn}>
        <label>Email<input name="email" type="email" autoComplete="username" required /></label>
        <label>Password<input name="password" type="password" autoComplete="current-password" required /></label>
        <button disabled={busy}>{busy ? "Signing in…" : "Continue to verification"}</button>
      </form>}
      {screen === "totp" && <form onSubmit={verify}>
        <p>Enter the six-digit code in your authenticator app.</p>
        {factors.length === 1 ? <input type="hidden" name="factor" value={factors[0]?.id} /> :
          <label>Authenticator<select name="factor" required>
            {factors.map((factor, index) => <option key={factor.id} value={factor.id}>Authenticator {index + 1}</option>)}
          </select></label>}
        <label>Authenticator code<input name="code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} required /></label>
        <button disabled={busy}>{busy ? "Verifying…" : "Verify and open console"}</button>
      </form>}
      {screen === "staff" && <>
        <div className="intro">
          <p>Manage who can review submitted member profiles.</p>
          <button className="quiet" onClick={refresh} disabled={busy} ref={refreshButton}>Refresh staff access</button>
        </div>
        {staff.length === 0 ? <p className="empty">No verified staff accounts are ready for assignment.</p> :
          <ul className="roster" aria-label="Profile review access">
            {staff.map((item) => <li key={item.account_id}>
              <div><strong>{item.display_name || item.email || "Staff account"}</strong><p>{item.email || item.account_id}</p></div>
              <span className="assignment">{item.assigned ? "Review access assigned" : "No review access"}
                {!item.eligible && <small>Staff setup incomplete</small>}
              </span>
              <button className="quiet" disabled={busy || Boolean(selected)} onClick={() => setSelected(item)}>
                {item.assigned ? "Revoke access" : "Grant access"}
              </button>
            </li>)}
          </ul>}
        {selected && <section className="confirmation" aria-labelledby="confirm-heading">
          <h2 id="confirm-heading" ref={confirmHeading} tabIndex={-1}>{selected.assigned ? "Revoke profile review access?" : "Grant profile review access?"}</h2>
          <p>{selected.email || selected.display_name}</p>
          <p className="identifier">{selected.account_id}</p>
          {selected.assigned && <p>Any open review assigned to this account will return to the review queue.</p>}
          <div className="actions">
            <button disabled={busy} onClick={save}>{busy ? "Saving…" : selected.assigned ? "Confirm revocation" : "Confirm grant"}</button>
            <button className="quiet" disabled={busy} onClick={() => { setSelected(null); refreshButton.current?.focus(); }}>Cancel</button>
          </div>
        </section>}
      </>}
    </main>
  </div>;
}

const root = document.getElementById("root");
if (root) createRoot(root).render(<App />);
