import { publicMetadata } from "@/lib/seo";
import { CategoryDirectory } from "@/components/DirectoryPage";
import { textFor } from "@/lib/locale";
import { publicApi } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Category } from "@/lib/types";
import { State } from "@/components/StoreUI";
import styles from "@/components/DirectoryPage.module.css";

import { stockedDepartments } from "@/lib/stocked-departments";
export async function generateMetadata() {
  const locale = await serverLocale();
  return publicMetadata("/categories", locale, textFor(locale, "categories"));
}

export default async function CategoriesPage() {
  const locale = await serverLocale();
  const [categories,departments] = await Promise.all([publicApi<Category[]>("categories/").catch(() => null),stockedDepartments()]);
  if (!categories) return <section className={styles.directory}><State kind="error" title="unavailable" body="connection"/></section>;
  return (
    <CategoryDirectory
      categories={categories} departments={departments}
      locale={locale}
      title={textFor(locale, "categories")}
    />
  );
}
