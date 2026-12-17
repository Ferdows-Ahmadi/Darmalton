"use client";

import Link from "next/link";
import { useState } from "react";
import { useLocale } from "@/components/LocaleProvider";
import { Pages, useStaffText, useWorklist, useWorklistActions } from "@/components/staff/worklist";
import type { PageResult } from "@/lib/types";
import "../worklist.css";

type Decision = {
  medicine_id: string; sku: string; review_eligible: boolean; review_token: string;
  brand_name: string; generic_name: string; strength: string; pack_size: string;
  dosage_form: string; manufacturer: string; dispensing_status: string;
};
type Branch = { id: string; name: string };
type Batch = { id: string; branch: string; sku: string; batch_number: string; expiry_date: string };
type Recall = { id: string; batch: string; reference: string; reason: string; resolved_at: string | null; disposition: string };
type Followup = { id: string; order: string; order_number: string; initial_status: string; completed_at: string | null; outcome: string };
type Pack = { id: string; sku: string; blockers: string[]; checks: string[] };

export default function ClinicalSafety() {
  const t = useStaffText();
  const { locale } = useLocale();
  const { busy, submit, refresh, revision, message } = useWorklistActions();
  const [selectedPack, setSelectedPack] = useState("");
  const [branch, setBranch] = useState("");
  const [query, setQuery] = useState("");
  const [recallId, setRecallId] = useState("");
  const [recallPage, setRecallPage] = useState(1);
  const [batchPage, setBatchPage] = useState(1);
  const [packPage, setPackPage] = useState(1);
  const [taskPage, setTaskPage] = useState(1);
  const base = "staff/recalls/";
  const branches = useWorklist<Branch[]>(base + "branches/", revision);
  const scope = branch || branches.data?.[0]?.id;
  const packs = useWorklist<PageResult<Pack>>(scope ? "staff/branches/" + scope + "/pack-readiness/?page=" + packPage : "", revision);
  const recalls = useWorklist<PageResult<Recall>>(scope ? base + "?page=" + recallPage : "", revision);
  const batches = useWorklist<PageResult<Batch>>(scope && query ? base + "batches/?search=" + encodeURIComponent(query) + "&page=" + batchPage : "", revision);
  const tasks = useWorklist<PageResult<Followup>>(recallId ? base + recallId + "/followups/?page=" + taskPage : "", revision);
  const reviewPath = selectedPack ? "staff/medicines/" + selectedPack + "/dispensing-review/" : "";
  const selected = useWorklist<Decision>(reviewPath, revision);
  const snapshot = selected.data;
  const decisions: Record<string, string> = {
    prescription: t("Prescription required", "نسخه لازم است", "نسخه اړینه ده"),
    non_prescription: t("Non-prescription", "بدون نسخه", "بې نسخې"),
    unverified: t("Unverified · block sale", "تأییدنشده · توقف فروش", "ناتایید شوی · پلور بند کړئ")
  };
  const checks: Record<string, string> = {
    pack_inactive: t("Inactive pack", "بسته غیرفعال است", "بسته غیر فعاله ده"),
    dispensing_unverified: t("Dispensing decision required", "تصمیم فارمسست لازم است", "د فارمسست پرېکړه اړینه ده"),
    no_eligible_batch: t("No eligible stock", "موجودی قابل فروش نیست", "د پلور وړ موجودي نشته"),
    missing_positive_price: t("Check price", "قیمت بررسی شود", "بیه وګورئ"),
    verify_image_rights: t("Verify image rights", "حق استفاده از تصویر بررسی شود", "د انځور اجازه وګورئ"),
    verify_physical_pack: t("Check physical pack", "بستهٔ اصلی بررسی شود", "اصلي بسته وګورئ"),
    no_catalogue_photo_uploaded: t("Photo missing", "عکس موجود نیست", "انځور نشته"),
    missing_manufacturer: t("Manufacturer missing", "تولیدکننده ثبت نشده", "جوړوونکی نشته"),
    missing_pack_size: t("Pack size missing", "اندازهٔ بسته ثبت نشده", "د بستې اندازه نشته"),
  };
  const unavailable = t("No clinical branch assigned or access unavailable.", "شعبهٔ مسلکی تعیین نشده یا دسترسی ممکن نیست.", "د مسلکي کار څانګه نه ده ټاکل شوې یا لاسرسی نشته.");
  return <main className="staff-worklist" dir={locale === "en" ? "ltr" : "rtl"}>
    <header><h1>{t("Recalls and pack review", "فراخوان و بررسی اقلام", "د توکو بېرته غوښتنه او کتنه")}</h1>
      <button type="button" onClick={refresh}>{t("Refresh", "تازه‌سازی", "تازه کول")}</button>
    </header>
    {message && <p role="status">{message}</p>}
    {(branches.failed || branches.data?.length === 0) && <p role="alert">{unavailable}</p>}
    {[recalls, batches, tasks, packs, selected].some(r => r.failed) && <p role="alert">{t("Refresh to reload the list.", "برای بارگیری دوباره فهرست را تازه کنید.", "د لړلیک لپاره پاڼه تازه کړئ.")}</p>}
    {scope && <>
      <section>
        <h2>{t("Hold a batch and open a recall", "قرنطین و فراخوان بچ", "د بستې قرنطین او بېرته غوښتنه")}</h2>
        <form onSubmit={event => {
          event.preventDefault();
          setQuery(String(new FormData(event.currentTarget).get("search")).trim());
          setBatchPage(1);
        }}>
          <label>{t("Batch number or SKU", "شمارهٔ بچ یا کود قلم", "د بستې شمېره یا د توکي کوډ")}
            <input name="search" required maxLength={100} />
          </label>
          <button type="submit">{t("Find batch", "جستجوی بچ", "بسته ولټوئ")}</button>
        </form>
        {batches.data?.count === 0 && <p>{t("No matching batches", "بچ پیدا نشد", "بسته ونه موندل شوه")}</p>}
        {batches.data?.results.map(batch => <article key={batch.id}>
          <strong>{batch.branch} · <bdi>{batch.sku} / {batch.batch_number} · {batch.expiry_date}</bdi></strong>
          <form onSubmit={async event => {
            event.preventDefault();
            const fields = new FormData(event.currentTarget);
            if (await submit(base, { batch: batch.id, reference: fields.get("reference"), reason: fields.get("reason") })) {
              setQuery("");
              setRecallPage(1);
            }
          }}>
            <label>{t("Incident reference", "مرجع رویداد", "د پېښې شمېره")}<input name="reference" required maxLength={100} /></label>
            <label>{t("Reason for recall", "دلیل فراخوان", "د بېرته غوښتنې لامل")}<input name="reason" required maxLength={460} /></label>
            <button type="submit" disabled={busy}>{t("Quarantine and open recall", "قرنطین و ثبت فراخوان", "قرنطین او ثبت")}</button>
          </form>
        </article>)}
        <Pages result={batches.data} page={batchPage} change={setBatchPage} />
      </section>
      <section>
        <h2>{t("Recall history", "تاریخچهٔ فراخوان", "د بېرته غوښتنو مخینه")}</h2>
        {recalls.data?.count === 0 && <p>{t("No recalls recorded.", "فراخوانی ثبت نشده است.", "کومه بېرته غوښتنه نه ده ثبت شوې.")}</p>}
        {recalls.data?.results.map(row => <article key={row.id}>
          <header><h3>{row.reference}</h3>
            <button type="button" aria-expanded={recallId === row.id} onClick={() => {
              setTaskPage(1);
              setRecallId(recallId === row.id ? "" : row.id);
            }}>{t("Affected orders", "سفارش‌های متأثر", "اغېزمنې سپارښتنې")}</button>
          </header>
          <p>{row.reason}</p>
          {row.resolved_at && <p>{t("Closed", "بسته شد", "وتړل شوه")} · {row.disposition}</p>}
          {recallId === row.id && tasks.data && <>
            {tasks.data.results.map(task => <div key={task.id}>
              <Link href={"/staff/orders?search=" + encodeURIComponent(task.order_number)} prefetch={false}><bdi>{task.order_number}</bdi></Link>
              {task.completed_at ? <p>{task.outcome}</p> : <form onSubmit={event => {
                event.preventDefault();
                void submit(base + row.id + "/follow-up/", { order: task.order, outcome: new FormData(event.currentTarget).get("outcome") });
              }}>
                <label>{t("Follow-up outcome", "نتیجهٔ پیگیری", "د تعقیب پایله")}<input name="outcome" required maxLength={460} /></label>
                <button type="submit" disabled={busy}>{t("Record outcome", "ثبت نتیجه", "پایله ثبت کړئ")}</button>
              </form>}
            </div>)}
            <Pages page={taskPage} result={tasks.data} change={setTaskPage} />
            {!row.resolved_at && <form onSubmit={event => {
              event.preventDefault();
              void submit(base + row.id + "/resolve/", { disposition: new FormData(event.currentTarget).get("disposition") });
            }}>
              <label>{t("Final disposition", "تصمیم نهایی", "وروستۍ پرېکړه")}<input name="disposition" required maxLength={460} /></label>
              <button type="submit" disabled={busy || tasks.data.results.some(task => !task.completed_at)}>{t("Close recall", "بستن فراخوان", "پېښه وتړئ")}</button>
            </form>}
          </>}
        </article>)}
        <Pages page={recallPage} result={recalls.data} change={setRecallPage} />
      </section>
      <section>
        <header><h2>{t("Pack review", "بررسی بسته‌ها", "د بستو کتنه")}</h2>
          <label>{t("Branch", "شعبه", "څانګه")}<select value={scope} onChange={event => {
            setBranch(event.target.value);
            setPackPage(1);
          }}>{branches.data?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
        </header>
        {packs.data?.results.map(pack => <div key={pack.id}>
          <strong><bdi>{pack.sku}</bdi></strong>
          <p>{pack.blockers.map(key => checks[key]).join(" · ")}</p>
          <small>{pack.checks.map(key => checks[key]).join(" · ")}</small>
          <button type="button" aria-expanded={selectedPack === pack.id} onClick={() => setSelectedPack(selectedPack === pack.id ? "" : pack.id)}>
            {t("Review dispensing", "بررسی شرایط عرضه", "د ورکړې ارزونه")}
          </button>
          {snapshot?.medicine_id === pack.id && <article key={snapshot.review_token}>
            <strong>{[snapshot.sku, snapshot.brand_name, snapshot.generic_name, snapshot.strength, snapshot.dosage_form, snapshot.pack_size, snapshot.manufacturer].filter(Boolean).join(" · ")}</strong>
            <p>{decisions[snapshot.dispensing_status]}</p>
            {snapshot.review_eligible ? <form onSubmit={async event => {
              event.preventDefault();
              const fields = new FormData(event.currentTarget);
              if (await submit(reviewPath, { review_token: snapshot.review_token, classification: fields.get("classification"), evidence: fields.get("evidence") })) setSelectedPack("");
            }}>
              <label>{t("Pharmacist decision for this pack", "تصمیم فارمسست برای این بسته", "د دې بستې لپاره د فارمسست پرېکړه")}
                <select name="classification" required defaultValue=""><option value="">—</option>
                  {Object.entries(decisions).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
                </select></label>
              <label>{t("Local authority or reason for withdrawal", "مرجع محلی یا دلیل لغو تأیید", "سیمه‌ییزه مرجع یا د تایید لغوه کولو لامل")}
                <input name="evidence" required maxLength={300} /></label>
              <button type="submit" disabled={busy}>{t("Record decision", "ثبت تصمیم", "پرېکړه ثبت کړئ")}</button>
            </form> : <p>{t("Verify the source and complete pack details first.", "نخست منبع و مشخصات بسته را بررسی کنید.", "لومړی سرچینه او د بستې معلومات وګورئ.")}</p>}
          </article>}
        </div>)}
        <Pages page={packPage} result={packs.data} change={setPackPage} />
      </section>
    </>}
  </main>;
}
