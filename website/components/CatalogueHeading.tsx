import Link from "next/link";
import { textFor, type Locale } from "@/lib/locale";
import styles from "../app/shop/shop.module.css";

export function CatalogueHeading({ title, parent, locale }: {
  title: string;
  parent: "categories" | "manufacturers";
  locale: Locale;
}) {
  return <nav className={styles.crumb} aria-label={title}>
    <Link href="/">{textFor(locale, "home")}</Link><span aria-hidden="true"> / </span>
    <Link href={`/${parent}`}>{textFor(locale, parent)}</Link><span aria-hidden="true"> / </span>
    <bdi aria-current="page">{title}</bdi>
  </nav>;
}
