import { isOrderingOpen } from "@/lib/storefront-policy";
import { OrderingUnavailable } from "@/app/cart/OrderingUnavailable";
import PrescriptionsPage from "../page";

export default function PrescriptionUpload() {
  return isOrderingOpen() ? <PrescriptionsPage /> : <OrderingUnavailable prescription />;
}
