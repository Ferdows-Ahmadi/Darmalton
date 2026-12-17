import Image from "next/image";
import Link from "next/link";
import type { Locale } from "@/lib/locale";

// Independent implementation. The captures are from Darmalton's Flutter client.
export function AppPromotion({
  locale,
  standalone = false,
}: {
  locale: Locale;
  standalone?: boolean;
}) {
  const label = (fa: string, ps: string, en: string) =>
    locale === "en" ? en : locale === "ps-AF" ? ps : fa;
  const Title = standalone ? "h1" : "h2";
  return (
    <section className="ps-app" aria-labelledby="ps-app-title">
      <div className="ps-app-copy">
        <span>
          {label("اپلیکیشن درملتون", "د درملتون اپ", "Darmalton app")}
        </span>
        <Title id="ps-app-title">
          {label(
            "درملتون، همیشه همراه‌تان",
            "درملتون، تل درسره",
            "Darmalton in your pocket",
          )}
        </Title>
        <p>
          {label(
            "در موبایل‌تان مشخصات دواها را ببینید و دواهای دلخواه‌تان را یک‌جا نگه دارید.",
            "په خپل موبایل کې د درملو معلومات وګورئ او د خپلې خوښې درمل په یوه ځای کې وساتئ.",
            "Explore pack details and keep your favorite medicines together on your phone.",
          )}
        </p>
        {standalone ? (
          <ul className="ps-platforms">
            <li>
              <bdi>Android</bdi>
              <span>
                {label(
                  "دانلود عمومی هنوز فعال نیست",
                  "عامه ډاونلوډ لا نه دی فعال",
                  "Public download unavailable",
                )}
              </span>
            </li>
            <li>
              <bdi>iOS</bdi>
              <span>
                {label(
                  "هنوز منتشر نشده",
                  "لا نه دی خپور شوی",
                  "Not yet released",
                )}
              </span>
            </li>
          </ul>
        ) : (
          <Link href="/app">
            {label("آشنایی با اپلیکیشن", "د اپ په اړه", "Explore the app")}{" "}
            <span aria-hidden="true">{locale === "en" ? "→" : "←"}</span>
          </Link>
        )}
      </div>
      <div className="ps-phones" aria-hidden="true">
        {["prescriptions", "home"].map((name) => (
          <div key={name}>
            <Image
              src={`/shop/app-${name}.webp`}
              alt=""
              width={390}
              height={884}
              sizes="(max-width:640px) 38vw, 220px"
            />
          </div>
        ))}
      </div>
    </section>
  );
}
