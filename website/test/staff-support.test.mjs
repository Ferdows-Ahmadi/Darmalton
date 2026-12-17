import test from "node:test";
import assert from "node:assert/strict";
import { assignmentPayload, replyPayload, supportAttachment } from "../lib/staff-support.ts";

const id = "11111111-1111-1111-1111-111111111111";
const messageId = "22222222-2222-2222-2222-222222222222";

test("routing is revision-bound and escalated cases require a listed pharmacist", () => {
  const thread = {
    updated_at: "2026-01-01T18:25:00Z",
    reviewers: [{id, pharmacist:false}, {id:messageId, pharmacist:true}]
  };
  assert.deepEqual(assignmentPayload(thread, messageId, true), {
    assignee: messageId, updated_at: thread.updated_at, escalate: true
  });
  assert.equal(assignmentPayload(thread, id, true), null);
  assert.equal(assignmentPayload({...thread, escalated:true}, id, false), null);
  assert.equal(assignmentPayload({...thread, closed:true}, messageId, false), null);
  assert.equal(assignmentPayload(thread, "unlisted", false), null);
});

test("only an authorized participant can access a private support attachment on an open thread", () => {
  const thread = { id, closed: false, can_download_attachments: true };
  const message = { id: messageId, mime: "application/pdf" };
  assert.equal(supportAttachment(thread, message), `/api/backend/staff/support/conversations/${id}/attachments/${messageId}`);
  for (const change of [{ closed: true }, {can_download_attachments:undefined}, {can_download_attachments:false}, {id:"../"}]) {
    assert.equal(supportAttachment({...thread,...change}, message), null);
  }
  assert.equal(supportAttachment(thread,{...message,mime:""}),null);
  assert.equal(supportAttachment(thread,{...message,id:"../"}),null);
});

test("an interrupted reply reuses its exact client id, file and text", () => {
  const file = new File(["synthetic"], "example.pdf", {type:"application/pdf"});
  const draft = {id, body:"  Acknowledged  ", file};
  for (let attempt = 0; attempt < 2; attempt++) {
    const payload = replyPayload(draft);
    assert.equal(payload.get("client_id"),id);
    assert.equal(payload.get("body"),"Acknowledged");
    assert.equal(payload.get("document"),file);
    assert.deepEqual([...payload.keys()], ["client_id","body","document"]);
  }
});

test("support refuses empty and oversized replies or unsupported attachments", () => {
  assert.equal(replyPayload({id,body:"   "}),null);
  assert.equal(replyPayload({id,body:"x".repeat(3001)}),null);
  assert.equal(replyPayload({id,body:"",file:new File(["text"], "bad.txt")}),null);
  assert.equal(replyPayload({id,body:"",file:{name:"oversize.jpg",size:10485761}}),null);
});
