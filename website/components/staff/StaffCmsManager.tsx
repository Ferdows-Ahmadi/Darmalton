"use client";

import Image from "next/image";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { apiFetch, ApiError, backendProxyPath } from "@/lib/api";
import {
  cmsRecordTitle,
  cmsResourceConfigs,
  cmsVisibility,
  toApiDateTime,
  toLocalDateTime,
  validateCmsSchedule,
  type CmsRecord,
  type CmsResource,
} from "@/lib/staff-cms";
import { staffNavigation } from "@/lib/staff-navigation";
import type { Medicine, PageResult } from "@/lib/types";
import { StaffIcon } from "./StaffIcon";
import { useStaffProfile } from "./StaffShell";
import { Pages, useStaffText, useWorklist } from "./worklist";
import css from "./StaffCmsManager.module.css";

type Translate = ReturnType<typeof useStaffText>;
type Mode = "edit" | "preview" | "publish" | "archive" | "unpublish";
type Editor = { mode: Mode; row?: CmsRecord };
type Options = Record<string, string>;

function words(t: Translate) {
  const places: Options = {
    HOME_HERO: t("Main home banner", "بنر اصلی خانه", "د کور اصلي بینر"),
    HOME_SECONDARY: t("Second home banner", "بنر دوم خانه", "د کور دویم بینر"),
    CATALOGUE: t("Shop", "فروشگاه", "پلورنځی"),
    GLOBAL: t("Across the site", "سراسر سایت", "ټول سایټ"),
    HOME: t("Home", "خانه", "کور"),
    CHECKOUT: t("Checkout", "تسویه حساب", "تادیه"),
    HOME_FEATURED: t("Home · Featured", "خانه · ویژه", "کور · ځانګړي"),
    HOME_RECOMMENDED: t("Home · Recommended", "خانه · پیشنهادی", "کور · وړاندیز شوي"),
    CATALOGUE_FEATURED: t("Shop · Featured", "فروشگاه · ویژه", "پلورنځی · ځانګړي"),
  };
  const states: Options = {
    DRAFT: t("Draft", "پیش‌نویس", "مسوده"),
    ARCHIVED: t("Archived", "آرشیف", "آرشیف"),
    INACTIVE: t("Disabled", "غیرفعال", "غیر فعال"),
    SCHEDULED: t("Scheduled", "زمان‌بندی شده", "مهالوېش شوی"),
    EXPIRED: t("Expired", "منقضی", "پای ته رسېدلی"),
    PUBLISHED: t("Published", "نشر شده", "خپور شوی"),
  };
  const audience: Options = {
    BOTH: t("Website and app", "سایت و اپلیکیشن", "وېبپاڼه او اپلېکېشن"),
    WEB: t("Website only", "فقط سایت", "یوازې وېبپاڼه"),
    APP: t("App only", "فقط اپلیکیشن", "یوازې اپلېکېشن"),
  };
  const pages: Options = {
    about: t("About us", "دربارۀ ما", "زموږ په اړه"),
    contact: t("Contact", "تماس", "اړیکه"),
    privacy: t("Privacy", "حریم خصوصی", "محرمیت"),
    terms: t("Terms", "شرایط", "شرایط"),
    "delivery-policy": t("Delivery policy", "پالیسی تحویل", "د سپارلو تګلاره"),
  };
  return {
    places,
    states,
    audience,
    pages,
    edit: t("Edit", "ویرایش", "سمول"),
    preview: t("Preview", "پیش‌نمایش", "مخکتنه"),
    publish: t("Publish", "نشر", "خپرول"),
    unpublish: t("Unpublish", "توقف نشر", "خپرول بند کړئ"),
    archive: t("Archive", "آرشیف", "آرشیف"),
    close: t("Close", "بستن", "تړل"),
    placement: t("Placement", "جایگاه", "ځای"),
    order: t("Display order", "ترتیب نمایش", "د ښودلو ترتیب"),
    title: t("Title", "عنوان", "سرلیک"),
    body: t("Text", "متن", "متن"),
    label: t("Label", "برچسب", "نښه"),
    summary: t("Summary", "خلاصه", "لنډیز"),
    alt: t("Image description", "توضیح تصویر", "د انځور تشریح"),
    action: t("Link text", "متن لینک", "د تړوني متن"),
    source: t("Author or source", "نویسنده یا منبع", "لیکوال یا سرچینه"),
    activate: t("Enable", "فعال کردن", "فعالول"),
    deactivate: t("Disable", "غیرفعال کردن", "غیر فعالول"),
    search: t("Search", "جستجو", "لټون"),
    empty: t("No matching content", "محتوای مطابق یافت نشد", "اړونده منځپانګه ونه موندل شوه"),
    loading: t("Loading…", "در حال دریافت…", "بارېږي…"),
    save: t("Save changes", "ذخیره تغییرات", "بدلونونه ثبت کړئ"),
    draft: t("Save draft", "ذخیرۀ پیش‌نویس", "مسوده ثبت کړئ"),
    clinical: t(
      "Health articles need a source and a pharmacist’s review. Editing returns the article to draft.",
      "مقالۀ صحی به منبع و بررسی فارمسست نیاز دارد. ویرایش آن را به پیش‌نویس برمی‌گرداند.",
      "روغتیایي مقاله سرچینې او د درمل جوړونکي کتنې ته اړتیا لري. تر سمون وروسته بیا مسوده کېږي.",
    ),
    reload: t("Refresh", "تازه‌سازی", "تازه کول"),
  };
}

function options(choices: Options) {
  return Object.entries(choices).map(([code, label]) => (
    <option value={code} key={code}>
      {label}
    </option>
  ));
}

function imageURL(resource: CmsResource, row?: CmsRecord, mobile = false) {
  return row && (mobile ? row.mobile_image_url : row.image_url)
    ? backendProxyPath(
        "cms/" +
          resource +
          "/" +
          row.id +
          "/" +
          (mobile ? "mobile-image" : "image") +
          "?v=" +
          encodeURIComponent(row.updated_at),
      )
    : "";
}

function useImage(file?: File) {
  const [url, setURL] = useState("");
  useEffect(() => {
    const path = file ? URL.createObjectURL(file) : "";
    setURL(path);
    return () => {
      if (path) URL.revokeObjectURL(path);
    };
  }, [file]);
  return url;
}

function toTitle(row: CmsRecord, t: Translate) {
  const fallback = cmsRecordTitle(row);
  return t(row.title || row.medicine_name || fallback, fallback, row.title_pashto || fallback);
}

function describe(error: unknown, t: Translate) {
  if (!(error instanceof ApiError) || error.status >= 500)
    return t(
      "Connection interrupted. Check the list before retrying.",
      "ارتباط قطع شد. پیش از کوشش دوباره، فهرست را بررسی کنید.",
      "اړیکه پرې شوه. تر بیا هڅې مخکې لړلیک وګورئ.",
    );
  if (error.status === 403)
    return t(
      "This action requires additional permissions.",
      "این کار به صلاحیت بیشتر نیاز دارد.",
      "دې کار ته نورې اجازې پکار دي.",
    );
  const invalid = Object.keys(error.fields);
  if (invalid.includes("slug"))
    return t(
      "Choose a different page address. It must be unique.",
      "نشانی دیگری برای صفحه انتخاب کنید. نشانی باید یکتا باشد.",
      "بله ځانګړې پته وټاکئ.",
    );
  if (invalid.includes("reviewed_version"))
    return t(
      "The article has changed. Refresh and review it again.",
      "مقاله تغییر کرده است. تازه و دوباره بررسی کنید.",
      "مقاله بدله شوې. بیا یې وګورئ.",
    );
  if (invalid.includes("author_source"))
    return t(
      "Add an author or source first.",
      "نخست نویسنده یا منبع را اضافه کنید.",
      "لومړی لیکوال یا سرچینه ولیکئ.",
    );
  if (invalid.some((key) => key.startsWith("action_")))
    return t(
      "Enter both the link text and a valid URL.",
      "آدرس معتبر و متن لینک را وارد کنید.",
      "د تړوني متن او سمه پته ولیکئ.",
    );
  if (invalid.some((key) => key.includes("image")))
    return t(
      "Use a JPEG, PNG or WebP image, 128–6000 px per side, up to 5 MB.",
      "تصویر JPG، PNG یا WebP با ابعاد ۱۲۸ تا ۶۰۰۰ پیکسل و حداکثر ۵ مگابایت انتخاب کنید.",
      "انځور JPG، PNG یا WebP، له ۱۲۸ تر ۶۰۰۰ پکسله او تر ۵ مېګابایټه وټاکئ.",
    );
  return t(
    "Check the fields, dates and any duplicate placements.",
    "معلومات، تاریخ‌ها و جایگاه‌های تکراری را بررسی کنید.",
    "معلومات، نېټې او تکراري ځایونه وګورئ.",
  );
}

export function StaffCmsManager({ resource }: { resource: CmsResource }) {
  const t = useStaffText(),
    w = words(t),
    profile = useStaffProfile(),
    conf = cmsResourceConfigs[resource];
  const [modal, setModal] = useState<Editor>(),
    [page, setPage] = useState(1),
    [revision, reload] = useState(0);
  const [search, setSearch] = useState(""),
    [state, setState] = useState(""),
    [message, setMessage] = useState(""),
    [busy, setBusy] = useState(false);
  const path =
    conf.endpoint +
    "?" +
    new URLSearchParams({
      status: state,
      search,
      ordering: "display_order,-updated_at",
      page: String(page),
      page_size: "15",
    });
  const result = useWorklist<PageResult<CmsRecord>>(profile.access.content ? path : "", revision);
  const label = staffNavigation.find(([href]) => href === "/staff/cms/" + resource)![1];
  const clinical = resource === "health-articles",
    reviewer = !!profile.can_review_prescriptions;
  const create = t("Add new", "افزودن", "زیاتول");
  if (!profile.access.content) return null;
  const refreshed = () => reload((v) => v + 1);
  function done(saved?: CmsRecord) {
    setModal(undefined);
    if (saved) {
      setSearch("");
      setState("");
      setPage(1);
      setMessage(toTitle(saved, t) + " · " + w.states[cmsVisibility(saved)]);
      refreshed();
    }
  }
  async function toggle(row: CmsRecord) {
    if (busy) return;
    setBusy(true);
    try {
      await apiFetch(conf.endpoint + row.id + "/", {
        method: "PATCH",
        body: JSON.stringify({ is_active: !row.is_active }),
      });
      setMessage(toTitle(row, t) + " · " + (row.is_active ? w.deactivate : w.activate));
      refreshed();
    } catch (e) {
      setMessage(describe(e, t));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className={"ops-page " + css.cms}>
      <div className="ops-heading">
        <h1>{t(...label)}</h1>
        <button className="ops-btn primary" onClick={() => setModal({ mode: "edit" })}>
          <StaffIcon name="plus" />
          {create}
        </button>
      </div>
      {clinical && <p className={css.note}>{w.clinical}</p>}
      <div className={css.bar}>
        <input
          type="search"
          aria-label={w.search}
          placeholder={w.search}
          value={search}
          onChange={(e) => {
            setPage(1);
            setSearch(e.target.value);
          }}
        />
        <select
          aria-label={t("Status", "وضعیت", "حالت")}
          value={state}
          onChange={(e) => {
            setPage(1);
            setState(e.target.value);
          }}
        >
          <option value="">{t("All statuses", "همه وضعیت‌ها", "ټول حالتونه")}</option>
          {["DRAFT", "PUBLISHED", "ARCHIVED"].map((key) => (
            <option value={key} key={key}>
              {w.states[key]}
            </option>
          ))}
        </select>
        <button className="ops-btn" onClick={refreshed}>
          {w.reload}
        </button>
      </div>
      {message && (
        <div role="status" className={css.note}>
          {message}
        </div>
      )}
      <div className={"ops-box " + css.list}>
        {!result.data ? (
          <p>
            {result.failed
              ? t(
                  "Could not load content. Refresh to try again.",
                  "محتوا دریافت نشد. دوباره تازه کنید.",
                  "منځپانګه را نه غله. بیا هڅه وکړئ.",
                )
              : w.loading}
          </p>
        ) : result.data.results.length === 0 ? (
          <p>{w.empty}</p>
        ) : (
          result.data.results.map((row) => {
            const visibility = cmsVisibility(row),
              src = imageURL(resource, row);
            const status = row.status === "PUBLISHED";
            return (
              <article key={row.id} className={css.item}>
                {src && <Image unoptimized src={src} alt="" width={84} height={62} />}
                <div className={css.subject}>
                  <strong dir="auto">{toTitle(row, t)}</strong>
                  <small>
                    {[
                      row.placement ? w.places[row.placement] : row.slug,
                      row.audience ? w.audience[row.audience] : "",
                      w.order + " " + row.display_order,
                    ]
                      .filter(Boolean)
                      .join(" · ")}
                  </small>
                  <div>
                    <span className={visibility === "PUBLISHED" ? css.live : css.state}>
                      {w.states[visibility]}
                    </span>{" "}
                    {row.publish_from && (
                      <small>
                        {toLocalDateTime(row.publish_from).replace("T", " ")}
                        {row.publish_until
                          ? " – " + toLocalDateTime(row.publish_until).replace("T", " ")
                          : ""}
                      </small>
                    )}
                  </div>
                </div>
                <div className={css.tools}>
                  <button className="ops-btn" onClick={() => setModal({ mode: "edit", row })}>
                    {w.edit}
                  </button>
                  <button className="ops-btn" onClick={() => setModal({ mode: "preview", row })}>
                    {w.preview}
                  </button>
                  {(!clinical || reviewer) && (
                    <button className="ops-btn" onClick={() => setModal({ mode: "publish", row })}>
                      {status
                        ? t("Schedule", "زمان‌بندی", "مهالوېش")
                        : clinical
                          ? t("Review & publish", "بررسی و نشر", "کتنه او خپرول")
                          : w.publish}
                    </button>
                  )}
                  {status && (
                    <button disabled={busy} onClick={() => toggle(row)}>
                      {row.is_active ? w.deactivate : w.activate}
                    </button>
                  )}
                  {status && (
                    <button onClick={() => setModal({ mode: "unpublish", row })}>{w.unpublish}</button>
                  )}
                  {row.status !== "ARCHIVED" && (
                    <button onClick={() => setModal({ mode: "archive", row })}>{w.archive}</button>
                  )}
                </div>
              </article>
            );
          })
        )}
      </div>
      <Pages page={page} result={result.data} change={setPage} />
      {modal && <CmsDialog resource={resource} editor={modal} close={done} />}
    </section>
  );
}

function CmsDialog({
  resource,
  editor,
  close,
}: {
  resource: CmsResource;
  editor: Editor;
  close: (saved?: CmsRecord) => void;
}) {
  const { mode, row } = editor,
    conf = cmsResourceConfigs[resource],
    t = useStaffText(),
    w = words(t);
  const dialog = useRef<HTMLDialogElement>(null);
  const banner = resource === "banners",
    article = resource === "health-articles",
    page = resource === "pages",
    featured = resource === "featured-medicines",
    notice = resource === "announcements";
  const editing = mode === "edit",
    publishing = mode === "publish",
    confirmation = mode === "archive" || mode === "unpublish";
  const [busy, setBusy] = useState(false),
    [error, setError] = useState(""),
    [preview, showPreview] = useState(!editing && !confirmation);
  const [data, setData] = useState<Record<string, string>>(() => ({
    placement: conf.placements[0]?.[0] || "",
    audience: "BOTH",
    level: "INFO",
    text_alignment: "START",
    overlay_style: "DARK",
    display_order: "0",
    ...Object.fromEntries(
      Object.entries(row || {})
        .filter(([, value]) => value != null)
        .map(([k, v]) => [k, String(v)]),
    ),
  }));
  const [language, setLanguage] = useState("_dari"),
    [query, setQuery] = useState(""),
    [picture, setPicture] = useState<File>(),
    [mobile, setMobile] = useState<File>(),
    [small, setSmall] = useState(false);
  const [from, setFrom] = useState(toLocalDateTime(row?.publish_from)),
    [until, setUntil] = useState(toLocalDateTime(row?.publish_until));
  const source = useImage(picture) || imageURL(resource, row),
    mobileSource = useImage(mobile) || imageURL(resource, row, true);
  const media = small && mobileSource ? mobileSource : source;
  const choices = useWorklist<PageResult<Medicine>>(
    featured && query.trim()
      ? "medicines/?family_listing=false&page_size=8&search=" + encodeURIComponent(query.trim())
      : "",
    0,
  );
  const selected = useWorklist<Medicine>(
    featured && data.medicine_id ? "medicines/" + data.medicine_id + "/" : "",
    0,
  );
  const placements = Object.fromEntries(conf.placements.map(([code]) => [code, w.places[code]]));
  const pageKind = page && data.slug in w.pages ? data.slug : "";
  const [custom, changeCustom] = useState(!pageKind);
  const languages: Options = { _dari: "دری", _pashto: "پښتو", "": "English" };
  const title = editing && !row ? t("Add new", "افزودن", "زیاتول") : w[mode];
  const path = conf.endpoint + (row ? row.id + "/" : "");
  const text = (key: string) => data[key + language] || data[key + "_dari"] || data[key] || "";
  const update = (key: string, value: string) => setData((d) => ({ ...d, [key]: value }));
  useEffect(() => {
    dialog.current?.showModal();
  }, []);
  function select(key: string, label: string, items: Options) {
    return (
      <label>
        {label}
        <select name={key} value={data[key]} onChange={(e) => update(key, e.target.value)}>
          {options(items)}
        </select>
      </label>
    );
  }
  function field(key: string, label: string, required = false, lines = 0, limit?: number) {
    const props = {
      name: key,
      value: data[key] || "",
      required,
      maxLength: limit,
      onChange: (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
        update(key, e.target.value),
    };
    return (
      <label>
        {label}
        {required ? " *" : ""}
        {lines ? <textarea dir="auto" rows={lines} {...props} /> : <input dir="auto" {...props} />}
      </label>
    );
  }
  function translation(suffix: string) {
    const required = suffix === "_dari";
    return (
      <div className={css.fields} lang={required ? "fa-AF" : suffix ? "ps-AF" : "en"} key={suffix}>
        {field("title" + suffix, w.title, required, 0, 180)}
        {(page || article) && field("summary" + suffix, w.summary, false, 2)}
        {field("body" + suffix, w.body, required && !banner, article || page ? 8 : 3)}
        {conf.hasImage && field("alt_text" + suffix, w.alt, required && banner, 0, 180)}
        {(notice || banner) && field("action_label" + suffix, w.action, false, 0, 80)}
      </div>
    );
  }
  async function submit(event: FormEvent) {
    event.preventDefault();
    if (busy || mode === "preview") return;
    setError("");
    setBusy(true);
    try {
      let saved: CmsRecord;
      if (editing) {
        const payload = new FormData();
        const keys = ["display_order"];
        if (conf.placements.length) keys.push("placement");
        if (featured) {
          if (!data.medicine_id) {
            setError(
              t("Choose an existing product.", "یک محصول موجود را انتخاب کنید.", "شته توکی وټاکئ."),
            );
            return;
          }
          keys.push("medicine_id", "label", "label_dari");
        } else {
          const translated = ["title", "body"];
          if (conf.hasImage) translated.push("alt_text");
          if (page || article) {
            translated.push("summary");
            keys.push("slug", "author_source");
          }
          if (notice || banner) {
            translated.push("action_label");
            keys.push("action_url");
          }
          for (const suffix of Object.keys(languages))
            for (const key of translated) keys.push(key + suffix);
          if (banner) {
            keys.push("audience", "text_alignment", "overlay_style");
            if (!row) payload.set("code", "bn-" + crypto.randomUUID());
          }
          if (notice) keys.push("level");
          if (picture) payload.set("image", picture);
          if (mobile) payload.set("mobile_image", mobile);
        }
        for (const key of keys) payload.set(key, data[key]?.trim() || "");
        if (banner && data.placement !== "HOME_HERO") payload.set("audience", "WEB");
        saved = await apiFetch<CmsRecord>(path, { method: row ? "PATCH" : "POST", body: payload });
      } else {
        if (
          publishing &&
          (validateCmsSchedule(from, until) || (until && new Date(until).getTime() <= Date.now()))
        ) {
          setError(
            t(
              "Choose a future end time later than the start.",
              "زمان پایان را بعد از آغاز و زمان فعلی انتخاب کنید.",
              "پای باید له پیل او اوسني وخت وروسته وي.",
            ),
          );
          return;
        }
        const body = publishing
          ? {
              publish_from: toApiDateTime(from),
              publish_until: toApiDateTime(until),
              reviewed_version: article ? row?.updated_at : undefined,
            }
          : {};
        saved = await apiFetch<CmsRecord>(path + mode + "/", {
          method: "POST",
          body: JSON.stringify(body),
        });
      }
      close(saved);
    } catch (e) {
      setError(describe(e, t));
    } finally {
      setBusy(false);
    }
  }
  const selectedName = selected.data
    ? [selected.data.brand_name, selected.data.strength, selected.data.sku].filter(Boolean).join(" · ")
    : data.medicine_name;
  const publicInfo = t(
    "Use a short, unique address with Latin letters, numbers or hyphens.",
    "نشانی کوتاه و یکتا با حروف لاتین، اعداد یا خط تیره انتخاب کنید.",
    "له لاتیني تورو، شمېرو یا کرښو سره لنډه پته غوره کړئ.",
  );
  const upload = t("Main photograph", "تصویر اصلی", "اصلي انځور");
  return (
    <dialog
      ref={dialog}
      className={css.dialog}
      aria-labelledby="cms-title"
      onCancel={(e) => {
        e.preventDefault();
        if (!busy) close();
      }}
    >
      <form onSubmit={submit}>
        <div className={css.head}>
          <h2 id="cms-title">
            {title}
            {row ? " · " + toTitle(row, t) : ""}
          </h2>
          <button type="button" disabled={busy} onClick={() => close()} aria-label={w.close}>
            ×
          </button>
        </div>
        <div className={css.scroll}>
          {confirmation && (
            <p>
              {t(
                "This removes the item from public display. You can publish it again.",
                "این مورد از نمایش عمومی خارج می‌شود. می‌توانید دوباره آن را نشر کنید.",
                "دا توکی له عام لید لرې کېږي. بیا یې خپرولی شئ.",
              )}
            </p>
          )}
          {editing && (
            <div hidden={preview}>
              {article && <p className={css.note}>{w.clinical}</p>}
              <div className={css.grid}>
                {conf.placements.length > 0 && select("placement", w.placement, placements)}
                {banner &&
                  (data.placement === "HOME_HERO" ? (
                    select("audience", t("Show on", "نمایش در", "ښودل په"), w.audience)
                  ) : (
                    <p className={css.note}>{w.audience.WEB}</p>
                  ))}
                {notice &&
                  select("level", t("Type", "نوع", "ډول"), {
                    INFO: t("Information", "معلومات", "معلومات"),
                    SUCCESS: t("Success", "موفقیت", "بریا"),
                    WARNING: t("Warning", "هشدار", "خبرتیا"),
                    CRITICAL: t("Urgent", "فوری", "بیړنی"),
                  })}
                {page && (
                  <label>
                    {t("Page", "صفحه", "پاڼه")}
                    <select
                      name="page_kind"
                      value={custom ? "" : pageKind}
                      onChange={(e) => {
                        changeCustom(!e.target.value);
                        update("slug", e.target.value);
                      }}
                    >
                      <option value="">{t("Other page", "صفحه دیگر", "بله پاڼه")}</option>
                      {options(w.pages)}
                    </select>
                  </label>
                )}
                <label>
                  {w.order}
                  <input
                    type="number"
                    min={0}
                    max={2147483647}
                    required
                    name="display_order"
                    value={data.display_order}
                    onChange={(e) => update("display_order", e.target.value)}
                  />
                </label>
              </div>
              {(article || (page && custom)) && (
                <label>
                  {t("Page address", "نشانی صفحه", "د پاڼې پته")} *
                  <input
                    name="slug"
                    required
                    dir="ltr"
                    maxLength={120}
                    pattern={"[a-zA-Z0-9_\\-]+"}
                    value={data.slug || ""}
                    onChange={(e) => update("slug", e.target.value)}
                  />
                  <small>{publicInfo}</small>
                </label>
              )}
              {featured ? (
                <div className={css.fields}>
                  <label>
                    {t("Find a listed product", "جستجوی محصول نشر شده", "خپور شوی توکی ولټوئ")}
                    <input
                      name="product_search"
                      type="search"
                      value={query}
                      onChange={(e) => setQuery(e.target.value)}
                    />
                  </label>
                  {query && (
                    <div className={css.choices}>
                      {!choices.data ? (
                        <small>{choices.failed ? w.empty : w.loading}</small>
                      ) : choices.data.results.length ? (
                        choices.data.results.map((m) => (
                          <button
                            type="button"
                            key={m.id}
                            onClick={() => {
                              setData({ ...data, medicine_id: m.id, medicine_name: m.brand_name });
                              setQuery("");
                            }}
                          >
                            {[m.brand_name, m.strength, m.sku].filter(Boolean).join(" · ")}
                          </button>
                        ))
                      ) : (
                        <small>{w.empty}</small>
                      )}
                    </div>
                  )}
                  {selectedName && (
                    <div className={css.note} dir="auto">
                      {selectedName}
                    </div>
                  )}
                  {field("label_dari", w.label + " · دری", false, 0, 80)}
                  {field("label", w.label + " · English", false, 0, 80)}
                </div>
              ) : (
                <>
                  {conf.hasImage && (
                    <div className={css.fields}>
                      <div className={css.grid}>
                        <label>
                          {upload}
                          {banner && !source ? " *" : ""}
                          <input
                            name="image"
                            type="file"
                            accept="image/jpeg,image/png,image/webp"
                            required={banner && !row?.image_url}
                            onChange={(e) => setPicture(e.target.files?.[0])}
                          />
                        </label>
                        {banner && (
                          <label>
                            {t(
                              "Mobile image (optional)",
                              "تصویر موبایل (اختیاری)",
                              "د موبایل انځور (اختیاري)",
                            )}
                            <input
                              name="mobile_image"
                              type="file"
                              accept="image/jpeg,image/png,image/webp"
                              onChange={(e) => setMobile(e.target.files?.[0])}
                            />
                          </label>
                        )}
                      </div>
                      <small dir="ltr">JPG · PNG · WebP · 128–6000 px · ≤ 5 MB</small>
                      <div className={css.thumbs}>
                        {[source, mobileSource].map(
                          (url, i) =>
                            url && (
                              <Image unoptimized key={i} src={url} alt="" width={122} height={74} />
                            ),
                        )}
                      </div>
                    </div>
                  )}
                  <h3>دری</h3>
                  {translation("_dari")}
                  <details>
                    <summary>پښتو</summary>
                    {translation("_pashto")}
                  </details>
                  <details>
                    <summary>English</summary>
                    {translation("")}
                  </details>
                  {(page || article) && field("author_source", w.source, false, 0, 180)}
                  {(notice || banner) &&
                    field(
                      "action_url",
                      t("Link destination", "نشانی لینک", "د تړوني پته"),
                      false,
                      0,
                      500,
                    )}
                  {banner && (
                    <div className={css.grid}>
                      {select("text_alignment", t("Alignment", "جهت متن", "د متن لوری"), {
                        START: t("Start", "آغاز", "پیل"),
                        CENTER: t("Center", "وسط", "منځ"),
                        END: t("End", "پایان", "پای"),
                      })}
                      {select("overlay_style", t("Text style", "سبک متن", "د متن بڼه"), {
                        LIGHT: t("Light", "روشن", "روښانه"),
                        DARK: t("Dark", "تیره", "تیاره"),
                        NONE: t("No overlay", "بدون پوشش", "بې پوښه"),
                      })}
                    </div>
                  )}
                </>
              )}
            </div>
          )}
          {preview && (
            <>
              <div className={css.bar}>
                {!featured && (
                  <select
                    aria-label={t("Language", "زبان", "ژبه")}
                    value={language}
                    onChange={(e) => setLanguage(e.target.value)}
                  >
                    {options(languages)}
                  </select>
                )}
                {banner && (
                  <button type="button" className="ops-btn" onClick={() => setSmall(!small)}>
                    {small ? t("Desktop", "کمپیوتر", "کمپیوټر") : t("Mobile", "موبایل", "موبایل")}
                  </button>
                )}
                {data.placement && <small>{w.places[data.placement]}</small>}
              </div>
              <article
                className={css.preview}
                dir={language ? "rtl" : "ltr"}
                data-style={banner ? data.overlay_style : ""}
                data-size={small ? "phone" : "large"}
              >
                {media && (
                  <Image unoptimized src={media} alt={text("alt_text")} width={720} height={280} />
                )}
                <div
                  style={{
                    textAlign: banner
                      ? (data.text_alignment.toLowerCase() as "start" | "center" | "end")
                      : undefined,
                  }}
                >
                  {featured && selected.data?.retail?.image_url && (
                    <Image
                      unoptimized
                      alt=""
                      src={selected.data.retail.image_url}
                      width={136}
                      height={126}
                    />
                  )}
                  <h3 dir="auto">{featured ? selectedName : text("title")}</h3>
                  {featured && <p>{data.label_dari || data.label}</p>}
                  <strong>{text("summary")}</strong>
                  <p>{text("body")}</p>
                  {data.author_source && (
                    <small>
                      {w.source} · {data.author_source}
                    </small>
                  )}
                  {data.action_url && (
                    <p>
                      <strong>{text("action_label")}</strong> · <bdi>{data.action_url}</bdi>
                    </p>
                  )}
                </div>
              </article>
            </>
          )}
          {publishing && (
            <>
              <div className={css.grid}>
                <label>
                  {t("Start (blank for now)", "آغاز (خالی برای حالا)", "پیل (تش د اوس لپاره)")}
                  <input
                    type="datetime-local"
                    dir="ltr"
                    value={from}
                    onChange={(e) => setFrom(e.target.value)}
                  />
                </label>
                <label>
                  {t("End (optional)", "پایان (اختیاری)", "پای (اختیاري)")}
                  <input
                    type="datetime-local"
                    dir="ltr"
                    value={until}
                    onChange={(e) => setUntil(e.target.value)}
                  />
                </label>
              </div>
              <small>{Intl.DateTimeFormat().resolvedOptions().timeZone}</small>
              {article && (
                <label className={css.check}>
                  <input type="checkbox" required />
                  {t(
                    "I reviewed the medical content, translations and source.",
                    "محتوای طبی، ترجمه‌ها و منبع را بررسی کردم.",
                    "طبي منځپانګه، ژباړې او سرچینه مې وکتل.",
                  )}
                </label>
              )}
            </>
          )}
        </div>
        {error && <div role="alert">{error}</div>}
        <div className={css.footer}>
          <button type="button" className="ops-btn" disabled={busy} onClick={() => close()}>
            {w.close}
          </button>
          {editing && (
            <button type="button" className="ops-btn" onClick={() => showPreview(!preview)}>
              {preview ? w.edit : w.preview}
            </button>
          )}
          {mode !== "preview" && !(editing && preview) && (
            <button type="submit" disabled={busy} className="ops-btn primary">
              {busy ? w.loading : editing ? (!row || article ? w.draft : w.save) : title}
            </button>
          )}
        </div>
      </form>
    </dialog>
  );
}
