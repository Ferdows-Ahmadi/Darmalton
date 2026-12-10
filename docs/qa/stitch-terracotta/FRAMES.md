# Stitch design inventory

The three archives contain 41 distinct HTML frames and no local image files. V3 supplies the customer workflows and splash screen. V4 supplies the approved onboarding and identity screens. Each row identifies the corresponding Flutter route or state. Consult the release evidence for test and visual status. A route mapping alone does not establish visual or functional acceptance.

| Export | Frame | Flutter route or state |
| --- | --- | --- |
| stitch_darmalton_digital_pharmacy_ui.zip | `v4_recovery_forgot_inbox` | /account/email/forgot |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_homepage_final` | /catalogue |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_catalog_final` | /categories and /search |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_product_details_final` | /medicines/:id |
| stitch_darmalton_digital_pharmacy_ui.zip | `v4_recovery_new_password_states` | /account/confirm · valid reset link |
| stitch_darmalton_digital_pharmacy_ui.zip | `v4_authentication_states` | Login and register errors, session expiration and guest cart merging |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_prescription_final` | /prescription |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_search_filters_sorting` | /search |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_order_confirmation` | /orders/:id/confirmation |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_cart_final` | /cart |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_detailed_receipt` | /orders/:id/receipt |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_add_edit_address_coverage` | /addresses/new and /addresses/:id/edit |
| stitch_darmalton_digital_pharmacy_ui.zip | `v3_prescription_history_details` | /prescription · owner history/detail |
| stitch_darmalton_digital_pharmacy_ui.zip | `v4_onboarding_3_delivery` | /onboarding · third page |
| stitch_darmalton_digital_pharmacy_ui.zip | `v4_recovery_email_sent` | /account/email/forgot · accepted email request |
| stitch_darmalton_digital_pharmacy_ui.zip | `v4_recovery_link_expired` | /account/confirm · expired or consumed recovery token |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_notifications_details` | /notifications → /notifications/:id |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_account_final` | /profile |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_account_security_email_password_deletion` | /settings/security |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_edit_profile_final` | /settings/profile |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_edit_profile_medical_expanded` | /settings/profile · optional medical fields |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_privacy_policy_support_history` | /settings/privacy and /settings/help · conversation history |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_delivery_addresses_final` | /addresses |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_order_cancellation_refund_media_viewer` | /orders/:id/returns · receipt/attachments and product viewers use actual media |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_empty_loading_system_states` | Shared skeleton, empty, error, retry and availability states across the data screens |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_orders_final` | /orders |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_order_tracking` | /orders/:id |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v4_email_verified` | /account/confirm · successful verification |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v4_verification_link_expired` | /account/confirm · expired or consumed verification token |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_favorites_final` | /favorites |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v4_sign_in` | /login |
| stitch_darmalton_digital_pharmacy_ui (1).zip | `v3_splash` | Native launch and /splash |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v3_support_chat` | /settings/help · selected conversation |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v4_welcome` | /welcome |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v3_customer_support_final` | /settings/help and /settings/contact |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v4_email_verification` | /account/email/pending · verification and resend |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v3_checkout_final` | /checkout |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v4_onboarding_2_prescriptions` | /onboarding · second page |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v4_onboarding_1_discover` | /onboarding · first page |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v4_register` | /register |
| stitch_darmalton_digital_pharmacy_ui (2).zip | `v4_password_reset_success` | /account/confirm · reset success |

## Measurements

The reference canvas is 390 logical pixels wide. The HTML specifies a warm cream surface `#FAF7F2`, ink `#181715`, terracotta `#A84629`, peach `#F7DFCE`, muted text `#645F57` and a `#E7E2D9` border. The mobile font is Vazirmatn, local TTF weights 400, 500 and 700. Export scripts that emulate authentication, stock, orders and other state have no place in the Flutter runtime.
