import type { ReactNode } from "react";
import styles from "./MedicineGrid.module.css";

export function MedicineGrid({ children, category=false }: { children: ReactNode; category?:boolean }) {
  return <div className={styles.grid} data-medicine-grid data-layout={category?"category-list":"grid"}>{children}</div>;
}
