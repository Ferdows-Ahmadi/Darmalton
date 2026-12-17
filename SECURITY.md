# Security and privacy

Report suspected incidents privately to the designated operator. Withhold customer identifiers, private documents, passwords, recovery codes, signing material and payment data. Supply a release identifier, redacted request ID, impact, timestamp and synthetic reproduction. The launch gate requires a named contact and an exercised escalation path.

## Identity and permissions

Django owns authentication and authorization. The website keeps refresh credentials in HttpOnly cookies, checks browser write origins and restricts the generic proxy. The mobile client uses the platform credential store. Refresh rotation and staff factor versions limit reuse. Google ID tokens are verified against the approved audience. The ID-token flow uses no OAuth client secret.

The privileged account model, network boundaries, identity counter storage, administrator controls, private key format, enrollment, two-person reset and retention procedures are in [security operations](docs/remediation/SECURITY_WORK.md). Provide only the exact ingress peers. Empty admin networks deny remote admin. Staff MFA requires the private key. Never grant a real duty from an automatic seed or an inferred job title. Clinical power requires pharmacist authority, including for superusers. Specific branch assignments govern delivery, cash, recalls and readiness.

## Records and response

Use [the operations guide](docs/remediation/OPERATIONS.md) for operational roles. Serve no private volume through a static handler. Production requires document scanning and private encryption. A missing key, scanner or approved policy blocks the respective operation. Request and document evidence stays within the database administrator trust boundary. Secure the database, temporary directories, Docker access, backup mounts, log sinks and recovery material separately. Verify actual upload limits, scanner signatures, MFA recovery, audit retention and isolation before real use.

During a suspected disclosure, suspend affected channels, preserve restricted evidence, revoke affected sessions through approved procedures, notify the designated security and clinical leads, assess reporting obligations with counsel and rehearse recovery in isolation. A suspected batch incident requires an immediate clinical hold and the order follow-up process. External notification, key replacement, erasure and release require specific authorization.

See [deployment](docs/DEPLOYMENT.md), [recovery](docs/BACKUP_AND_RESTORE.md) and [launch gates](docs/remediation/LAUNCH_READINESS.md). Local tests establish no certification or independent penetration assessment.
