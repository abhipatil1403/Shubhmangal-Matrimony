import { createRoot } from "react-dom/client";
import { useEffect, useRef, useState } from "react";
import type { FormEvent } from "react";
import { RequestError, staffApi } from "./api.ts";
import type { Decision, Factor, PhotoDecision, PhotoStatus, Reason, Review, ReviewDetail, ReviewPhoto, Session } from "./api.ts";
import "./style.css";

const api = staffApi();
const staffPhotosEnabled = import.meta.env.MODE === "photo-fixture";
const photoStatuses: Record<PhotoStatus, string> = {
  processing: "Processing",
  pending: "Ready for review",
  approved: "Approved",
  rejected: "Rejected",
};
const reasons: Record<Reason, string> = {
  profile_information: "Profile information",
  profile_photograph: "Profile photograph",
  policy_consent: "Terms or privacy consent",
};

type Screen = "sign-in" | "totp" | "reviews";
type Operation = "sign-in" | "totp" | "queue" | "review" | "decision" | "photo";
type Preview = { photoId: string; url: string; ready: boolean };

function messageFor(error: unknown, operation: Operation) {
  if (!(error instanceof RequestError)) return "The service could not be reached. Check your connection and try again.";
  if (error.code === "40001") return "This review changed. Refresh assignments before continuing.";
  if (operation === "photo" && (error.status === 404 || error.code === "55000")) return "This photograph is unavailable. Refresh photographs and try again.";
  if (error.code === "55000") return "The current terms or privacy policy needs attention. Contact the founder.";
  if (error.code === "22023") return "This profile does not meet the requirements for that decision. Review the details and try again.";
  if (error.code === "42501" || error.status === 403) return "Your account does not have access to profile review. Ask the founder to check your assignment.";
  if (error.status === 429) return "Too many requests. Wait before trying again.";
  if (operation === "sign-in" && error.status < 500) return "Sign-in failed. Check your staff credentials and try again.";
  if (error.status === 401) return "Your session ended. Sign in again to continue.";
  if (operation === "totp" && error.status < 500) return "That code could not be verified. Enter a current code from your authenticator.";
  return "The request could not be completed. Try again.";
}

function display(value: string | number | null) {
  return typeof value === "string" ? value.replaceAll("_", " ") : value ?? "Not provided";
}

function App() {
  const [screen, setScreen] = useState<Screen>("sign-in");
  const [factors, setFactors] = useState<Factor[]>([]);
  const [reviews, setReviews] = useState<Review[]>([]);
  const [detail, setDetail] = useState<ReviewDetail | null>(null);
  const [photos, setPhotos] = useState<ReviewPhoto[] | null>(null);
  const [preview, setPreview] = useState<Preview | null>(null);
  const [decision, setDecision] = useState<Decision>("correction_required");
  const [error, setError] = useState("");
  const [status, setStatus] = useState("");
  const [busy, setBusy] = useState(false);
  const active = useRef<Session | null>(null);
  const expiry = useRef<number | undefined>(undefined);
  const previewExpiry = useRef<number | undefined>(undefined);
  const previewUrl = useRef<string | null>(null);
  const previewRequest = useRef<AbortController | null>(null);
  const generation = useRef(0);
  const inFlight = useRef(false);
  const title = useRef<HTMLHeadingElement>(null);
  const caseTitle = useRef<HTMLHeadingElement>(null);

  function disposePreview() {
    window.clearTimeout(previewExpiry.current);
    previewRequest.current?.abort();
    previewRequest.current = null;
    if (previewUrl.current) URL.revokeObjectURL(previewUrl.current);
    previewUrl.current = null;
  }

  function clearPreview() {
    disposePreview();
    setPreview(null);
  }

  function clearCase() {
    clearPreview();
    setPhotos(null);
    setDetail(null);
  }

  function clearSession() {
    window.clearTimeout(expiry.current);
    generation.current++;
    active.current = null;
    inFlight.current = false;
    setBusy(false);
    setReviews([]);
    clearCase();
    setFactors([]);
    setError("");
    setStatus("");
    setScreen("sign-in");
  }

  function setSession(session: Session) {
    window.clearTimeout(expiry.current);
    active.current = session;
    expiry.current = window.setTimeout(() => {
      clearSession();
      setError("Your session ended. Sign in again to continue.");
    }, Math.max(0, session.expiresAt - Date.now()));
  }

  useEffect(() => {
    const resetRestoredPage = () => clearSession();
    const onPageShow = (event: PageTransitionEvent) => {
      if (event.persisted) resetRestoredPage();
    };
    const onVisibility = () => { if (document.hidden) clearPreview(); };
    window.addEventListener("pagehide", resetRestoredPage);
    window.addEventListener("pageshow", onPageShow);
    document.addEventListener("visibilitychange", onVisibility);
    return () => {
      window.removeEventListener("pagehide", resetRestoredPage);
      window.removeEventListener("pageshow", onPageShow);
      document.removeEventListener("visibilitychange", onVisibility);
      window.clearTimeout(expiry.current);
      disposePreview();
    };
  }, []);
  useEffect(() => { if (screen !== "sign-in") title.current?.focus(); }, [screen]);
  useEffect(() => { if (detail) caseTitle.current?.focus(); }, [detail?.review_id]);

  async function perform(operation: Operation, run: (isCurrent: () => boolean) => Promise<void>) {
    if (inFlight.current) return;
    const started = generation.current;
    const isCurrent = () => generation.current === started;
    inFlight.current = true;
    setBusy(true);
    setError("");
    setStatus("");
    try {
      await run(isCurrent);
    } catch (failure) {
      if (!isCurrent()) return;
      if (failure instanceof RequestError) {
        if (failure.code === "42501" || failure.status === 403 ||
            (failure.status === 401 && operation !== "sign-in")) {
          const session = active.current;
          clearSession();
          if (session) void api.signOut(session).catch(() => undefined);
        }
        if (failure.code === "40001") clearCase();
      }
      setError(messageFor(failure, operation));
    } finally {
      if (isCurrent()) {
        setBusy(false);
        inFlight.current = false;
      }
    }
  }

  function credentials(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const email = String(data.get("email") ?? "").trim();
    const password = String(data.get("password") ?? "");
    const field = form.elements.namedItem("password");
    if (field instanceof HTMLInputElement) field.value = "";
    void perform("sign-in", async (isCurrent) => {
      const session = await api.signIn(email, password);
      const enrolled = await api.factors(session).catch((failure: unknown) => {
        void api.signOut(session).catch(() => undefined);
        throw failure;
      });
      if (!isCurrent()) return;
      if (!enrolled.length) {
        void api.signOut(session).catch(() => undefined);
        setError("A verified authenticator is required. Ask the founder to finish your staff setup.");
        return;
      }
      setSession(session);
      setFactors(enrolled);
      setScreen("totp");
    });
  }

  function verify(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const factorId = String(data.get("factor") ?? "");
    const code = String(data.get("code") ?? "");
    const field = form.elements.namedItem("code");
    if (field instanceof HTMLInputElement) field.value = "";
    const session = active.current;
    if (!session) return;
    void perform("totp", async (isCurrent) => {
      const stepped = await api.stepUp(session, factorId, code);
      if (!isCurrent()) return;
      setSession(stepped);
      await api.checkAccess(stepped);
      const assignments = await api.reviews(stepped);
      if (!isCurrent()) return;
      setReviews(assignments);
      setFactors([]);
      setScreen("reviews");
    });
  }

  function withAccess(operation: Operation, run: (session: Session, isCurrent: () => boolean) => Promise<void>) {
    const session = active.current;
    if (!session || screen !== "reviews") return;
    void perform(operation, async (isCurrent) => {
      await api.checkAccess(session);
      if (isCurrent()) await run(session, isCurrent);
    });
  }

  function refresh() {
    withAccess("queue", async (session, isCurrent) => {
      const assignments = await api.reviews(session);
      if (!isCurrent()) return;
      setReviews(assignments);
      clearCase();
      setStatus("Assignments refreshed.");
    });
  }

  function claim() {
    withAccess("queue", async (session, isCurrent) => {
      const assigned = await api.claim(session);
      if (!isCurrent()) return;
      if (assigned) {
        setReviews([assigned]);
        await showDetail(session, assigned.review_id, isCurrent);
      } else setStatus("There are no profiles in the queue right now.");
    });
  }

  function open(id: string) {
    withAccess("review", (session, isCurrent) => showDetail(session, id, isCurrent));
  }

  async function showDetail(session: Session, id: string, isCurrent: () => boolean) {
    clearCase();
    const item = await api.detail(session, id);
    if (!isCurrent()) return;
    setDecision("correction_required");
    setDetail(item);
    if (staffPhotosEnabled) {
      const list = await api.reviewPhotos(session, id);
      if (isCurrent()) setPhotos(list);
    }
  }

  function refreshPhotos(reviewId: string) {
    withAccess("photo", async (session, isCurrent) => {
      clearPreview();
      const list = await api.reviewPhotos(session, reviewId);
      const current = await api.detail(session, reviewId);
      if (!isCurrent()) return;
      setPhotos(list);
      setDetail(current);
      if (!current.approved_primary_photo) setDecision("correction_required");
      setStatus("Photographs refreshed.");
    });
  }

  function openPhoto(photo: ReviewPhoto) {
    withAccess("photo", async (session, isCurrent) => {
      clearPreview();
      const request = new AbortController();
      previewRequest.current = request;
      const bytes = await api.reviewPhoto(session, photo, request.signal).catch((failure: unknown) => {
        if (!request.signal.aborted) throw failure;
        return null;
      });
      if (!isCurrent() || request.signal.aborted || !bytes) return;
      previewRequest.current = null;
      const url = URL.createObjectURL(bytes);
      previewUrl.current = url;
      setPreview({ photoId: photo.photo_id, url, ready: false });
      previewExpiry.current = window.setTimeout(clearPreview, Math.min(60_000, Math.max(0, session.expiresAt - Date.now())));
    });
  }

  function moderatePhoto(reviewId: string, photo: ReviewPhoto, outcome: PhotoDecision) {
    withAccess("photo", async (session, isCurrent) => {
      clearPreview();
      const result = await api.moderatePhoto(session, reviewId, photo, outcome);
      if (!isCurrent()) return;
      setPhotos((previous) => previous?.map((item) => item.photo_id === result.photo_id ? result : item) ?? null);
      setStatus(result.status === "approved" ? "Photograph approved." : "Photograph rejected.");
      const current = await api.detail(session, reviewId);
      if (!isCurrent()) return;
      setDetail(current);
      if (!current.approved_primary_photo) setDecision("correction_required");
    });
  }

  function decide(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!detail) return;
    const form = new FormData(event.currentTarget);
    const raw = form.get("reason");
    const reason = decision === "approve" ? null : raw;
    if (reason !== null && (typeof reason !== "string" || !Object.hasOwn(reasons, reason))) return;
    withAccess("decision", async (session, isCurrent) => {
      clearPreview();
      const result = await api.decide(session, detail, decision, reason as Reason | null);
      if (!isCurrent()) return;
      clearCase();
      setReviews([]);
      setStatus(result.profile_status === "active" ? "Profile approved and activated." : "Correction requested. The review is closed.");
      title.current?.focus();
    });
  }

  async function signOut() {
    const session = active.current;
    clearSession();
    title.current?.focus();
    if (session) {
      const started = generation.current;
      try { await api.signOut(session); }
      catch {
        if (generation.current === started && !active.current) {
          setStatus("Signed out of this workspace. Server sign-out could not be confirmed.");
        }
      }
    }
  }

  const signedIn = screen !== "sign-in";

  return <>
    <a className="skip" href="#main">Skip to content</a>
    <header className="masthead">
      <div className="brand"><span>Shubhmangal</span><small>Matrimony</small></div>
      <div className="masthead-end">
        <span>Staff workspace</span>
        {signedIn && <button type="button" className="quiet" onClick={signOut}>Sign out</button>}
      </div>
    </header>
    <main id="main" className={screen === "reviews" ? "workspace" : "gate"}>
      <div className="messages">
        {error && <p className="error" role="alert">{error}</p>}
        <p role="status" className="status">{busy ? "Working…" : status}</p>
      </div>
      {screen !== "reviews" ? <>
        <div className="gate-copy">
          <p className="eyebrow">Staff access</p>
          <h1 ref={title} tabIndex={-1}>{screen === "sign-in" ? "Sign in" : "Verify your sign-in"}</h1>
          <p>{screen === "sign-in" ? "Use your staff account to review member submissions." : "Enter the six-digit code from your authenticator app."}</p>
        </div>
        {screen === "sign-in" ? <form className="credentials" onSubmit={credentials}>
          <label>Work email<input name="email" type="email" autoComplete="username" required /></label>
          <label>Password<input name="password" type="password" autoComplete="current-password" required /></label>
          <button disabled={busy}>Continue</button>
        </form> : <form className="credentials" onSubmit={verify}>
          {factors.length > 1 ? <label>Authenticator<select name="factor">
            {factors.map((factor, index) => <option value={factor.id} key={factor.id}>Authenticator {index + 1}</option>)}
          </select></label> : <input type="hidden" name="factor" value={factors[0]?.id ?? ""} />}
          <label>Authenticator code<input name="code" inputMode="numeric" pattern="[0-9]{6}" maxLength={6} autoComplete="one-time-code" required /></label>
          <button disabled={busy}>Verify and continue</button>
        </form>}
      </> : <>
        <section className="workspace-header" aria-labelledby="workspace-title">
          <div>
            <p className="eyebrow">Member verification</p>
            <h1 id="workspace-title" ref={title} tabIndex={-1}>Profile reviews</h1>
            <p>Review the profile assigned to you and record its outcome.</p>
          </div>
          <button className="secondary" type="button" disabled={busy} onClick={refresh}>Refresh assignments</button>
        </section>
        <div className="review-layout">
          <section className="assignments" aria-labelledby="assignments-title">
            <h2 id="assignments-title">Your assignment</h2>
            {reviews.length ? <ul>{reviews.map((review) => <li key={review.review_id}>
              <button type="button" className="review-link" disabled={busy} onClick={() => open(review.review_id)} aria-current={detail?.review_id === review.review_id ? "true" : undefined}>
                <span>{review.display_name}</span><small>Under review</small>
              </button>
            </li>)}</ul> : <>
              <p>You have no assigned reviews.</p>
              <button type="button" disabled={busy} onClick={claim}>Claim next profile</button>
            </>}
          </section>
          <section className="case-file" aria-labelledby="case-title">
            {detail ? <>
              <h2 ref={caseTitle} tabIndex={-1} id="case-title">{detail.display_name}</h2>
              <dl className="facts">
                <div><dt>Age</dt><dd>{display(detail.age)}</dd></div>
                <div><dt>City</dt><dd>{display(detail.city)}</dd></div>
                <div><dt>Gender</dt><dd>{display(detail.gender)}</dd></div>
                <div><dt>Marital status</dt><dd>{display(detail.marital_status)}</dd></div>
                <div><dt>Mother tongue</dt><dd>{display(detail.mother_tongue)}</dd></div>
                <div><dt>Primary photograph</dt><dd>{detail.approved_primary_photo ? "Approved" : "Approval required"}</dd></div>
              </dl>
              {detail.about && <div className="about"><h3>Introduction</h3><p>{detail.about}</p></div>}
              {staffPhotosEnabled && <section className="review-photos" aria-labelledby="photo-heading">
                <div className="photo-heading">
                  <h3 id="photo-heading">Photographs</h3>
                  <button type="button" className="secondary" onClick={() => refreshPhotos(detail.review_id)} disabled={busy}>Refresh photographs</button>
                </div>
                {photos?.length ? <ul>{photos.map((photo) => {
                  const label = photo.slot === 0 ? "Primary photograph" : `Photograph ${photo.slot + 1}`;
                  const open = preview?.photoId === photo.photo_id;
                  return <li key={photo.photo_id} className="photo-item">
                    <div className="photo-summary">
                      <div><strong>{label}</strong><p>{photoStatuses[photo.status]}</p></div>
                      {photo.download_path && <button type="button" className="secondary" disabled={busy && !open}
                        onClick={() => open ? clearPreview() : openPhoto(photo)} aria-expanded={open}>
                        {open ? "Close preview" : "View photograph"}
                      </button>}
                    </div>
                    {open && <div className="photo-preview">
                      <img src={preview.url} alt={`Submitted ${label.toLowerCase()}`} referrerPolicy="no-referrer"
                        onLoad={() => setPreview((current) => current?.url === preview.url ? { ...current, ready: true } : current)}
                        onError={() => { clearPreview(); setError("The photograph could not be displayed. Refresh photographs and try again."); }} />
                      {photo.status === "pending" && preview.ready && <div className="photo-actions">
                        <button type="button" onClick={() => moderatePhoto(detail.review_id, photo, "approve")} disabled={busy}>Approve photograph</button>
                        <button type="button" className="secondary" onClick={() => moderatePhoto(detail.review_id, photo, "reject")} disabled={busy}>Reject photograph</button>
                      </div>}
                    </div>}
                  </li>;
                })}</ul> : <p>{photos ? "No submitted photographs are available for this review." : busy ? "Loading photographs…" : "Refresh photographs to try loading them again."}</p>}
              </section>}
              <form className="decision" onSubmit={decide}>
                <fieldset disabled={busy}>
                  <legend>Record a decision</legend>
                  <label>Outcome<select value={decision} onChange={(event) => setDecision(event.target.value as Decision)}>
                    <option value="correction_required">Request correction</option>
                    <option value="approve" disabled={!detail.approved_primary_photo}>Approve and activate</option>
                  </select></label>
                  {decision === "correction_required" ? <label>Correction reason<select name="reason" defaultValue="" required>
                    <option value="" disabled>Select a reason</option>
                    {Object.entries(reasons).map(([value, text]) => <option key={value} value={value}>{text}</option>)}
                  </select></label> : <p>The profile becomes active if it still meets the approval requirements. Member privacy choices stay in effect.</p>}
                  <button disabled={busy}>{decision === "approve" ? "Approve and activate" : "Send correction request"}</button>
                </fieldset>
              </form>
            </> : <div className="case-empty">
              <h2 id="case-title">{reviews.length ? "Open your assigned profile" : "Ready for the next review"}</h2>
              <p>{reviews.length ? "Select it under Your assignment to see the submitted details." : "New submissions become available when a member sends their profile for verification."}</p>
            </div>}
          </section>
        </div>
      </>}
    </main>
  </>;
}

const root = document.getElementById("root");
if (root) createRoot(root).render(<App />);
