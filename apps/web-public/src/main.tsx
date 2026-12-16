import { createRoot } from "react-dom/client";
import { useEffect, useRef, useState } from "react";
import type { FormEvent } from "react";
import { content } from "./content.ts";
import type { Locale } from "./content.ts";
import "./style.css";

type Status = "received" | "unavailable" | "limited" | "changed" | "invalid";
const fixture = import.meta.env.MODE === "enquiry-fixture";

function Site() {
  const [locale, setLocale] = useState<Locale>("en");
  const [status, setStatus] = useState<Status | null>(null);
  const [busy, setBusy] = useState(false);
  const retry = useRef<{ payload: string; request: string } | null>(null);
  const sending = useRef(false);
  const t = content[locale];

  useEffect(() => { document.documentElement.lang = locale; }, [locale]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (sending.current) return;
    const form = event.currentTarget;
    const fields = new FormData(form);
    const enquiry = { name: String(fields.get("name") ?? "").trim(), email: String(fields.get("email") ?? "").trim().toLowerCase(),
      topic: String(fields.get("topic") ?? ""), message: String(fields.get("message") ?? "").trim(),
      consent: fields.get("consent") === "yes", website: String(fields.get("website") ?? "") };
    const payload = JSON.stringify(enquiry);
    if (retry.current?.payload !== payload) retry.current = { payload, request: crypto.randomUUID() };
    sending.current = true;
    setBusy(true);
    setStatus(null);
    try {
      const response = await fetch("/api/enquiries", { method: "POST", headers: { "Content-Type": "application/json" },
        credentials: "omit", cache: "no-store", redirect: "error", signal: AbortSignal.timeout(30_000),
        body: JSON.stringify({ ...enquiry, request: retry.current.request }) });
      const receipt = await response.json().catch(() => null);
      if (response.ok && receipt?.received === true) {
        retry.current = null;
        form.reset();
        setStatus("received");
      } else if (response.status === 429) setStatus("limited");
      else if (response.status === 409) {
        retry.current = null;
        setStatus("changed");
      } else if (response.status === 400) setStatus("invalid");
      else setStatus("unavailable");
    } catch {
      setStatus("unavailable");
    } finally {
      sending.current = false;
      setBusy(false);
    }
  }

  return <>
    <a href="#main" className="skip">{t.skip}</a>
    <header className="masthead">
      <div className="wrap masthead-content">
        <img src="/brand/wordmark.webp" width="1086" height="362" alt="Shubhmangal Matrimony" className="wordmark" />
        <div className="header-actions">
          <a href="#enquiry">{t.contact}</a>
          <label className="language"><span className="visually-hidden">{t.language}</span>
            <select value={locale} onChange={(event) => setLocale(event.target.value as Locale)}>
              <option value="en" lang="en">English</option><option value="mr" lang="mr">मराठी</option><option value="kn" lang="kn">ಕನ್ನಡ</option>
            </select>
          </label>
        </div>
      </div>
    </header>
    <main id="main" className="wrap" tabIndex={-1}>
      <section className="hero" aria-labelledby="site-title">
        <div className="hero-copy">
          <p className="eyebrow">{t.introduction}</p>
          <h1 id="site-title">{t.title}</h1>
          <p className="lead">{t.description}</p>
          <a className="action" href="#enquiry">{t.action}<span aria-hidden="true">↘</span></a>
        </div>
        <div className="art"><img src="/brand/welcome.webp" width="849" height="1852" alt="" fetchPriority="high" /></div>
      </section>
      <section className="enquiry" aria-labelledby="enquiry-title" id="enquiry">
        <div className="enquiry-copy">
          <h2 id="enquiry-title">{t.formTitle}</h2>
          <p>{t.formDescription}</p>
          {fixture && <p className="fixture" id="fixture-notice">{t.fixture}</p>}
        </div>
        <form onSubmit={submit} className="form" aria-describedby={fixture ? "fixture-notice" : undefined}>
          <fieldset disabled={busy}>
            <div className="contact-fields">
              <label>{t.name}<input name="name" autoComplete="name" maxLength={80} /></label>
              <label>{t.email}<input name="email" type="email" autoComplete="email" maxLength={100} required /></label>
            </div>
            <label>{t.topic}<select name="topic" defaultValue="getting_started">
              {Object.entries(t.topics).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
            </select></label>
            <label>{t.message}<textarea name="message" rows={5} minLength={10} maxLength={600} required aria-describedby="message-hint" /></label>
            <p id="message-hint" className="hint">{t.sensitive}</p>
            <div hidden><input name="website" autoComplete="off" tabIndex={-1} aria-hidden="true" /></div>
            <label className="consent"><input name="consent" type="checkbox" value="yes" required /><span>{t.consent}</span></label>
            <button className="action">{busy ? t.sending : t.submit}</button>
          </fieldset>
          <p className="notice" role="status">{status === "received" ? t[status] : ""}</p>
          {status && status !== "received" && <p className="notice error" role="alert">{t[status]}</p>}
        </form>
      </section>
    </main>
    <footer className="wrap footer">Shubhmangal Matrimony</footer>
  </>;
}

const root = document.getElementById("root");
if (root) createRoot(root).render(<Site />);
