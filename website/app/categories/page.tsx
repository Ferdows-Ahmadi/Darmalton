import { CategoryDirectory } from "@/components/DirectoryPage";
import { textFor } from "@/lib/locale";
import { publicApi } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Category } from "@/lib/types";
import styles from "./categories.module.css";

import { stockedDepartments } from "@/lib/stocked-departments";
export default async function CategoriesPage() {
  const locale = await serverLocale();
  const [categories,departments] = await Promise.all([publicApi<Category[]>("categories/").catch(() => []),stockedDepartments()]);
  return (
    <div className={styles.categories}>
    <CategoryDirectory
      categories={categories} departments={departments}
      locale={locale}
      title={textFor(locale, "categories")}
      intro={textFor(locale, "browse")}
    />
    </div>
  );
}
