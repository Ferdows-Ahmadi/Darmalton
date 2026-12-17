import { cookies, headers } from "next/headers";
import { validLocale } from "./locale";

export async function serverLocale() {
  const language = (await headers()).get("x-page-language");
  return validLocale(language ?? (await cookies()).get("darmalton_locale")?.value);
}
