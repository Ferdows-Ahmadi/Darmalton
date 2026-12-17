# Staff catalogue

Open `/staff/catalogue` to search by name, product code, barcode or original worksheet text. Filters include imported drafts, supplier holds at intake, missing fields, missing photos, prices, possible duplicates, review status and archives. The intake filters preserve the original group even after a pharmacist resolves a record.

Active administrators can prepare proposals and access the original historical workbook. Assigned pharmaceutical staff can prepare proposals, resolve holds and approve publication. Changes to an existing medicine require clinical authority for all branches with lots. The public catalogue never receives the proposal, original workbook, input costs or comparison images.

1. Open a record or create a blank draft. Keep genuinely unknown details empty. Saving creates a private proposal and leaves the published listing unchanged.
2. Compare the supplied worksheet row, price and photographs against the exact pack. Record the basis for resolving discrepancies. A conflicting supplier price remains evidence until an authorized user enters and approves a new price.
3. Save before uploading each photograph. Select the main photograph or remove proposed photos and save. Only a confirmed source match or an upload for this product may be added to the existing pictures. Open the preview to inspect each image. Publication checks the pharmacy's photo policy.
4. Enter a decision reference. Reject a proposal to request correction, or create a linked unpublished product once the identity is established. The latter requires type, brand, form, pack size and manufacturer. A new supplier entry also requires a resolution note.
5. Complete the publication checklist. Verify the proposed price, photo rights, local dispensing evidence and exact presentation. Choose an explicit dispensing decision and approve publication. Review active lots in the pharmacy workspace before changing their prices. Separate stock, expiry, recall, payment and ordering controls continue to apply.
6. Archive to remove a listing from sale. Restore returns it to review. Reload a linked record only when it is appropriate to replace proposed pack details and pictures with the current catalogue copy.

## Excel

Store exported files privately. Edit only the Drafts sheet. Keep existing codes and revisions. Add rows with new codes and blank revisions. Keep barcodes as text. Empty cells clear the corresponding proposed values. The Assigned lots sheet, when present, shows current lots and purchase costs limited to the clinician's assigned branches. Importing never posts receipts, changes quantities, updates current lot prices or publishes products. Review the preview before applying the same file. Use the pharmacy workspace to enter a verified receipt and required inspections.

## API

Every route below is relative to `/api/v1/staff/catalogue/`. All responses use private, non-cacheable delivery.

| Method and path | Payload or response |
| --- | --- |
| GET root | Records, intake metadata, photo references, choices and access flags |
| GET ?photo=reference | Private image bytes |
| GET ?export=xlsx | Versioned proposal workbook, including the assigned lot snapshot for clinicians |
| GET ?export=original | Original supplier workbook with historical costs, administrators only |
| GET {id}/ | Latest thirty recorded actions |
| POST root | create with optional sku and fields, or open with an existing medicine sku |
| POST root, multipart | excel with file, then repeat with confirm set to the preview digest |
| POST {id}/ | save with fields and optional ordered photos, or refresh, archive or restore |
| POST {id}/, multipart | upload with photo up to 5 MB |
| POST {id}/ | reject, convert or publish with notes. Publishing also needs verified true and classification prescription or non_prescription |

All POST requests name the operation in action. Per-record requests also send the last observed integer revision. Reload on conflicts. Invalid proposals and stale workbook versions are rejected atomically.

## Private intake

Back up the database and media first. Keep ordering closed and the package outside the checkout and public media roots. Run migrations, then `python manage.py load_catalogue /private/intake.zip` to validate the authorized package and simulate the complete transaction. Run with `--apply` after checking the results. Repeating an installed import checks the recorded package and row counts and leaves staff edits intact. Original files and comparison pictures are backed up with PostgreSQL. A failed import rolls back the transaction. For a code rollback preserve the additive tables. Restore a pre-import database only before subsequent writes or after separately reconciling later records.
