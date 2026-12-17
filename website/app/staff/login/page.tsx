import type { Metadata } from "next";

import { StaffEnrollment } from "@/components/staff/StaffEnrollment";
import { StaffActivation } from "@/components/staff/StaffActivation";
import { AuthForm } from "@/components/AuthForm";
import { serverLocale } from "@/lib/server-locale";
import { safeStaffReturnPath } from "@/lib/auth-navigation";

export async function generateMetadata(): Promise<Metadata> {
  const locale = await serverLocale();
  return { title: locale === "en" ? "Staff sign in" : locale === "ps-AF" ? "د کارکوونکو ننوتل" : "ورود کارمندان" };
}
export const dynamic = "force-dynamic";

export default async function StaffLoginPage({
  searchParams
}: {
  searchParams: Promise<{ reason?: string; returnTo?: string }>;
}) {
  const [{ reason, returnTo }, locale] = await Promise.all([searchParams, serverLocale()]);
  return (
    <section className="auth-shell staff-login-shell">
      {reason === "forbidden" && (
        <p className="form-error" role="alert">
          {locale === "en" ? "Your account does not have staff access." :
            locale === "ps-AF" ? "ستاسو حساب د کارکوونکو برخې ته لاسرسی نه لري." :
            "حساب فعلی اجازه دسترسی به پنل کارمندان را ندارد."}
        </p>
      )}
      <div style={{ width: "min(100%, 460px)", display: "grid", gap: 16 }}>
        <AuthForm
          audience="staff"
          mode="login"
          googleClientId=""
          returnTo={safeStaffReturnPath(returnTo)}
        />
        <StaffActivation />
        <StaffEnrollment />
      </div>
    </section>
  );
}
