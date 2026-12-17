"use client";

import { useEffect, useRef, useState, type FormEvent } from "react";

import { useLocale } from "@/components/LocaleProvider";
import { apiFetch, ApiError } from "@/lib/api";
import { staffRoles, type StaffUser } from "@/lib/staff-users";
import { useStaffText, useWorklist } from "./worklist";

import style from "./StaffAccess.module.css";

type Duty = "PHARMACY" | "DISPATCH" | "FINANCE" | "COURIER";
type Assignment = { branch: string; name: string; duty: Duty; available?: boolean };
type Activity = { at: string; actor: string; action: string; branch_name: string };
export type Access = {
  manager: boolean; grant: boolean; remove: boolean;
  branches?: { id: string; name: string }[];
  protected?: boolean;
  status?: "new" | "pending" | "active" | "retired";
  assignments?: Assignment[];
  duties?: Duty[];
  activity?: Activity[];
};
type Invitation = { ticket: string; expires_at: string };
type Action = "create" | "assign" | "revoke" | "reset" | "invite";
type Props = {
  user: StaffUser | null;
  roleNames: Record<string, string>;
  onClose: () => void;
  onChange: () => void;
};

const duties: Record<string, Duty[]> = {
  PHARMACIST: ["PHARMACY"], COURIER: ["COURIER"],
  CONTENT: [], STAFF: ["DISPATCH", "FINANCE"], ADMIN: ["DISPATCH", "FINANCE"]
};

function useLabels() {
  const t = useStaffText();
  const dutyNames = {
    PHARMACY: t("Pharmacy", "دواخانه", "درملتون"),
    DISPATCH: t("Dispatch", "توزیع", "لېږنه"),
    FINANCE: t("Finance", "مالی", "مالي"),
    COURIER: t("Courier", "پیک", "لېږدوونکی")
  };
  const actions = {
    invite: t("Issue a new invitation", "صدور دعوت تازه", "نوې بلنه جوړه کړئ"),
    reset: t("Reset access", "بازیابی دسترسی", "لاسرسی بېرته ورکړئ"),
    create: t("Invite employee", "دعوت کارمند", "کارکوونکی راوبلئ"),
    assign: t("Assign branch duty", "تعیین وظیفه در شعبه", "د څانګې دنده وټاکئ"),
    revoke: t("Remove branch duty", "لغو وظیفه در شعبه", "د څانګې دنده لرې کړئ")
  };
  const status = {
    new: t("Needs invitation", "نیاز به دعوت", "بلنې ته اړتیا لري"),
    pending: t("Awaiting activation", "در انتظار فعال‌سازی", "فعالېدو ته منتظر"),
    active: t("Authenticator set up", "برنامهٔ تأیید فعال است", "تاییدوونکی اپ فعال دی"),
    retired: t("Access reset required", "نیاز به بازیابی دسترسی", "لاسرسی بیا فعال کړئ")
  };
  const events: Record<string,string> = {
    staff_login: t("Signed in", "ورود", "ننوتل"),
    staff_created: t("Account created", "ایجاد حساب", "حساب جوړ شو"),
    staff_updated: t("Account updated", "ویرایش حساب", "حساب بدل شو"),
    staff_activated: t("Account activated", "فعال‌سازی حساب", "حساب فعال شو"),
    staff_disabled: t("Account deactivated", "غیرفعال‌سازی حساب", "حساب غیر فعال شو"),
    role_changed: t("Role changed", "تغییر نقش", "رول بدل شو"),
    password_changed: t("Password changed", "تغییر رمز", "پټنوم بدل شو"),
    initial_manager_appointed: t("Owner activated", "فعال‌سازی مالک", "مالک فعال شو"),
    staff_invited: t("Invitation issued", "صدور دعوت", "بلنه جوړه شوه"),
    sessions_revoked: t("Sessions ended", "ختم نشست‌ها", "ناستې پای ته ورسېدې"),
    totp_verified: t("Authenticator verified", "تأیید هویت", "هویت تایید شو"),
    enrollment_confirmed: t("Authenticator set up", "تنظیم برنامهٔ تأیید", "تاییدوونکی اپ جوړ شو"),
    recovery_used: t("Recovery code used", "استفاده از کد بازیابی", "د بېرته اخیستلو کوډ وکارېد"),
    factor_reset: t("Access reset", "بازیابی دسترسی", "لاسرسی بیا تنظیم شو")
  };
  for (const [key, label] of Object.entries(dutyNames)) {
    events["assigned_" + key.toLowerCase()] = t("Assigned", "تعیین", "ټاکنه") + " · " + label;
    events["revoked_" + key.toLowerCase()] = t("Removed", "لغو", "لرې کول") + " · " + label;
  }
  return { dutyNames, status, actions, events };
}

function PrivateLink({ invitation }: { invitation: Invitation }) {
  const { locale } = useLocale();
  const t = useStaffText();
  const [copied, setCopied] = useState(false);
  const field = useRef<HTMLInputElement>(null);
  const link = window.location.origin + "/staff/login#activate=" + encodeURIComponent(invitation.ticket);
  async function copy() {
    try {
      await navigator.clipboard.writeText(link);
      setCopied(true);
    } catch {
      field.current?.select();
    }
  }
  return <div className={style.body}>
    <p>{t("Nothing was sent. Verify the recipient and share the link privately. It works once and cannot be displayed again.",
      "پیامی ارسال نشده است. هویت گیرنده را بررسی کرده، پیوند را خصوصی بدهید. پیوند یک‌بارمصرف است و دوباره نمایش داده نمی‌شود.",
      "پیغام نه دی استول شوی. د ترلاسه کوونکي هویت تایید کړئ او لینک په پټه ورکړئ. دا یو ځل کار کوي او بیا نه ښکاري.")}</p>
    <label>{t("Private link", "پیوند خصوصی", "شخصي لینک")}
      <input dir="ltr" ref={field} value={link} readOnly onFocus={event => event.currentTarget.select()}/>
    </label>
    <p>{t("Expires", "پایان اعتبار", "د پای وخت")} · <bdi>{new Date(invitation.expires_at).toLocaleString(locale)}</bdi></p>
    <button type="button" className="staff-primary-action" onClick={copy}>{copied
      ? t("Copied", "کاپی شد", "کاپي شو")
      : t("Copy private link", "کاپی پیوند خصوصی", "شخصي لینک کاپي کړئ")}</button>
  </div>;
}

export function StaffAccess({ user, roleNames, onClose, onChange }: Props) {
  const { locale } = useLocale();
  const t = useStaffText();
  const { dutyNames, status, actions, events } = useLabels();
  const dialog = useRef<HTMLDialogElement>(null);
  const [revision, setRevision] = useState(0);
  const [action, setAction] = useState<Action | "">(user ? "" : "create");
  const [role, setRole] = useState<string>(user?.role || "PHARMACIST");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [failure, setFailure] = useState("");
  const [invitation, setInvitation] = useState<Invitation | null>(null);
  const { data, failed } = useWorklist<Access>("auth/staff/access/" + (user ? "?employee=" + user.id : ""), revision);

  useEffect(() => {
    const element = dialog.current;
    element?.showModal();
    return () => element?.close();
  }, []);

  const allowed = (data?.duties || duties[role] || []).filter(duty =>
    duty === "PHARMACY" ? data?.manager : data?.grant);
  const assignments = data?.assignments || [];
  const canRemove = assignments.filter(row => row.duty === "PHARMACY" ? data?.manager : data?.remove);
  const branches = (data?.branches || []).filter(branch => !assignments.some(row => row.branch === branch.id));
  const choices: Action[] = [];
  if (user && !data?.protected) {
    if (user.is_active && data?.manager)
      choices.push(data.status === "active" || data.status === "retired" ? "reset" : "invite");
    if (user.is_active && allowed.length && branches.length) choices.push("assign");
    if (canRemove.length) choices.push("revoke");
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!action || busy) return;
    const form = event.currentTarget;
    const fields = new FormData(form);
    const payload: Record<string, unknown> = { action, approval: fields.get("approval") };
    if (user) payload.target = user.id;
    else for (const name of ["role", "first_name", "last_name", "email", "phone", "preferred_language"]) {
      if (fields.get(name)) payload[name] = fields.get(name);
    }
    if (action === "revoke") {
      const row = canRemove[Number(fields.get("assignment"))];
      payload.branch = row.branch;
      payload.duty = row.duty;
    } else if (fields.get("branch")) {
      payload.branch = fields.get("branch");
      payload.duty = fields.get("duty");
    }
    setBusy(true);
    setMessage("");
    setFailure("");
    try {
      const result = await apiFetch<Invitation | { updated: true }>("auth/staff/access/", {
        method: "POST", body: JSON.stringify(payload)
      });
      if ("ticket" in result) setInvitation(result);
      else {
        setMessage(t("Duty updated. The employee must sign in again. Reissue any unfinished invitation.",
          "وظیفه تغییر کرد. کارمند باید دوباره وارد شود. دعوت ناتمام را دوباره صادر کنید.",
          "دنده بدله شوه. کارکوونکی دې بیا ننوځي. نیمګړې بلنه بیا جوړه کړئ."));
        setRevision(value => value + 1);
        setAction("");
      }
      onChange();
    } catch (error) {
      const input = form.elements.namedItem("approval");
      if (input instanceof HTMLInputElement) input.value = "";
      const fields = error instanceof ApiError ? error.fields : {};
      setFailure(fields.email || fields.phone
        ? t("Check the email and phone. Search for an existing account first.", "ایمیل و شماره را بررسی کنید. نخست حساب قبلی را جستجو کنید.", "برېښنالیک او شمېره وګورئ. لومړی پخوانی حساب ولټوئ.")
        : fields.work
          ? t("Complete or reassign open deliveries first.", "نخست تحویلی‌های جاری را تکمیل یا واگذار کنید.", "لومړی روانې سپارنې بشپړې یا بل چا ته ورکړئ.")
          : error instanceof ApiError && error.status < 500
            ? t("Check your permissions and use the next six-digit code. Refresh if the account has changed.",
              "صلاحیت خود را بررسی کرده، کد شش‌رقمی بعدی را وارد کنید. اگر حساب تغییر کرده، صفحه را تازه کنید.",
              "خپل صلاحیت وګورئ او راتلونکی شپږ عددي کوډ ورکړئ. که حساب بدل شوی وي، پاڼه تازه کړئ.")
            : t("Connection interrupted. Check the account before retrying.", "ارتباط قطع شد. پیش از کوشش دوباره حساب را بررسی کنید.", "اړیکه پرې شوه. له بیا هڅې مخکې حساب وګورئ."));
    } finally {
      setBusy(false);
    }
  }

  return <dialog className={style.modal} ref={dialog} aria-labelledby="staff-access-title"
    onCancel={event => {event.preventDefault(); if (!busy) onClose();}}>
    <header className={style.heading}>
      <div>
        <h2 id="staff-access-title">{invitation
          ? t("Private invitation", "دعوت خصوصی", "شخصي بلنه")
          : user ? t("Employee access", "دسترسی کارمند", "د کارکوونکي لاسرسی") : actions.create}</h2>
        {user && <small>{roleNames[role]} · <bdi>{user.email}</bdi></small>}
      </div>
      <button type="button" onClick={onClose} disabled={busy} aria-label={t("Close", "بستن", "تړل")}>×</button>
    </header>
    {invitation ? <PrivateLink invitation={invitation}/> : failed ?
      <p className={style.body} role="alert">{t("Access check failed. Sign in again.", "بررسی دسترسی ناکام شد. دوباره وارد شوید.", "د لاسرسي کتنه ناکامه شوه. بیا ننوځئ.")}</p>
      : !data ? <p className={style.body} role="status">{t("Checking access…", "بررسی دسترسی…", "لاسرسی کتل کېږي…")}</p>
      : <form className={style.body} autoComplete="off" onSubmit={submit} method="post">
        {user ? <>
          {data.status && <strong>{status[data.status]}</strong>}
          <ul className={style.rows}>
            {assignments.map(row => <li key={row.branch + row.duty}>
              <span>{row.name}</span><span>{dutyNames[row.duty]}{row.duty === "COURIER" && " · " + (row.available
                ? t("Available", "آماده", "چمتو") : t("Off duty", "خارج از وظیفه", "له دندې بهر"))}</span>
            </li>)}
          </ul>
          {choices.length > 0 && <label>{t("Action", "عملیات", "کړنه")}
            <select value={action} onChange={event => {setFailure(""); setMessage(""); setAction(event.target.value as Action);}}>
              <option value="">{t("Choose…", "انتخاب کنید…", "وټاکئ…")}</option>
              {choices.map(item => <option key={item} value={item}>{actions[item]}</option>)}
            </select>
          </label>}
          {!user.is_active && <p>{t("Reactivate this employee before inviting them.", "پیش از دعوت حساب را دوباره فعال کنید.", "له بلنې مخکې حساب بیا فعال کړئ.")}</p>}
          {data.protected && <p>{t("Protected account", "حساب محافظت‌شده", "خوندي حساب")}</p>}
        </> : <div className={style.grid}>
          <label>{t("First name", "نام", "نوم")}<input name="first_name" required maxLength={150}/></label>
          <label>{t("Last name", "تخلص", "تخلص")}<input name="last_name" maxLength={150}/></label>
          <label>{t("Email", "ایمیل", "برېښنالیک")}<input name="email" type="email" required dir="ltr" maxLength={254}/></label>
          <label>{t("Phone", "شماره تلفن", "د ټیلیفون شمېره")}<input name="phone" type="tel" dir="ltr" maxLength={32}/></label>
          <label>{t("Role", "نقش", "رول")}
            <select name="role" value={role} onChange={event => setRole(event.target.value)}>
              {staffRoles.map(value => <option key={value} value={value}>{roleNames[value]}</option>)}
            </select>
          </label>
          <label>{t("Language", "زبان", "ژبه")}
            <select name="preferred_language" defaultValue={locale === "en" ? "en" : locale === "ps-AF" ? "ps" : "fa"}>
              <option value="fa">دری</option><option value="ps">پښتو</option><option value="en">English</option>
            </select>
          </label>
        </div>}
        {(action === "create" || action === "assign") && allowed.length > 0 &&
          <div key={role} className={style.grid}>
            <label>{t("Branch", "شعبه", "څانګه")}<select name="branch" required={action === "assign"}>
              <option value="">{action === "assign" ? t("Choose…", "انتخاب کنید…", "وټاکئ…") : t("Assign later", "تعیین در آینده", "وروسته یې وټاکئ")}</option>
              {branches.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}
            </select></label>
            <label>{t("Duty", "وظیفه", "دنده")}<select name="duty">
              {allowed.map(item => <option key={item} value={item}>{dutyNames[item]}</option>)}
            </select></label>
          </div>}
        {action === "revoke" && <label>{t("Duty to remove", "وظیفه برای لغو", "د لرې کولو دنده")}
          <select name="assignment" required>
            <option value="">{t("Choose…", "انتخاب کنید…", "وټاکئ…")}</option>
            {canRemove.map((row, index) => <option key={row.branch+row.duty} value={index}>{row.name} · {dutyNames[row.duty]}</option>)}
          </select>
        </label>}
        {action === "reset" && <label className={style.check}>
          <input type="checkbox" required/>
          {t("I verified this employee's identity. End all sessions and replace their password, authenticator and recovery codes.",
            "هویت کارمند را تأیید کردم. همه نشست‌ها ختم و رمز، برنامهٔ تأیید و کدهای بازیابی تعویض شوند.",
            "د کارکوونکي هویت مې تایید کړ. ټولې ناستې بندې او پټنوم، تاییدوونکی اپ او د بېرته اخیستلو کوډونه بدل کړئ.")}
        </label>}
        {action && <label key={action}>{t("Your next unused six-digit authenticator code", "کد شش‌رقمی تازهٔ برنامهٔ تأیید خودتان", "د خپل تاییدوونکي اپ نوی شپږ عددي کوډ")}
          <input dir="ltr" name="approval" required autoComplete="one-time-code" inputMode="numeric" pattern="[0-9]{6}" maxLength={6}/>
        </label>}
        {failure && <p className="form-error" role="alert">{failure}</p>}
        {message && <p role="status">{message}</p>}
        {action && <button className={action === "reset" || action === "revoke" ? "staff-danger-action" : "staff-primary-action"} disabled={busy}>
          {busy ? t("Saving…", "در حال ثبت…", "ثبتېږي…") : actions[action]}
        </button>}
        {data.activity && <details>
          <summary>{t("Recent activity", "فعالیت‌های اخیر", "وروستي فعالیتونه")}</summary>
          <ul className={style.rows}>
            {data.activity.map((item, index) => <li key={index}>
              <span>{events[item.action] || t("Account activity", "فعالیت حساب", "د حساب فعالیت")}{item.branch_name && " · " + item.branch_name}
                <small><bdi>{item.actor}</bdi></small>
              </span>
              <time dateTime={item.at}>{new Date(item.at).toLocaleString(locale)}</time>
            </li>)}
          </ul>
        </details>}
      </form>}
  </dialog>;
}
