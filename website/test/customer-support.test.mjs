import assert from "node:assert/strict";
import test from "node:test";
import {
  AccessChanged, Unavailable, attachment, loadHistory, messagePayload, pathFor, root, sendMessage
} from "../app/account/support/conversations.ts";

const owner = "45893f99-580a-4a12-9033-9929efb7f815";
const thread = "aa179682-4172-4d7a-bb6b-a635fd24b33e";
const id = "c2b1c17d-ccb8-45f9-b518-84c2273c2003";
const page = { results: [], previous: null, next: null, count: 0 };
const account = { id: owner, role: "CUSTOMER" };
const attempt = { id, thread: null, body: "Synthetic test", topic: "order" };
const signal = () => new AbortController().signal;

test("new support topics require current API support before composition and submission", async () => {
  let channel = { accepting_messages: true };
  const posts = [];
  const request = async (path, options) => {
    if (path === "auth/me/") return account;
    if (path === "support/channels/") return channel;
    if (options.method === "POST") {
      posts.push(options.body.get("topic"));
      return { id: thread };
    }
    return page;
  };
  const list = () => loadHistory(request, owner, null, 1, true, signal());
  const create = topic => sendMessage(request, owner, { ...attempt, topic }, true, signal());
  assert.deepEqual((await list()).options, ["prescription", "order", "payment", "return"]);
  await assert.rejects(create("availability"), Unavailable);
  const extra = ["account", "availability", "complaint", "general", "delivery"];
  channel.support_topics = [...extra, "unknown", "account"];
  assert.deepEqual((await list()).options, extra);
  for (const topic of extra) assert.equal(await create(topic), thread);
  channel.support_topics = [];
  assert.equal((await list()).accepting, false);
  await assert.rejects(create("account"), Unavailable);
  assert.deepEqual(posts, extra);
});

test("support links stay local to the UUID-scoped customer API", () => {
  assert.equal(pathFor(thread), "/account/support?conversation=" + thread);
  assert.equal(attachment(thread, { id, mime: "application/pdf" }), `/api/backend/support/conversations/${thread}/attachments/${id}`);
  for (const invalid of [null, "", "https://example.invalid", id + "/..", "staff", id + "?token=x"]) {
    assert.equal(pathFor(invalid), "/account/support");
    assert.equal(attachment(invalid, { id, mime: "image/png" }), null);
    assert.equal(attachment(thread, { id: invalid, mime: "image/png" }), null);
  }
  assert.equal(attachment(thread, { id, mime: "text/html" }), null);
});

test("browse-only mode allows owner history without acquiring a writing channel", async () => {
  const calls = [];
  const request = async (path, options) => {
    assert.equal(options.method, undefined);
    calls.push(path);
    if (path === "auth/me/") return account;
    if (path === root + thread + "/") return { id: thread, closed: false };
    return page;
  };
  const listing = await loadHistory(request, owner, null, 2, false, signal());
  assert.equal(listing.accepting, false);
  assert.equal(listing.kind, "threads");
  const history = await loadHistory(request, owner, thread, 1, false, signal());
  assert.equal(history.kind, "messages");
  assert.equal(history.accepting, false);
  await assert.rejects(sendMessage(request, owner, attempt, false, signal()), Unavailable);
  assert.deepEqual(calls, ["auth/me/", root + "?page=2", "auth/me/", root + thread + "/", root + thread + "/messages/?page=1"]);
});

test("stale identity, privileged accounts and swapped conversation IDs fail closed", async () => {
  for (const user of [{ ...account, id }, { ...account, role: "STAFF" }]) {
    const request = async path => {
      assert.equal(path, "auth/me/");
      return user;
    };
    await assert.rejects(loadHistory(request, owner, null, 1, true, signal()), AccessChanged);
    await assert.rejects(sendMessage(request, owner, attempt, true, signal()), AccessChanged);
  }
  await assert.rejects(loadHistory(async path => path === "auth/me/" ? account : { id }, owner, thread, 1, false, signal()), AccessChanged);
  const controller = new AbortController();
  await assert.rejects(loadHistory(async path => {
    if (path === "auth/me/") return account;
    controller.abort();
    return page;
  }, owner, null, 1, false, controller.signal), AccessChanged);
});

test("closed threads do not accept replies and unavailable support never submits a payload", async () => {
  const request = async (path, options) => {
    assert.equal(options.method, undefined);
    if (path === "auth/me/") return account;
    if (path === "support/channels/") return { accepting_messages: true };
    return path === root + thread + "/" ? { id: thread, closed: true } : page;
  };
  assert.equal((await loadHistory(request, owner, thread, 1, true, signal())).accepting, false);
  const closed = async path => path === "auth/me/" ? account : { accepting_messages: false };
  await assert.rejects(sendMessage(closed, owner, attempt, true, signal()), Unavailable);
});

test("exact retries retain the same UUID and content for new conversations and replies", async () => {
  for (const parent of [null, thread]) {
    const calls = [];
    const request = async (path, options) => {
      if (path === "auth/me/") return account;
      if (path === "support/channels/") return { accepting_messages: true };
      assert.equal(options.method, "POST");
      calls.push([path, Object.fromEntries(options.body)]);
      if (calls.length === 1) throw new Error("unconfirmed");
      return { id: parent ? id : thread };
    };
    const send = () => sendMessage(request, owner, { ...attempt, thread: parent }, true, signal());
    await assert.rejects(send(), /unconfirmed/);
    assert.equal(calls.length, 1);
    assert.equal(await send(), thread);
    assert.equal(calls.length, 2);
    assert.deepEqual(calls[0], calls[1]);
    assert.deepEqual(calls[1], [parent ? root + thread + "/messages/" : root, {
      body: attempt.body, client_id: id, ...(!parent && { topic: "order" })
    }]);
  }
});

test("support submission accepts approved document formats and rejects unsafe or empty requests", () => {
  for (const input of [
    { body: " " }, { body: "x".repeat(3001) }, { topic: "unknown" }, { thread: "bad" }, { id: "bad" },
    { file: new File(["x"], "x.pdf", { type: "text/html" }) },
    { file: new File(["x"], "x.png", { type: "application/pdf" }) },
    { file: new File([], "x.jpg", { type: "image/jpeg" }) },
    { file: new File([new Uint8Array(10 * 1024 * 1024 + 1)], "x.jpg", { type: "image/jpeg" }) }
  ]) assert.equal(messagePayload({ ...attempt, ...input }), null);
  for (const [type, name] of [["application/pdf", "a.pdf"], ["image/png", "a.PNG"], ["image/jpeg", "a.jpg"]]) {
    const file = new File(["synthetic"], name, { type });
    const form = messagePayload({ ...attempt, file, body: "" });
    assert.equal(form.get("document").name, name);
    assert.equal(form.get("client_id"), id);
    assert.equal(form.get("topic"), "order");
  }
});

test("a session or route change during channel validation prevents a late submission", async () => {
  const controller = new AbortController();
  const request = async (path, options) => {
    assert.equal(options.method, undefined);
    if (path === "auth/me/") return account;
    assert.equal(path, "support/channels/");
    controller.abort();
    return { accepting_messages: true };
  };
  await assert.rejects(sendMessage(request, owner, attempt, true, controller.signal), Unavailable);
});
