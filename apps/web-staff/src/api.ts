export type Session = {
  token: string;
  expiresAt: number;
};

export type Factor = { id: string; factor_type: string; status: string };
export type Review = {
  review_id: string;
  profile_id: string;
  profile_version: number;
  profile_status: string;
  display_name: string;
  claimed_at: string;
};
export type ReviewDetail = Review & {
  age: number | null;
  gender: string | null;
  marital_status: string | null;
  mother_tongue: string | null;
  city: string | null;
  about: string | null;
  approved_primary_photo: boolean;
};
export type Decision = "approve" | "correction_required";
export type Reason = "profile_information" | "profile_photograph" | "policy_consent";
export type DecisionResult = Pick<Review, "profile_id" | "profile_version" | "profile_status">;
export type PhotoStatus = "processing" | "pending" | "approved" | "rejected";
export type PhotoDecision = "approve" | "reject";
export type ReviewPhoto = { photo_id: string; slot: number; status: PhotoStatus; download_path: string | null };

const uuid = /^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/;
const maxPhotoBytes = 2 * 1024 * 1024;

export class RequestError extends Error {
  status: number;
  code: string | undefined;

  constructor(status: number, code?: string) {
    super("Staff workspace request failed.");
    this.status = status;
    this.code = code;
  }
}

type TokenResponse = { access_token?: unknown; expires_in?: unknown };

function sessionFrom(response: TokenResponse | null): Session {
  if (!response || typeof response.access_token !== "string" || !response.access_token ||
      typeof response.expires_in !== "number" || !Number.isFinite(response.expires_in) || response.expires_in <= 0) {
    throw new RequestError(502);
  }
  return { token: response.access_token, expiresAt: Date.now() + response.expires_in * 1000 };
}

function parsePhoto(value: unknown): ReviewPhoto {
  const photo = value as Partial<ReviewPhoto> | null;
  if (!photo || typeof photo.photo_id !== "string" || !uuid.test(photo.photo_id) ||
      typeof photo.slot !== "number" || !Number.isInteger(photo.slot) || photo.slot < 0 || photo.slot > 5 ||
      (photo.status !== "processing" && photo.status !== "pending" && photo.status !== "approved" && photo.status !== "rejected")) {
    throw new RequestError(502);
  }
  const expected = photo.status === "pending" || photo.status === "approved" ? `member-photo/${photo.photo_id}/normalized.jpg` : null;
  if (photo.download_path !== expected) throw new RequestError(502);
  return { photo_id: photo.photo_id, slot: photo.slot, status: photo.status, download_path: expected };
}

export function staffApi(send: typeof fetch = fetch) {
  async function request<T>(path: string, session?: Session, body?: object): Promise<T> {
    if (session && Date.now() >= session.expiresAt) throw new RequestError(401);
    const headers = new Headers({ Accept: "application/json" });
    if (session) headers.set("Authorization", `Bearer ${session.token}`);
    if (body) headers.set("Content-Type", "application/json");
    const response = await send(`/api${path}`, {
      method: body ? "POST" : "GET",
      body: body ? JSON.stringify(body) : undefined,
      headers,
      cache: "no-store",
      credentials: "omit",
      redirect: "error",
      signal: AbortSignal.timeout(15_000),
    });
    if (response.status === 204) return undefined as T;
    if (!response.ok) {
      const data = await response.json().catch(() => null);
      throw new RequestError(response.status, data?.code ?? data?.error_code);
    }
    try {
      return await response.json() as T;
    } catch {
      throw new RequestError(502);
    }
  }

  function rpc<T>(name: string, session: Session, body: object = {}) {
    return request<T>(`/rest/v1/rpc/${name}`, session, body);
  }

  async function photoBytes(response: Response) {
    let reader: ReadableStreamDefaultReader<Uint8Array> | undefined;
    try {
      if (!response.ok) throw new RequestError(response.status);
      const length = Number(response.headers.get("Content-Length"));
      if (response.headers.get("Content-Type")?.split(";")[0]?.trim().toLowerCase() !== "image/jpeg" ||
          length > maxPhotoBytes || !response.body) throw new RequestError(502);
      const output = new Uint8Array(maxPhotoBytes);
      reader = response.body.getReader();
      let position = 0;
      for (;;) {
        const chunk = await reader.read();
        if (chunk.done) break;
        if (position + chunk.value.length > maxPhotoBytes) throw new RequestError(502);
        output.set(chunk.value, position);
        position += chunk.value.length;
      }
      if (position < 4 || (length > 0 && position !== length) ||
          output[0] !== 255 || output[1] !== 216 || output[position - 2] !== 255 || output[position - 1] !== 217) {
        throw new RequestError(502);
      }
      return new Blob([output.slice(0, position)], { type: "image/jpeg" });
    } finally {
      if (reader) {
        await reader.cancel().catch(() => undefined);
        reader.releaseLock();
      } else {
        await response.body?.cancel().catch(() => undefined);
      }
    }
  }

  return {
    async signIn(email: string, password: string) {
      return sessionFrom(await request<TokenResponse>("/auth/v1/token?grant_type=password", undefined, { email, password }));
    },
    async factors(session: Session) {
      const user = await request<{ factors?: Factor[] }>("/auth/v1/user", session);
      return (user?.factors ?? []).filter((factor) => factor.factor_type === "totp" && factor.status === "verified");
    },
    async stepUp(session: Session, factorId: string, code: string) {
      if (!/^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i.test(factorId) || !/^\d{6}$/.test(code)) {
        throw new RequestError(400);
      }
      const endpoint = `/auth/v1/factors/${factorId}`;
      const challenge = await request<{ id: string }>(`${endpoint}/challenge`, session, {});
      if (typeof challenge?.id !== "string" || !challenge.id) throw new RequestError(502);
      return sessionFrom(await request<TokenResponse>(`${endpoint}/verify`, session, { challenge_id: challenge.id, code }));
    },
    async signOut(session: Session) {
      await request("/auth/v1/logout?scope=local", session, {});
    },
    async checkAccess(session: Session) {
      const access = await rpc<{ can_review: boolean }>("sm_staff_review_access", session);
      if (access?.can_review !== true) throw new RequestError(403, "42501");
    },
    async reviews(session: Session) {
      const assignments = await rpc<Review[]>("sm_staff_profile_reviews", session);
      if (!Array.isArray(assignments)) throw new RequestError(502);
      return assignments;
    },
    claim: (session: Session) => rpc<Review | null>("sm_claim_staff_profile_review", session),
    detail: (session: Session, reviewId: string) => rpc<ReviewDetail>("sm_staff_profile_review", session, { p_review: reviewId }),
    decide: (session: Session, review: ReviewDetail, decision: Decision, reason: Reason | null) =>
      rpc<DecisionResult>("sm_decide_staff_profile_review", session, {
        p_review: review.review_id,
        p_version: review.profile_version,
        p_decision: decision,
        p_reason: reason,
      }),
    async reviewPhotos(session: Session, reviewId: string) {
      if (!uuid.test(reviewId)) throw new RequestError(400);
      const photos = await rpc<unknown>("sm_staff_review_photos", session, { p_review: reviewId });
      if (!Array.isArray(photos) || photos.length > 6) throw new RequestError(502);
      return photos.map(parsePhoto);
    },
    async reviewPhoto(session: Session, candidate: ReviewPhoto, cancel: AbortSignal) {
      const photo = parsePhoto(candidate);
      if (!photo.download_path) throw new RequestError(400);
      if (Date.now() >= session.expiresAt) throw new RequestError(401);
      const response = await send(`/api/storage/v1/object/authenticated/profile-media/${photo.download_path}`, {
        headers: { Accept: "image/jpeg", Authorization: `Bearer ${session.token}` },
        cache: "no-store",
        credentials: "omit",
        redirect: "error",
        signal: AbortSignal.any([cancel, AbortSignal.timeout(15_000)]),
      });
      return photoBytes(response);
    },
    async moderatePhoto(session: Session, reviewId: string, photo: ReviewPhoto, decision: PhotoDecision) {
      if (!uuid.test(reviewId) || !uuid.test(photo.photo_id) || (decision !== "approve" && decision !== "reject")) {
        throw new RequestError(400);
      }
      const result = parsePhoto(await rpc<unknown>("sm_moderate_staff_review_photo", session, {
        p_review: reviewId,
        p_photo: photo.photo_id,
        p_decision: decision,
      }));
      if (result.photo_id !== photo.photo_id || result.slot !== photo.slot ||
          result.status !== (decision === "approve" ? "approved" : "rejected")) throw new RequestError(502);
      return result;
    },
  };
}
