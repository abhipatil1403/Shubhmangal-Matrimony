import { useEffect, useRef } from "react";
import type { Enquiry, EnquiryDecision, EnquiryDetail } from "./api.ts";

const topics: Readonly<Record<string, string>> = {
  getting_started: "Getting started", profile: "Profile", privacy: "Privacy", other: "Other",
};

const dates = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short", timeZone: "Asia/Kolkata" });

function statusLabel(value: string) {
  const text = value.replaceAll("_", " ");
  return text.charAt(0).toUpperCase() + text.slice(1);
}

type Props = {
  rows: Enquiry[];
  more: boolean;
  detail: EnquiryDetail | null;
  decision: EnquiryDecision | null;
  busy: boolean;
  refresh: (cursor?: Enquiry) => void;
  open: (lead: string) => void;
  close: () => void;
  choose: (decision: EnquiryDecision | null) => void;
  save: () => void;
};

export function EnquiryDesk({ rows, more, detail, decision, busy, refresh, open, close, choose, save }: Props) {
  const detailHeading = useRef<HTMLHeadingElement>(null);
  const decisionHeading = useRef<HTMLHeadingElement>(null);
  const openButton = useRef<HTMLButtonElement | null>(null);
  const lastRow = rows.at(-1);
  const lead = detail?.lead_id;

  useEffect(() => { detailHeading.current?.focus(); }, [lead]);
  useEffect(() => { if (decision) decisionHeading.current?.focus(); }, [decision]);

  return <>
    <div className="intro">
      <p>Review messages submitted through the public website.</p>
      <button className="quiet" onClick={() => refresh()} disabled={busy}>Refresh queue</button>
    </div>
    <div className="enquiry-desk">
      <div>
        {rows.length === 0 ? <p className="empty">No public enquiries have arrived.</p> :
          <ul className="enquiry-list" aria-label="Public enquiry queue">
            {rows.map((row) => <li key={row.lead_id}>
              <div>
                <strong>{topics[row.topic] ?? statusLabel(row.topic)}</strong>
                <p><time dateTime={row.received_at}>{dates.format(new Date(row.received_at))}</time> · {statusLabel(row.status)}</p>
              </div>
              <button className="quiet" disabled={busy} aria-pressed={lead === row.lead_id} onClick={(event) => {
                openButton.current = event.currentTarget;
                open(row.lead_id);
              }}>Open enquiry</button>
            </li>)}
          </ul>}
        {more && lastRow && <button className="quiet older" disabled={busy} onClick={() => refresh(lastRow)}>Load older enquiries</button>}
      </div>
      {detail && <section className="enquiry-detail" aria-labelledby="enquiry-detail-heading">
        <div className="case-heading">
          <h2 id="enquiry-detail-heading" ref={detailHeading} tabIndex={-1}>{topics[detail.topic] ?? statusLabel(detail.topic)} enquiry</h2>
          <button className="quiet" disabled={busy} onClick={() => { close(); openButton.current?.focus(); }}>Back to queue</button>
        </div>
        <dl>
          <div><dt>Status</dt><dd>{statusLabel(detail.status)}</dd></div>
          <div><dt>Reply email</dt><dd>{detail.reply_email}</dd></div>
          {detail.contact_name && <div><dt>Name</dt><dd>{detail.contact_name}</dd></div>}
          <div><dt>Consent version</dt><dd>{detail.consent_version}</dd></div>
        </dl>
        <p className="enquiry-message">{detail.message}</p>
        {!decision && <div className="actions">
          {detail.status === "new" && <button disabled={busy} onClick={() => choose("closed")}>Close enquiry</button>}
          {(["new", "closed"].includes(detail.status)) &&
            <button className="quiet" disabled={busy} onClick={() => choose("do_not_contact")}>Mark do not contact</button>}
        </div>}
        {decision && <section className="confirmation" aria-labelledby="enquiry-decision-heading">
          <h3 id="enquiry-decision-heading" ref={decisionHeading} tabIndex={-1}>
            {decision === "closed" ? "Close this enquiry?" : "Mark this enquiry do not contact?"}
          </h3>
          <p>{detail.reply_email}</p>
          <div className="actions">
            <button disabled={busy} onClick={save}>{busy ? "Saving…" : "Confirm decision"}</button>
            <button className="quiet" disabled={busy} onClick={() => choose(null)}>Cancel</button>
          </div>
        </section>}
      </section>}
    </div>
  </>;
}
