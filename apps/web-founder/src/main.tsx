import { useEffect, useRef, useState } from "react";
import type { FormEvent } from "react";
import { createRoot } from "react-dom/client";
import { founderApi, RequestError } from "./api.ts";
import type { Enquiry, EnquiryDecision, EnquiryDetail, Factor, Session, StaffAccess } from "./api.ts";
import { EnquiryDesk } from "./EnquiryDesk.tsx";
import "./style.css";

const api = founderApi();
type Workspace = "staff" | "enquiries";
type Screen = "sign-in" | "totp" | Workspace;
const firstWorkspace = new URLSearchParams(window.location.search).get("workspace") === "enquiries" ? "enquiries" : "staff";

function App() {
  const [screen, setScreen] = useState<Screen>("sign-in");
  const [factors, setFactors] = useState<Factor[]>([]);
  const [staff, setStaff] = useState<StaffAccess[]>([]);
  const [selected, setSelected] = useState<StaffAccess | null>(null);
  const [enquiries, setEnquiries] = useState<Enquiry[]>([]);
  const [moreEnquiries, setMoreEnquiries] = useState(false);
  const [enquiry, setEnquiry] = useState<EnquiryDetail | null>(null);
  const [decision, setDecision] = useState<EnquiryDecision | null>(null);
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
    setEnquiries([]);
    setMoreEnquiries(false);
    setEnquiry(null);
    setDecision(null);
    setError("");
    setNotice("");
  }

  useEffect(() => {
    const onPageShow = (event: PageTransitionEvent) => { if (event.persisted) clear(); };
    window.addEventListener("pagehide", clear);
    window.addEventListener("pageshow", onPageShow);
    return () => {
      window.removeEventListener("pagehide", clear);
      window.removeEventListener("pageshow", onPageShow);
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

  async function perform(operation: "sign-in" | "verify" | "roster" | "enquiries", run: (current: () => boolean) => Promise<void>) {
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
        if (failure.code === "42501" || failure.status === 403 || (failure.status === 401 && ["roster", "enquiries"].includes(operation))) {
          const former = session.current;
          clear();
          if (former) void api.signOut(former).catch(() => undefined);
          setError("Founder access could not be verified. Sign in with an authorized account.");
        } else if (operation === "enquiries" && (failure.code === "40001" || failure.code === "P0002")) {
          setDecision(null);
          setEnquiry(null);
          setError("This enquiry changed or is unavailable. Refresh the queue before continuing.");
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
      await loadWorkspace(firstWorkspace, upgraded, current);
    });
  }

  async function loadWorkspace(workspace: Workspace, active: Session, current: () => boolean) {
    if (workspace === "enquiries") {
      const rows = await api.enquiryQueue(active);
      if (!current()) return;
      setEnquiries(rows);
      setMoreEnquiries(rows.length === 30);
    } else {
      const rows = await api.roster(active);
      if (!current()) return;
      setStaff(rows);
    }
    setSelected(null);
    setEnquiry(null);
    setDecision(null);
    setScreen(workspace);
  }

  function openWorkspace(workspace: Workspace) {
    const active = session.current;
    if (!active) return;
    void perform(workspace === "staff" ? "roster" : "enquiries", (current) => loadWorkspace(workspace, active, current));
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

  function refreshEnquiries(cursor?: Enquiry) {
    const active = session.current;
    if (!active) return;
    if (!cursor) { setEnquiry(null); setDecision(null); }
    void perform("enquiries", async (current) => {
      const rows = await api.enquiryQueue(active, cursor);
      if (!current()) return;
      setEnquiries((previous) => cursor ? [...previous, ...rows] : rows);
      setMoreEnquiries(rows.length === 30);
    });
  }

  function openEnquiry(lead: string) {
    const active = session.current;
    if (!active) return;
    setEnquiry(null);
    setDecision(null);
    void perform("enquiries", async (current) => {
      const detail = await api.enquiry(active, lead);
      if (current()) {
        setEnquiry(detail);
        setEnquiries((rows) => rows.map((row) => row.lead_id === lead ? { ...row, status: detail.status } : row));
      }
    });
  }

  function decideEnquiry() {
    const active = session.current;
    if (!active || !enquiry || !decision) return;
    const reviewed = enquiry;
    void perform("enquiries", async (current) => {
      const update = await api.setEnquiryStatus(active, reviewed, decision);
      if (!current()) return;
      setEnquiry({ ...reviewed, ...update });
      setEnquiries((rows) => rows.map((row) => row.lead_id === update.lead_id ? { ...row, status: update.status } : row));
      setDecision(null);
      setNotice(decision === "closed" ? "Enquiry closed." : "Enquiry marked do not contact.");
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

  const workspaceOpen = screen === "staff" || screen === "enquiries";
  return <div className="layout">
    <header className="bar">
      <div className="wordmark">Shubhmangal <span>Matrimony</span></div>
      {screen !== "sign-in" && <button className="quiet" onClick={() => void signOut()}>Sign out</button>}
    </header>
    <main className={workspaceOpen ? "workspace" : "entry"} aria-busy={busy}>
      <p className="context">Founder console</p>
      {workspaceOpen && <nav className="workspace-nav" aria-label="Founder workspaces">
        <button className="quiet" aria-current={screen === "staff" ? "page" : undefined} disabled={busy} onClick={() => openWorkspace("staff")}>Staff access</button>
        <button className="quiet" aria-current={screen === "enquiries" ? "page" : undefined} disabled={busy} onClick={() => openWorkspace("enquiries")}>Public enquiries</button>
      </nav>}
      <h1 tabIndex={-1} ref={heading}>{screen === "sign-in" ? "Founder sign-in" : screen === "totp" ? "Verify your identity" : screen === "staff" ? "Staff access" : "Public enquiries"}</h1>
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
      {screen === "enquiries" && <EnquiryDesk rows={enquiries} more={moreEnquiries} detail={enquiry} decision={decision} busy={busy}
        refresh={refreshEnquiries} open={openEnquiry} close={() => { setEnquiry(null); setDecision(null); }}
        choose={setDecision} save={decideEnquiry} />}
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
