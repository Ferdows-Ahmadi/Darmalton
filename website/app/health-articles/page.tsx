import type { Metadata } from "next";
import Link from "next/link";
import { textFor } from "@/lib/locale";

import { HealthArticleCard } from "@/components/HealthArticleCard";
import { publicCmsList } from "@/lib/public-cms";
import { serverLocale } from "@/lib/server-locale";
import type { PublicContentPage } from "@/lib/types";
import styles from "@/components/HealthContent.module.css";

export async function generateMetadata(): Promise<Metadata> {
  const locale = await serverLocale();
  return { title: locale === "en" ? "Health articles" : locale === "ps-AF" ? "روغتیایي لیکنې" : "مقاله‌های سلامت" };
}

export default async function HealthArticlesPage() {
  const locale = await serverLocale();
  const copy = locale === "en"
    ? { kicker: "Darmalton knowledge centre", title: "Health articles", intro: "These articles are for general information. Ask a qualified clinician for a diagnosis.", emptyTitle: "No articles published yet" }
    : locale === "fa-AF"
      ? { kicker: "مرکز آگاهی درملتون", title: "مقاله‌های سلامت", intro: "این مقاله‌ها برای آگاهی عمومی است و جای تشخیص داکتر را نمی‌گیرد.", emptyTitle: "هنوز مقاله‌ای منتشر نشده است" }
      : { kicker: "د درملتون د پوهاوي مرکز", title: "روغتیایي لیکنې", intro: "دا لیکنې د عامې پوهاوي لپاره دي او د ډاکټر د تشخیص ځای نه نیسي.", emptyTitle: "تر اوسه لیکنه نه ده خپره شوې" };
  const articles = await publicCmsList<PublicContentPage>(
    "cms/health-articles/?ordering=display_order"
  );
  return (
    <section className={`page-section public-content-index ${styles.index}`}>
      <header className="public-content-heading">
        <p className="eyebrow">{copy.kicker}</p>
        <h1>{copy.title}</h1>
        <p>{copy.intro}</p>
      </header>
      {articles.length > 0 ? (
        <div className="health-article-grid">
          {articles.map((article) => (
            <HealthArticleCard article={article} key={article.id} />
          ))}
        </div>
      ) : (
        <div className="empty-state">
          <h2>{copy.emptyTitle}</h2>
          <Link href="/">{textFor(locale, "backHome")}</Link>
        </div>
      )}
    </section>
  );
}
