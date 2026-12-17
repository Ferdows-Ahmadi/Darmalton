import type { Prescription } from "./types";

export function prescriptionPath(path: string, medicineId: string | null) {
  return medicineId === null ? path : `${path}?${new URLSearchParams({ medicineId })}`;
}

export function approvedCartAction(prescription: Prescription, medicineId: string | null) {
  if (!prescription.can_add_to_cart || (prescription.authorization_status && prescription.authorization_status !== "APPROVED")) return null;
  const base = `prescriptions/${prescription.id}`;
  if (medicineId === null) return { path: `${base}/add-authorized-to-cart/`, body: {} };
  const approved = prescription.authorized_medicines.some(
    row => row.medicine_id === medicineId && row.max_quantity > 0
  );
  return approved ? { path: `${base}/add-selected-to-cart/`, body: { medicine_id: medicineId } } : null;
}
