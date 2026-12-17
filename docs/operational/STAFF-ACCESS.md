# Personal staff access

## Sign in or activate

Open **/staff/login** on the pharmacy's HTTPS site. Use your own email, password and a fresh authenticator code. If you have a private invitation, open its link or select **Activate or recover access** and enter the code. Only use the official site.

An existing owner enters the current password twice. An invited employee chooses a personal password. If a setup key appears, add a time-based account in your authenticator, enter that key privately and confirm with its six-digit code. Save the eight one-use recovery codes separately. Return to sign-in and use a fresh code. A code cannot be used twice.

If you lost your authenticator, use **Activate or recover access** with one saved recovery code, your email and current password twice. Set up the replacement and save the new recovery codes. The old device and sessions expire on successful confirmation. A recovery code also works once in the normal sign-in form. If the owner has lost both factors or the password, use a separately authorized identity review. The initial appointment process cannot be repeated on a commissioned site.

## Invite and manage people

1. In **/staff/users**, choose **Invite employee**. Verify the person's identity and email, enter their real name, select their language and choose the appropriate role.
2. For a pharmacist, verify qualification before selecting **Pharmacist**. This role conveys pharmaceutical authority. Select the appropriate branch and **Pharmacy**. A dedicated courier account uses **Courier**. Other operators may receive **Dispatch** or **Finance** duties at a branch. An administrator role alone does not confer grant-management authority.
3. Enter your next unused six-digit code. The link appears once, lasts 15 minutes and is never sent automatically. Share it privately only with an approved, verified recipient. Never request an employee's personal password or recovery codes.
4. Open **Access** beside the employee to review recent activity, current duties and courier availability. Employees can toggle their own courier availability in the courier app. Duty changes end prior sessions. Reissue an unfinished invitation after a change.
5. To recover an employee's access, verify identity first. Choose **Reset access**, confirm the warning and use a fresh code. Give the replacement link privately. Previously active factors and sessions stop working. Use **Deactivate** to block access without deleting history.

## Handle support

In **/staff/support**, active clinical reviewers can select a queue, open an order-linked conversation, assign a reviewer and escalate to a pharmacist. Escalation permits only a pharmacist to reply or resolve. Assignment alone does not unlock attachments. The routing and resolution timeline is visible only to authorized staff.

## Initial site commissioning for the deployment operator

After applying migrations, use the backend management command only for a verified initial appointment. Record a decision UUID and provide a new private output file in a restricted directory outside source, logs and public storage.

~~~text
python manage.py issue_owner_activation <new-private-file> --decision <authorization-uuid>
~~~

The operator controls physical delivery to the owner. The file is created exclusively with mode 0600 on Linux. No email is sent. The default accepts only an existing active staff superuser with the ADMIN role and verifies current credentials and any existing factor. Use **--owner** with the approved UUID to bind the claim in advance. **--replace** revokes an unfinished invitation. **--new-owner** is reserved for an explicitly approved new identity and cannot replace an existing account. Never put the code in shell arguments, reports, messages or source. Discard the private file securely after attended handover.

The initial code expires after 24 hours and is exchanged once for a challenge lasting up to 15 minutes. Successful confirmation grants direct personnel, branch-duty and activity-review permissions. It adds no pharmacist authority, finance duty or superuser status.

## API contract

Paths below are relative to **/api/v1/**.

| Method and path | Purpose |
| --- | --- |
| POST auth/staff/activate/ | Exchange email, password and ticket for a confirmation challenge. Repeat email and password with the confirmation as ticket and an authenticator code. A saved recovery code can start device replacement. |
| GET auth/staff/access/ | Read the administrator's direct grant capabilities and active branches. An optional employee UUID returns permitted duties, assignments, enrollment state and activity according to authority. |
| POST auth/staff/access/ | Specify create, invite, reset, assign or revoke and a fresh approval code. Create takes identity and role, optionally branch with duty. Other actions require target. Assign and revoke require branch and duty. |
| GET staff/support/conversations/ | Optional queue filter of mine, open, escalated or closed. Detail includes eligible reviewers, assignment, resolution and history. |
| POST staff/support/conversations/{id}/assign/ | Supply assignee, the last seen updated_at and optional escalate. A stale revision, closed conversation or ineligible reviewer is rejected. |
| POST staff/support/conversations/{id}/close/ | Resolve a case once and record the reviewer and timestamp. |
