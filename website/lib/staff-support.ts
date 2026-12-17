export const supportRoot = "staff/support/conversations/";
export type { Topic } from "@/app/account/support/conversations";
import type { Topic } from "@/app/account/support/conversations";

export type SupportThread = {
  id: string;
  topic: Topic;
  closed: boolean;
  updated_at: string;
  can_download_attachments?: boolean;
  order_number?: string;
  assigned_name?: string;
  assigned_to?: string;
  resolved_name?: string;
  resolved_at?: string;
  escalated?: boolean;
  can_respond?: boolean;
  reviewers?: { id: string; name: string; pharmacist: boolean; self: boolean }[];
  history?: { action: "assigned" | "escalated" | "closed" | "reopened"; at: string; actor: string; assignee: string }[];
};

export type SupportMessage = {
  id: string;
  body: string;
  mime: string;
  from_staff: boolean;
  created_at: string;
};

const uuid = /^[a-f\d]{8}(?:-[a-f\d]{4}){3}-[a-f\d]{12}$/i;

export function assignmentPayload(thread: SupportThread, assignee: string, escalate: boolean) {
  const person = thread.reviewers?.find(reviewer => reviewer.id === assignee);
  if (thread.closed || !person || !uuid.test(assignee) || !thread.updated_at) return null;
  if ((thread.escalated || escalate) && !person.pharmacist) return null;
  return {assignee, escalate, updated_at: thread.updated_at};
}

export function supportAttachment(thread: SupportThread, item: SupportMessage) {
  if (thread.closed || !thread.can_download_attachments || !item.mime ||
    !uuid.test(thread.id) || !uuid.test(item.id)) return null;
  return `/api/backend/${supportRoot}${thread.id}/attachments/${item.id}`;
}

export type Reply = { id: string; body: string; file?: File };

export function replyPayload({ id, body, file }: Reply) {
  if (!uuid.test(id) || (!body.trim() && !file) || body.length > 3000) return null;
  if (file && (!file.size || file.size > 10 * 1024 * 1024 || !/\.(jpg|jpeg|png|pdf)$/i.test(file.name))) return null;
  const form = new FormData();
  form.set("client_id", id);
  form.set("body", body.trim());
  if (file) form.set("document", file);
  return form;
}
