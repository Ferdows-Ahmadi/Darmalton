import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const read = name => readFile(new URL("../components/staff/" + name + ".tsx", import.meta.url), "utf8");

test("private invitations travel only via a URL fragment and the activation exchange", async () => {
  const [access, setup] = await Promise.all([read("StaffAccess"), read("StaffActivation")]);
  assert.match(access, /\/staff\/login#activate=/);
  assert.match(setup, /window\.history\.replaceState/);
  assert.match(setup, /setup\.confirmation \|\| fields\.get\("ticket"\)/);
  assert.match(setup, /"auth\/staff\/activate\/"/);
  assert.doesNotMatch(access + setup, /sessionStorage|localStorage|console\.|document\.cookie/);
});

test("the workforce modal never chooses or sends another employee's password", async () => {
  const panel = await read("StaffAccess");
  assert.match(panel, /approval: fields\.get\("approval"\)/);
  assert.match(panel, /name="approval" required autoComplete="one-time-code"/);
  assert.doesNotMatch(panel, /name="password"|payload\.password|fields\.get\("password"\)/);
  assert.match(panel, /data\?\.protected/);
});
