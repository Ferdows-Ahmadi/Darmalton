import type { Address } from "@/lib/types";

export function DeliveryLocation({ address }: { address: Address }) {
  const { street_address, city, province, latitude, longitude } = address;
  if (!street_address && latitude && longitude) {
    return <bdi dir="ltr">{latitude}, {longitude}</bdi>;
  }
  return <bdi>{[street_address, city, province].filter(Boolean).join(", ")}</bdi>;
}
