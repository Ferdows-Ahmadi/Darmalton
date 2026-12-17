# PostgreSQL and media recovery

A snapshot includes the PostgreSQL dump, public catalogue media, private prescriptions, avatars, CMS images and support attachments. A repeatable-read PostgreSQL transaction exports the same snapshot to pg_dump and the file-reference inventory. An absent referenced file or detected in-place content change fails the backup. Treat stored object names as immutable. Schedule concurrent bulk deletes or external media rewrites outside the backup window.

GnuPG encrypts the archive as it streams. The encrypted manifest contains each member's SHA-256, the release commit, PostgreSQL version, UTC timestamp and reference count. Only ciphertext and its checksum persist on the backup host. The recovery command checks the ciphertext checksum, GnuPG integrity, every member digest and restored database file references. Hold the offline private key, trusted public-key fingerprint, image digests, approved configuration and separate secret recovery material under independent custody. A checksum alone does not authenticate an attacker-controlled backup. Protect mirror retention and key distribution separately.

## Provision and schedule

1. Provision a local backup directory and a dedicated off-server filesystem mount with independent snapshots or object lock. Allow container UID 10001 to write both directories. Give the operator accountable read/rotation access. Verify the off-server mount resolves to the intended remote share.
2. Export only the recovery recipient's public encryption key to a read-only file. Verify its fingerprint out of band. Set `BACKUP_DIR`, `BACKUP_OFFSITE_DIR`, `BACKUP_RECIPIENT_FILE`, `RELEASE_COMMIT` and `ENV_FILE` in the protected launcher environment. The mounts are required and must exist.
3. Build the recovery image from the same checkout with `docker compose --env-file "$ENV_FILE" -f docker-compose.production.yml -f docker-compose.recovery.yml build recovery`. Set `RELEASE_COMMIT` to the actual deployed image source.
4. Run `scripts/production/backup-postgres.sh` at least daily through the site's service timer or cron. The script locks overlapping invocations, verifies the encrypted mirror copy before rotating local bundles and returns nonzero on failure. Default local retention is 14 days. Approve a separate backup retention and lawful erasure schedule before production activation.
5. Set initial operating targets of a 24-hour recovery point and a four-hour recovery time for a pilot rehearsal. Measure both with the actual dataset before approving them. Page the duty operator for any nonzero exit or a missing successful backup within 26 hours.

## Restore drill

On an isolated recovery host install PostgreSQL 17 client tools, GnuPG and the matching backend dependencies and source. Import the offline recovery key into the protected recovery keyring. Supply a **maintenance database on the isolated PostgreSQL instance** in DATABASE_URL, with permission to create a fresh database. Supply empty application media roots to define storage mapping. Use protected storage with space for the decrypted archive, extracted dump and both restored media trees.

```sh
python backend/manage.py recovery_bundle restore /mirror/<bundle> drill_new /secure/new_media
```

The target database must be new and the output path absent. A failed restore may leave the newly created database for investigation. The command never replaces an existing database. Configure a temporary backend with the new database and `DJANGO_MEDIA_ROOT=/secure/new_media/public` and `DJANGO_PRIVATE_MEDIA_ROOT=/secure/new_media/private`. Apply the deletion/hold register, run migration checks and smoke tests behind an isolated network, then record the release, bundle, reference count, time and operator. The controlled production recovery procedure requires owner approval, a maintenance window, current backup and verified key custody.

For the synthetic developer drill set DATABASE_URL to a local QA maintenance database, PGPASSFILE for the QA role, and put PostgreSQL 17 and GnuPG on PATH. Run `python scripts/production/drill_recovery.py`. This creates unique empty databases, tests public, prescription and support file round-trips, and removes the synthetic databases it successfully created. Legacy dump-only backups cover the database alone.
