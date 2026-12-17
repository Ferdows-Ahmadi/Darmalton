import { isOrderingOpen } from "@/lib/storefront-policy";
import { OrderingUnavailable } from "@/app/cart/OrderingUnavailable";
import { AuthForm } from "@/components/AuthForm";

export default function CheckoutLoginPage() {
  if (!isOrderingOpen()) return <OrderingUnavailable />;
  return (
    <section className="auth-shell">
      <AuthForm
        mode="login"
        googleClientId={process.env.GOOGLE_CLIENT_ID?.trim() || ""}
        returnTo="/checkout"
      />
    </section>
  );
}
