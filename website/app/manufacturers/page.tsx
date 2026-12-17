import { publicMetadata } from "@/lib/seo";
import { ManufacturerDirectory } from "@/components/DirectoryPage";
import { textFor } from "@/lib/locale";
import { publicApi } from "@/lib/server-api";
import { serverLocale } from "@/lib/server-locale";
import type { Manufacturer } from "@/lib/types";
import { State } from "@/components/StoreUI";
import styles from "@/components/DirectoryPage.module.css";

export async function generateMetadata() {
  const locale = await serverLocale();
  return publicMetadata("/manufacturers", locale, textFor(locale, "manufacturers"));
}

export default async function ManufacturersPage() {
  const locale = await serverLocale();
  const manufacturers = await publicApi<Manufacturer[]>("manufacturers/").catch(
    () => null
  );
  if (!manufacturers) return <section className={styles.directory}><State kind="error" title="unavailable" body="connection"/></section>;
  return (
    <ManufacturerDirectory
      manufacturers={manufacturers}
      locale={locale}
      title={textFor(locale, "manufacturers")}
    />
  );
}
