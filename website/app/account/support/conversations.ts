import type { PageResult, User } from "@/lib/types";

export const root = "support/conversations/";
const legacyTopics = ["prescription", "order", "payment", "return"] as const;
export type Topic = typeof legacyTopics[number] | "account" | "availability" | "complaint" | "general" | "delivery";
export const topics: Record<Topic, [string, string, string]> = {
  prescription: ["Medicine or prescription", "دوا یا نسخه", "درمل یا نسخه"],
  order: ["Order or delivery", "سفارش یا تحویل", "فرمایش یا سپارنه"],
  payment: ["Payment", "پرداخت", "تادیه"],
  return: ["Return or feedback", "بازگشت کالا یا نظر", "د توکو بېرته ورکول یا نظر"],
  account: ["Account help", "کمک در مورد حساب", "د حساب مرسته"],
  availability: ["Medicine availability", "موجودی دوا", "د درملو شتون"],
  complaint: ["Complaint", "شکایت", "شکایت"],
  general: ["General question", "پرسش عمومی", "عمومي پوښتنه"],
  delivery: ["Delivery problem", "مشکل در تحویل", "د سپارلو ستونزه"]
};
export type Thread = { id: string; topic: Topic; updated_at: string; closed: boolean };
export type Message = { id: string; body: string; mime: string; from_staff: boolean; created_at: string };
export type History =
  | { kind: "threads"; items: PageResult<Thread>; accepting: boolean; options: Topic[] }
  | { kind: "messages"; items: PageResult<Message>; thread: Thread; accepting: boolean };

const uuid = /^[a-f\d]{8}(?:-[a-f\d]{4}){3}-[a-f\d]{12}$/i;
export const validId = (id: unknown): id is string => typeof id === "string" && uuid.test(id);
export const pathFor = (id?: string | null) =>
  validId(id) ? `/account/support?conversation=${id}` : "/account/support";

const media: Record<string, RegExp> = {
  "image/jpeg": /\.jpe?g$/i, "image/png": /\.png$/i, "application/pdf": /\.pdf$/i
};

export function attachment(thread: string, message: Message) {
  // A customer can access their own history even after closure. Django rechecks
  // ownership on every private read. Never trust a message-provided URL.
  if (!validId(thread) || !validId(message.id) || !Object.hasOwn(media, message.mime)) return null;
  return `/api/backend/${root}${thread}/attachments/${message.id}`;
}

type Request = <T>(path: string, options?: RequestInit) => Promise<T>;
export class AccessChanged extends Error {}
export class Unavailable extends Error {}

async function customer(request: Request, owner: string, signal: AbortSignal) {
  if (!validId(owner)) throw new AccessChanged();
  const user = await request<User>("auth/me/", { signal });
  if (user.id !== owner || user.role !== "CUSTOMER" || signal.aborted) throw new AccessChanged();
}

async function channels(request: Request, signal: AbortSignal) {
  const data = await request<{ accepting_messages: boolean; support_topics?: unknown }>("support/channels/", { signal });
  // Older servers accept only the original four keys. Never infer new capabilities.
  const offered = data.support_topics === undefined ? legacyTopics :
    Array.isArray(data.support_topics) ? data.support_topics : [];
  const allowed = new Set<string>(offered);
  const options = (Object.keys(topics) as Topic[]).filter(key => allowed.has(key));
  return { accepting: data.accepting_messages === true, options };
}

export async function loadHistory(
  request: Request, owner: string, thread: string | null, page: number, open: boolean, signal: AbortSignal
): Promise<History> {
  if (thread !== null && !validId(thread)) throw new AccessChanged();
  await customer(request, owner, signal);
  const channel = open ? await channels(request, signal).catch(() => null) : null;
  const accepting = channel?.accepting === true;
  if (signal.aborted) throw new AccessChanged();
  if (thread === null) {
    const items = await request<PageResult<Thread>>(`${root}?page=${page}`, { signal });
    if (signal.aborted || items.results.some(row => !validId(row.id))) throw new AccessChanged();
    const options = channel?.options ?? [];
    return { kind: "threads", items, accepting: accepting && options.length > 0, options };
  }
  const path = root + thread + "/";
  const [record, items] = await Promise.all([
    request<Thread>(path, { signal }),
    request<PageResult<Message>>(`${path}messages/?page=${page}`, { signal })
  ]);
  if (signal.aborted || record.id !== thread) throw new AccessChanged();
  return { kind: "messages", thread: record, items, accepting: accepting && record.closed === false };
}

export type Attempt = Readonly<{ id: string; body: string; topic?: Topic; file?: File; thread: string | null }>;
export function messagePayload(attempt: Attempt) {
  const { id, thread, topic, body, file } = attempt;
  if (!validId(id) || (thread !== null && !validId(thread)) || body.length > 3000 || (!body.trim() && !file)) return null;
  if (thread === null && (!topic || !Object.hasOwn(topics, topic))) return null;
  if (file && (!file.size || file.size > 10 * 1024 * 1024 || !Object.hasOwn(media, file.type) || !media[file.type].test(file.name))) return null;
  const form = new FormData();
  form.set("client_id", id);
  if (thread === null && topic) form.set("topic", topic);
  form.set("body", body.trim());
  if (file) form.set("document", file);
  return form;
}

export async function sendMessage(
  request: Request, owner: string, attempt: Attempt, open: boolean, signal: AbortSignal
) {
  if (!open) throw new Unavailable();
  const form = messagePayload(attempt);
  if (!form) throw new Unavailable();
  await customer(request, owner, signal);
  const channel = await channels(request, signal);
  if (!channel.accepting || signal.aborted ||
    (!attempt.thread && (!attempt.topic || !channel.options.includes(attempt.topic)))) throw new Unavailable();
  const thread = attempt.thread;
  const path = thread ? root + thread + "/messages/" : root;
  const result = await request<{ id: string }>(path, { method: "POST", body: form, signal });
  if (signal.aborted || !validId(result.id)) throw new Error();
  return thread ?? result.id;
}
