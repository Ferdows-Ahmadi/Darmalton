"use client";
import { staffText } from "@/lib/staff-copy";

import { FormEvent, useCallback, useEffect, useMemo, useRef, useState } from "react";

import { useLocale } from "@/components/LocaleProvider";
import { ApiError, apiFetch } from "@/lib/api";
import {
  allowedPrescriptionActions,
  assignedReviewer,
  isPrescriptionReviewerRole,
  nextPageNumber,
  prescriptionActionLabels,
  prescriptionStatuses,
  prescriptionStatusLabels,
  type PrescriptionAction
} from "@/lib/staff-prescriptions";
import type { Medicine, PageResult, User } from "@/lib/types";

type StaffHistory = {
  id: number;
  from_status: string;
  to_status: string;
  action: string;
  actor_email: string | null;
  customer_visible_note: string;
  internal_staff_note: string;
  created_at: string;
};

type StaffPrescription = {
  id: string;
  customer: string;
  customer_email: string;
  patient_name: string;
  contact_phone: string;
  delivery_preference: string;
  customer_note: string;
  original_filename: string;
  content_type: string;
  size_bytes: number;
  document_url: string;
  status: string;
  reviewer_email: string | null;
  review_started_at: string | null;
  reviewed_at: string | null;
  clarification_request: string;
  customer_response: string;
  customer_visible_note: string;
  internal_staff_note: string;
  expires_at: string | null;
  created_at: string;
  updated_at: string;
  history: StaffHistory[];
  authorized_medicines: Array<{
    id: string;
    medicine_id: string;
    medicine_name: string;
    max_quantity: number;
    instructions: string;
  }>;
};

type MedicineAuthorization = {
  review_token: string;
  medicine_id: string;
  medicine_name: string;
  max_quantity: number;
  instructions: string;
};

type ReviewAction = {
  kind: PrescriptionAction;
  prescriptionId: string;
};

type ActionForm = {
  customer_visible_note: string;
  internal_staff_note: string;
  clarification_request: string;
  expires_at: string;
};

const emptyActionForm: ActionForm = {
  customer_visible_note: "",
  internal_staff_note: "",
  clarification_request: "",
  expires_at: ""
};

function fieldMessage(fields: ApiError["fields"], name: string) {
  const value = fields[name];
  return Array.isArray(value) ? value.join(" ") : value || "";
}

function dateTime(value: string | null) {
  if (!value) return "—";
  const date = new Date(value);
  return Number.isNaN(date.valueOf()) ? value : date.toLocaleString("fa-AF");
}

function formatBytes(value: number) {
  if (!value) return "—";
  return value < 1024 * 1024
    ? `${Math.ceil(value / 1024).toLocaleString("fa-AF")} KB`
    : `${(value / (1024 * 1024)).toLocaleString("fa-AF", { maximumFractionDigits: 1 })} MB`;
}

function defaultExpiry() {
  const date = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
  const local = new Date(date.getTime() - date.getTimezoneOffset() * 60000);
  return local.toISOString().slice(0, 16);
}

export function StaffPrescriptionManager() {
  const [user, setUser] = useState<User | null>(null);
  const [records, setRecords] = useState<StaffPrescription[]>([]);
  const [count, setCount] = useState(0);
  const [page, setPage] = useState(1);
  const [nextPage, setNextPage] = useState<number | null>(null);
  const [previousPage, setPreviousPage] = useState<number | null>(null);
  const [query, setQuery] = useState("");
  const [appliedQuery, setAppliedQuery] = useState("");
  const [status, setStatus] = useState("");
  const [ordering, setOrdering] = useState("-created_at");
  const [busy, setBusy] = useState(true);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [selected, setSelected] = useState<StaffPrescription | null>(null);
  const [detailBusy, setDetailBusy] = useState(false);
  const [decision, setDecision] = useState<ReviewAction | null>(null);
  const pendingAction = decision?.kind;
  // Each opening gets a new identity, including a second review of the same patient.
  const activeDecision = useRef<ReviewAction | null>(null);
  const detailVersion = useRef(0);
  const currentSearch = useRef<symbol | null>(null);
  const pendingPacks = useRef(new Set<string>());
  const [checkingPacks, setCheckingPacks] = useState<string[]>([]);
  const submitting = useRef(false);
  const [actionForm, setActionForm] = useState<ActionForm>(emptyActionForm);
  const [fieldErrors, setFieldErrors] = useState<ApiError["fields"]>({});
  const [saving, setSaving] = useState(false);
  const [medicineQuery, setMedicineQuery] = useState("");
  const [medicineBusy, setMedicineBusy] = useState(false);
  const [medicineResults, setMedicineResults] = useState<Medicine[]>([]);
  const [authorizations, setAuthorizations] = useState<MedicineAuthorization[]>([]);

  const { locale } = useLocale();
  const local = useCallback((label: string) => staffText(locale, label), [locale]);
  const canReview = isPrescriptionReviewerRole(user?.role || "", user?.can_review_prescriptions);
  const assigned = assignedReviewer(canReview, user?.email, selected?.reviewer_email);

  const load = useCallback(async () => {
    setBusy(true);
    setError("");
    const params = new URLSearchParams({ ordering, page: String(page) });
    if (appliedQuery) params.set("search", appliedQuery);
    if (status) params.set("status", status);
    try {
      const [profile, payload] = await Promise.all([
        apiFetch<User>("auth/me/"),
        apiFetch<PageResult<StaffPrescription>>(`staff/prescriptions/?${params}`)
      ]);
      setUser(profile);
      setRecords(payload.results);
      setCount(payload.count);
      setNextPage(nextPageNumber(payload.next));
      setPreviousPage(nextPageNumber(payload.previous));
    } catch (reason) {
      setError(
        reason instanceof ApiError
          ? reason.message
          : local("نسخه‌ها دریافت نشد. اتصال را بررسی و دوباره تلاش کنید.")
      );
    } finally {
      setBusy(false);
    }
  }, [appliedQuery, ordering, page, status, local]);

  useEffect(() => {
    void load();
  }, [load]);

  useEffect(() => {
    const requested = new URLSearchParams(window.location.search).get("status");
    if (requested && prescriptionStatuses.some((value) => value === requested)) setStatus(requested);
  }, []);

  useEffect(() => setPage(1), [appliedQuery, ordering, status]);

  const dismissAction = useCallback(() => {
    activeDecision.current = null;
    currentSearch.current = null;
    pendingPacks.current.clear();
    setDecision(null);
    setCheckingPacks([]);
    setMedicineBusy(false);
    setMedicineResults([]);
    setMedicineQuery("");
    setAuthorizations([]);
    setActionForm(emptyActionForm);
    setFieldErrors({});
    setError("");
  }, []);

  const dismissDetail = useCallback(() => {
    if (submitting.current) return;
    detailVersion.current++;
    dismissAction();
    setSelected(null);
    setDetailBusy(false);
  }, [dismissAction]);

  useEffect(() => () => {
    detailVersion.current++;
    activeDecision.current = null;
  }, []);

  useEffect(() => {
    if (!selected && !detailBusy) return;
    const close = (event: KeyboardEvent) => {
      if (event.key === "Escape" && !submitting.current) {
        if (activeDecision.current) dismissAction();
        else dismissDetail();
      }
    };
    window.addEventListener("keydown", close);
    return () => window.removeEventListener("keydown", close);
  }, [detailBusy, dismissAction, dismissDetail, selected]);

  async function openDetail(id: string) {
    if (submitting.current) return;
    const version = ++detailVersion.current;
    dismissAction();
    setSelected(null);
    setDetailBusy(true);
    try {
      const detail = await apiFetch<StaffPrescription>(`staff/prescriptions/${id}/`);
      if (detailVersion.current !== version) return;
      if (detail.id !== id) throw new Error();
      setSelected(detail);
    } catch (reason) {
      if (detailVersion.current !== version) return;
      setError(reason instanceof ApiError ? reason.message : local("جزئیات نسخه دریافت نشد."));
    } finally {
      if (detailVersion.current === version) setDetailBusy(false);
    }
  }

  function search(event: FormEvent) {
    event.preventDefault();
    setAppliedQuery(query.trim());
  }

  function beginAction(action: PrescriptionAction) {
    if (!selected || submitting.current) return;
    dismissAction();
    const next = { kind: action, prescriptionId: selected.id };
    activeDecision.current = next;
    setDecision(next);
    setActionForm({
      ...emptyActionForm,
      expires_at: action === "approve" ? defaultExpiry() : ""
    });
  }

  function isCurrentDecision() {
    return !!decision && activeDecision.current === decision &&
      decision.prescriptionId === selected?.id;
  }

  function editMedicineQuery(value: string) {
    currentSearch.current = null;
    setMedicineBusy(false);
    setMedicineResults([]);
    setMedicineQuery(value);
  }

  async function searchMedicines() {
    if (!isCurrentDecision() || pendingAction !== "approve" || submitting.current) return;
    const search = Symbol();
    currentSearch.current = search;
    setMedicineBusy(true);
    setMedicineResults([]);
    setFieldErrors((current) => ({ ...current, authorized_items: "" }));
    try {
      const params = new URLSearchParams({
        prescription_required: "true",
        ordering: "name"
      });
      if (medicineQuery.trim()) params.set("search", medicineQuery.trim());
      const payload = await apiFetch<PageResult<Medicine>>(`medicines/?${params}`);
      if (isCurrentDecision() && currentSearch.current === search) setMedicineResults(payload.results);
    } catch (reason) {
      if (!isCurrentDecision() || currentSearch.current !== search) return;
      setError(reason instanceof ApiError ? reason.message : local("جستجوی دارو انجام نشد."));
    } finally {
      if (isCurrentDecision() && currentSearch.current === search) {
        currentSearch.current = null;
        setMedicineBusy(false);
      }
    }
  }

  async function addMedicine(medicine: Medicine) {
    if (!isCurrentDecision() || pendingAction !== "approve" || submitting.current ||
        pendingPacks.current.has(medicine.id) ||
        authorizations.some(item => item.medicine_id === medicine.id)) return;
    pendingPacks.current.add(medicine.id);
    setCheckingPacks([...pendingPacks.current]);
    try {
      const review = await apiFetch<{
        medicine_id: string; review_token: string; dispensing_status: string; sku: string;
        brand_name: string; strength: string; dosage_form: string; pack_size: string; manufacturer: string;
      }>(`staff/medicines/${medicine.id}/dispensing-review/`);
      if (!isCurrentDecision()) return;
      if (review.medicine_id !== medicine.id || review.sku !== medicine.sku ||
          review.dispensing_status !== "prescription" || !review.review_token) throw new Error();
      const item = {
        medicine_id: medicine.id,
        review_token: review.review_token,
        medicine_name: [review.sku, review.brand_name, review.strength, review.dosage_form, review.pack_size, review.manufacturer].filter(Boolean).join(" · "),
        max_quantity: 1,
        instructions: ""
      };
      setAuthorizations(current => current.some(row => row.medicine_id === medicine.id) ? current : [...current, item]);
    } catch {
      if (!isCurrentDecision()) return;
      setError(locale === "en" ? "Recheck the selected pack." : locale === "ps-AF"
        ? "ټاکل شوې بسته بیا وګورئ." : "بستهٔ انتخاب‌شده را دوباره بررسی کنید.");
    } finally {
      // An older request may finish after a new decision requested this same pack.
      if (isCurrentDecision()) {
        pendingPacks.current.delete(medicine.id);
        setCheckingPacks([...pendingPacks.current]);
      }
    }
  }

  function updateAuthorization(
    medicineId: string,
    key: "max_quantity" | "instructions",
    value: string
  ) {
    setAuthorizations((current) =>
      current.map((item) =>
        item.medicine_id === medicineId
          ? {
              ...item,
              [key]: key === "max_quantity" ? Number(value) : value
            }
          : item
      )
    );
  }

  async function performAction(event: FormEvent) {
    event.preventDefault();
    if (!selected || !pendingAction || !isCurrentDecision() || submitting.current ||
        currentSearch.current || pendingPacks.current.size ||
        (pendingAction === "approve" && !authorizations.length)) return;
    submitting.current = true;
    setSaving(true);
    setError("");
    setFieldErrors({});
    const payload: Record<string, unknown> = {
      customer_visible_note: actionForm.customer_visible_note.trim(),
      internal_staff_note: actionForm.internal_staff_note.trim()
    };
    if (pendingAction === "request-clarification") {
      payload.clarification_request = actionForm.clarification_request.trim();
    }
    if (pendingAction === "approve") {
      payload.expires_at = actionForm.expires_at
        ? new Date(actionForm.expires_at).toISOString()
        : "";
      payload.authorized_items = authorizations.map((item) => ({
        medicine_id: item.medicine_id,
        review_token: item.review_token,
        max_quantity: item.max_quantity,
        instructions: item.instructions.trim()
      }));
    }
    try {
      const updated = await apiFetch<StaffPrescription>(
        `staff/prescriptions/${selected.id}/${pendingAction}/`,
        { method: "POST", body: JSON.stringify(payload) }
      );
      if (!isCurrentDecision()) return;
      if (updated.id !== selected.id) throw new Error();
      setSelected(updated);
      dismissAction();
      setNotice(`${local(prescriptionActionLabels[pendingAction])} ✓`);
      await load();
    } catch (reason) {
      if (!isCurrentDecision()) return;
      if (reason instanceof ApiError) {
        setError(reason.message);
        setFieldErrors(reason.fields);
      } else {
        setError(local("عملیات انجام نشد. دوباره تلاش کنید."));
      }
    } finally {
      submitting.current = false;
      setSaving(false);
    }
  }

  const actions = useMemo(
    () => allowedPrescriptionActions(selected?.status || "", canReview && (selected?.status === "SUBMITTED" || assigned)),
    [canReview, selected?.status, assigned]
  );

  return (
    <section className="staff-page staff-prescriptions">
      <header className="staff-page-heading">
        <div>
          <span className="staff-eyebrow">{local("عملیات نسخه‌های طبی")}</span>
          <h1>{local("بررسی نسخه‌ها")}</h1>
          <p>{local("فایل محافظت‌شده، سابقه، توضیحات و تصمیم داروساز را در یک جریان کامل مدیریت کنید.")}</p>
        </div>

      </header>

      {notice && <p className="staff-cms-notice" role="status">{notice}</p>}
      {error && !selected && <p className="form-error" role="alert">{error}</p>}

      <div className="staff-toolbar staff-prescription-toolbar">
        <form onSubmit={search} role="search">
          <input
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder={local("نام مریض، ایمیل یا شماره تماس…")}
            aria-label={local("جستجوی نسخه")}
          />
          <button>{local("جستجو")}</button>
        </form>
        <select value={status} onChange={(event) => setStatus(event.target.value)} aria-label={local("فیلتر وضعیت")}>
          <option value="">{local("همه وضعیت‌ها")}</option>
          {prescriptionStatuses.map((value) => (
            <option value={value} key={value}>{local(prescriptionStatusLabels[value])}</option>
          ))}
        </select>
        <select value={ordering} onChange={(event) => setOrdering(event.target.value)} aria-label={local("مرتب‌سازی")}>
          <option value="-created_at">{local("تازه‌ترین")}</option>
          <option value="created_at">{local("قدیمی‌ترین")}</option>
          <option value="-updated_at">{local("آخرین تغییر")}</option>
          <option value="review_started_at">{local("زمان آغاز بررسی")}</option>
        </select>
        <button className="staff-refresh" onClick={() => void load()} disabled={busy}>{local("تازه‌سازی")}</button>
        <span className="staff-result-count">{count.toLocaleString(locale)} {local("نسخه")}</span>
      </div>

      <div className="staff-table-card">
        {busy ? (
          <div className="staff-table-state" role="status"><span className="staff-loader" />{local("در حال دریافت نسخه‌ها…")}</div>
        ) : error ? (
          <div className="staff-table-state error"><strong>{local("دریافت نسخه‌ها ناموفق بود")}</strong><span>{error}</span><button onClick={() => void load()}>{local("تلاش دوباره")}</button></div>
        ) : records.length === 0 ? (
          <div className="staff-table-state"><strong>{local("نسخه‌ای پیدا نشد")}</strong><span>{local("فیلتر یا عبارت جستجو را تغییر دهید.")}</span></div>
        ) : (
          <div className="staff-table-scroll">
            <table>
              <thead><tr><th>{local("مریض / مشتری")}</th><th>{local("فایل")}</th><th>{local("وضعیت")}</th><th>{local("بررسی‌کننده")}</th><th>{local("ارسال")}</th><th>{local("عملیات")}</th></tr></thead>
              <tbody>
                {records.map((item) => (
                  <tr key={item.id}>
                    <td><strong>{item.patient_name || local("نام ثبت نشده")}</strong><small className="staff-cms-latin">{item.customer_email}</small></td>
                    <td>{item.content_type === "application/pdf" ? "PDF" : local("تصویر")}<small className="staff-cms-latin">{item.original_filename}</small></td>
                    <td><span className={`staff-status status-${item.status}`}>{local(prescriptionStatusLabels[item.status as keyof typeof prescriptionStatusLabels]) || item.status}</span></td>
                    <td>{item.reviewer_email || local("تخصیص نشده")}</td>
                    <td>{dateTime(item.created_at)}</td>
                    <td><button className="staff-table-action" onClick={() => void openDetail(item.id)} disabled={detailBusy}>{local("مشاهده و بررسی")}</button></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {(previousPage || nextPage) && (
        <div className="staff-pagination">
          <button disabled={!previousPage || busy} onClick={() => previousPage && setPage(previousPage)}>{local("صفحه قبل")}</button>
          <span>{local("صفحه")} {page.toLocaleString(locale)}</span>
          <button disabled={!nextPage || busy} onClick={() => nextPage && setPage(nextPage)}>{local("صفحه بعد")}</button>
        </div>
      )}

      {selected && (
        <div className="staff-modal-backdrop" onMouseDown={(event) => { if (event.target === event.currentTarget) dismissDetail(); }}>
          <section className="staff-modal staff-prescription-modal" role="dialog" aria-modal="true" aria-labelledby="prescription-detail-title">
            <header>
              <div><span className="staff-eyebrow">{local("جزئیات و تصمیم داروساز")}</span><h2 id="prescription-detail-title">{local("نسخه")} {selected.patient_name || selected.customer_email}</h2></div>
              <button aria-label={local("بستن پنجره")} onClick={dismissDetail} disabled={saving}>×</button>
            </header>
            <div className="staff-prescription-detail">
              <div className="staff-prescription-summary">
                <span className={`staff-status status-${selected.status}`}>{local(prescriptionStatusLabels[selected.status as keyof typeof prescriptionStatusLabels]) || selected.status}</span>
                <bdi dir="ltr">{selected.id}</bdi>
                <span>{local("ارسال:")} {dateTime(selected.created_at)}</span>
              </div>

              <div className="staff-prescription-grid">
                <article className="staff-prescription-document">
                  <div className="staff-panel-heading">
                    <div><span className="staff-eyebrow">{local("فایل محافظت‌شده")}</span><h3>{selected.original_filename}</h3></div>
                    {assigned && <a href={`/api/backend/staff/prescriptions/${selected.id}/file/?download=1`} download>
                      {locale === "en" ? "Download" : locale === "ps-AF" ? "کښته کول" : "دانلود"}
                    </a>}
                  </div>
                  {!assigned ? (
                    <p>{locale === "en" ? "Only the assigned pharmacist can open this file." :
                      locale === "ps-AF" ? "یوازې ټاکل شوی فارمسست دا فایل پرانیستلای شي." :
                      "فقط فارمسست تعیین‌شده می‌تواند این فایل را باز کند."}</p>
                  ) : selected.content_type.startsWith("image/") && (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={`/api/backend/staff/prescriptions/${selected.id}/file/`} alt={local("نسخه ارسال‌شده مشتری")} />
                  )}
                  <small>{selected.content_type || local("نوع نامشخص")} · {formatBytes(selected.size_bytes)}</small>
                </article>

                <article className="staff-prescription-facts">
                  <h3>{local("اطلاعات نسخه")}</h3>
                  <dl>
                    <div><dt>{local("مشتری")}</dt><dd>{selected.customer_email}</dd></div>
                    <div><dt>{local("نام مریض")}</dt><dd>{selected.patient_name || "—"}</dd></div>
                    <div><dt>{local("تماس")}</dt><dd><bdi dir="ltr">{selected.contact_phone || "—"}</bdi></dd></div>
                    <div><dt>{local("ترجیح تحویل")}</dt><dd>{selected.delivery_preference || "—"}</dd></div>
                    <div><dt>{local("بررسی‌کننده")}</dt><dd>{selected.reviewer_email || "—"}</dd></div>
                    <div><dt>{local("آغاز بررسی")}</dt><dd>{dateTime(selected.review_started_at)}</dd></div>
                    <div><dt>{local("پایان بررسی")}</dt><dd>{dateTime(selected.reviewed_at)}</dd></div>
                    <div><dt>{local("اعتبار تا")}</dt><dd>{dateTime(selected.expires_at)}</dd></div>
                  </dl>
                  {selected.customer_note && <div className="staff-prescription-note"><strong>{local("یادداشت مشتری")}</strong><p>{selected.customer_note}</p></div>}
                  {selected.clarification_request && <div className="staff-prescription-note warning"><strong>{local("درخواست توضیح")}</strong><p>{selected.clarification_request}</p></div>}
                  {selected.customer_response && <div className="staff-prescription-note success"><strong>{local("پاسخ مشتری")}</strong><p>{selected.customer_response}</p></div>}
                  {selected.internal_staff_note && <div className="staff-prescription-note private"><strong>{local("یادداشت داخلی")}</strong><p>{selected.internal_staff_note}</p></div>}
                </article>
              </div>

              {selected.authorized_medicines.length > 0 && <article className="staff-prescription-authorized"><h3>{local("داروهای مجاز")}</h3>{selected.authorized_medicines.map((item) => <div key={item.id}><strong>{item.medicine_name}</strong><span>{local("حداکثر")} {item.max_quantity.toLocaleString(locale)}</span><p>{item.instructions || local("بدون دستور اضافی")}</p></div>)}</article>}

              <article className="staff-prescription-actions">
                <div><h3>{local("عملیات معتبر")}</h3>{canReview ? <p>{local("فقط عملیات مجاز برای وضعیت فعلی نمایش داده می‌شود.")}</p> : <p className="form-error">{local("نقش شما اجازه تصمیم‌گیری درباره نسخه را ندارد.")}</p>}</div>
                <div>{actions.map((action) => <button key={action} className={action === "reject" ? "staff-danger-action" : "staff-primary-action"} onClick={() => beginAction(action)}>{local(prescriptionActionLabels[action])}</button>)}{canReview && actions.length === 0 && <span>{local("این وضعیت عملیات تازه‌ای برای داروساز ندارد.")}</span>}</div>
              </article>

              <article className="staff-prescription-history">
                <h3>{local("سابقه کامل")}</h3>
                {selected.history.length ? <ol>{selected.history.map((item) => <li key={item.id}><span className={`staff-status status-${item.to_status}`}>{local(prescriptionStatusLabels[item.to_status as keyof typeof prescriptionStatusLabels]) || item.to_status}</span><div><strong>{item.action.replaceAll("_", " ")}</strong><small>{dateTime(item.created_at)} · {item.actor_email || local("سیستم")}</small>{item.customer_visible_note && <p>{item.customer_visible_note}</p>}{item.internal_staff_note && <p className="private">{local("داخلی:")} {item.internal_staff_note}</p>}</div></li>)}</ol> : <p>{local("سابقه‌ای ثبت نشده است.")}</p>}
              </article>
            </div>
          </section>
        </div>
      )}

      {selected && pendingAction && (
        <div className="staff-modal-backdrop staff-action-backdrop">
          <section className="staff-modal staff-action-modal" role="alertdialog" aria-modal="true" aria-labelledby="prescription-action-title">
            <header><div><span className="staff-eyebrow">{local("تأیید عملیات")}</span><h2 id="prescription-action-title">{local(prescriptionActionLabels[pendingAction])}</h2></div><button aria-label={local("بستن پنجره")} onClick={dismissAction} disabled={saving}>×</button></header>
            <form className="staff-cms-form" onSubmit={performAction}>
              {pendingAction === "request-clarification" && <label className="staff-form-wide"><span>{local("پیام توضیح برای مشتری *")}</span><textarea value={actionForm.clarification_request} onChange={(event) => setActionForm((current) => ({ ...current, clarification_request: event.target.value }))} required aria-invalid={Boolean(fieldMessage(fieldErrors, "clarification_request"))} />{fieldMessage(fieldErrors, "clarification_request") && <em>{fieldMessage(fieldErrors, "clarification_request")}</em>}</label>}
              {pendingAction === "approve" && <><label><span>{local("اعتبار نسخه تا *")}</span><input type="datetime-local" value={actionForm.expires_at} onChange={(event) => setActionForm((current) => ({ ...current, expires_at: event.target.value }))} required aria-invalid={Boolean(fieldMessage(fieldErrors, "expires_at"))} />{fieldMessage(fieldErrors, "expires_at") && <em>{fieldMessage(fieldErrors, "expires_at")}</em>}</label><div className="staff-medicine-picker staff-form-wide"><label htmlFor="prescription-medicine-search">{local("جستجوی داروی نسخه‌ای *")}</label><div><input id="prescription-medicine-search" value={medicineQuery} onChange={(event) => editMedicineQuery(event.target.value)} disabled={saving} placeholder={local("نام یا SKU…")} /><button type="button" onClick={() => void searchMedicines()} disabled={saving || medicineBusy}>{medicineBusy ? "…" : local("جستجو")}</button></div>{medicineResults.length > 0 && <div className="staff-prescription-medicine-results">{medicineResults.map((medicine) => <button type="button" key={medicine.id} onClick={() => addMedicine(medicine)} disabled={saving || checkingPacks.includes(medicine.id) || authorizations.some((item) => item.medicine_id === medicine.id)}>{medicine.brand_name_dari || medicine.brand_name}<small>{medicine.sku}</small></button>)}</div>}{authorizations.map((item) => <div className="staff-authorization-row" key={item.medicine_id}><strong>{item.medicine_name}</strong><label><span>{local("حداکثر تعداد")}</span><input type="number" min="1" max="100" value={item.max_quantity} onChange={(event) => updateAuthorization(item.medicine_id, "max_quantity", event.target.value)} required /></label><label><span>{local("دستور مصرف")}</span><input value={item.instructions} onChange={(event) => updateAuthorization(item.medicine_id, "instructions", event.target.value)} /></label><button type="button" className="danger" onClick={() => setAuthorizations((current) => current.filter((entry) => entry.medicine_id !== item.medicine_id))}>{local("حذف")}</button></div>)}{fieldMessage(fieldErrors, "authorized_items") && <em>{fieldMessage(fieldErrors, "authorized_items")}</em>}</div></>}
              <label className="staff-form-wide"><span>{pendingAction === "reject" ? local("دلیل قابل مشاهده برای مشتری *") : local("یادداشت قابل مشاهده برای مشتری")}</span><textarea value={actionForm.customer_visible_note} onChange={(event) => setActionForm((current) => ({ ...current, customer_visible_note: event.target.value }))} required={pendingAction === "reject"} aria-invalid={Boolean(fieldMessage(fieldErrors, "customer_visible_note"))} />{fieldMessage(fieldErrors, "customer_visible_note") && <em>{fieldMessage(fieldErrors, "customer_visible_note")}</em>}</label>
              <label className="staff-form-wide"><span>{local("یادداشت داخلی کارکنان")}</span><textarea value={actionForm.internal_staff_note} onChange={(event) => setActionForm((current) => ({ ...current, internal_staff_note: event.target.value }))} />{fieldMessage(fieldErrors, "internal_staff_note") && <em>{fieldMessage(fieldErrors, "internal_staff_note")}</em>}</label>
              {error && <p className="form-error staff-form-wide" role="alert">{error}</p>}
              <p className="staff-confirm-copy staff-form-wide">{local("این تغییر در سابقه نسخه ثبت می‌شود و مشتری وضعیت تازه را خواهد دید.")}</p>
              <footer className="staff-modal-actions staff-form-wide"><button type="button" onClick={dismissAction} disabled={saving}>{local("انصراف")}</button><button className={pendingAction === "reject" ? "staff-danger-action" : "staff-primary-action"} disabled={saving || medicineBusy || checkingPacks.length > 0 || (pendingAction === "approve" && !authorizations.length)}>{saving ? local("در حال ثبت…") : `${local("تأیید")} ${local(prescriptionActionLabels[pendingAction])}`}</button></footer>
            </form>
          </section>
        </div>
      )}
    </section>
  );
}
