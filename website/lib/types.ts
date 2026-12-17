export type User = {
  id: string;
  email: string;
  phone?: string | null;
  first_name: string;
  last_name: string;
  role: string;
  can_review_prescriptions?: boolean;
  preferred_language?: string;
};

export type Category = {
  id: string;
  name: string;
  name_dari: string;
  name_pashto: string;
  slug: string;
  parent_id?: string | null;
  image_url?: string;
  display_order?: number;
  status?: string;
};

export type Medicine = {
  id: string;
  sku: string;
  brand_name: string;
  brand_name_dari: string;
  brand_name_pashto: string;
  retail?: {
    name: Record<"en" | "fa" | "ps", string>;
    strength: Record<"en" | "fa" | "ps", string>;
    pack: Record<"en" | "fa" | "ps", string>;
    image_url: string | null;
    thumbnail_url?: string | null;
    detail_image_url?: string | null;
    form?: Record<"en" | "fa" | "ps", string>;
    variant_label?: Record<"en" | "fa" | "ps", string>;
    generic_name?: Record<"en" | "fa" | "ps", string>;
    description?: Record<"en" | "fa" | "ps", string>;
    use?: Record<"en" | "fa" | "ps", string>;
    storage?: Record<"en" | "fa" | "ps", string>;
    image_kind: string;
    curated?: boolean;
    related_skus: string[];
    source_detail?: { ingredients: string[]; source_url: string; source_sha256: string } | null;
  };
  pricing?: { regular_price: string | null; selling_price: string | null; promotion_id: string | null; discount_percent: number | string | null };
  dispensing_status?: "unverified" | "prescription" | "non_prescription";
  generic_name: string;
  generic_name_dari: string;
  generic_name_pashto: string;
  manufacturer: Manufacturer | null;
  category: Category | null;
  dosage_form: {
    id: string;
    code: string;
    name: string;
    name_dari: string;
    name_pashto: string;
  };
  strength: string;
  pack_size: string;
  description: string;
  description_dari: string;
  description_pashto: string;
  family_code: string;
  shopper_category:
    | "medicines"
    | "vitamins-supplements"
    | "personal-care"
    | "baby-care"
    | "medical-devices"
    | "skin-care";
  prescription_required: boolean;
  image_url: string;
  images: {
    id: string;
    medicine_id: string;
    image_url: string;
    alt_text: string;
    is_primary: boolean;
    created_at: string;
    updated_at: string;
  }[];
  price: string | null;
  available_quantity: number;
  in_stock: boolean;
  /** Reported at the pharmacy only. Never use for online allocation. */
  pharmacy_in_stock?: boolean;
  family_variants?: Medicine[];
  barcode?: string | null;
  status?: "DRAFT" | "ACTIVE" | "INACTIVE" | "RECALLED";
  created_at?: string;
  updated_at?: string;
};

export type Manufacturer = {
  id: string;
  name: string;
  name_dari: string;
  name_pashto: string;
  country_code: string;
  website: string;
  logo_url: string;
  display_order: number;
  product_count: number;
  status?: "ACTIVE" | "INACTIVE";
  created_at?: string;
  updated_at?: string;
};

export type DosageForm = {
  id: string;
  code: string;
  name: string;
  name_dari: string;
  name_pashto: string;
};

export type CartItem = {
  authorization?: { status: string; max_quantity: number; remaining_quantity: number; expires_at: string | null } | null;
  id: string;
  medicine: Medicine;
  quantity: number;
  unit_price: string | null;
  line_total: string | null;
  available_quantity: number;
  prescription?: string | null;
};

export type Cart = {
  id: string;
  branch_id: string;
  items: CartItem[];
  item_count: number;
  subtotal: string;
  pricing_version?: string;
  discount_total?: string;
};

export type CheckoutQuote = {
  payment_options?: string[]; payment_method?: string;
  address_id: string; pricing_version: string; checkout_version: string;
  gross_subtotal: string; subtotal: string; discount_total: string;
  delivery_fee: string; total: string; product_count: number; pack_count: number;
};

export type PackSnapshot = {
  sku?: string | null; name_en?: string | null; name_fa?: string | null; name_ps?: string | null;
  strength?: string | null; strength_fa?: string | null; strength_ps?: string | null;
  pack_size?: string | null; pack_size_fa?: string | null; pack_size_ps?: string | null;
  dosage_form?: string | null; dosage_form_fa?: string | null; dosage_form_ps?: string | null; thumbnail_url?: string | null;
};

export type Address = {
  id: string;
  label: string;
  recipient_name: string;
  recipient_phone: string;
  country_code: string;
  province: string;
  city: string;
  district: string;
  street_address: string;
  landmark: string;
  delivery_instructions?: string;
  latitude?: string | null;
  longitude?: string | null;
  is_default: boolean;
};

export type OrderItem = {
  pack?: PackSnapshot | null;
  id: string;
  medicine_id: string | null;
  medicine_name: string;
  strength: string;
  dosage_form: string;
  quantity: number;
  unit_price: string;
  line_total: string;
};

export type StatusHistory = {
  id: number;
  from_status: string;
  to_status: string;
  note: string;
  created_at: string;
};

export type Order = {
  id: string;
  order_number: string;
  status: string;
  payment_method: string;
  payment_status: string;
  transfer_instructions?: string;
  currency_code: string;
  subtotal: string;
  delivery_fee: string;
  discount_total: string;
  grand_total: string;
  delivery_address: Record<string, string>;
  prescription_id: string | null;
  prescription_status_snapshot: string;
  prescription_expires_at_snapshot: string | null;
  items: OrderItem[];
  status_history: StatusHistory[];
  placed_at: string;
};

export type PrescriptionHistory = {
  id: number;
  from_status: string;
  to_status: string;
  action: string;
  customer_visible_note: string;
  created_at: string;
};

export type AuthorizedMedicine = {
  pack?: PackSnapshot | null;
  remaining_quantity?: number;
  id: string;
  medicine_id: string;
  medicine_name: string;
  max_quantity: number;
  instructions: string;
};

export type Prescription = {
  authorization_status?: string;
  id: string;
  document_url: string;
  original_filename: string;
  patient_name: string;
  contact_phone: string;
  delivery_preference: string;
  customer_note: string;
  status: string;
  customer_visible_note: string;
  clarification_request: string;
  customer_response: string;
  expires_at: string | null;
  review_started_at: string | null;
  reviewed_at: string | null;
  created_at: string;
  updated_at: string;
  can_cancel: boolean;
  can_respond: boolean;
  can_add_to_cart: boolean;
  authorized_medicines: AuthorizedMedicine[];
  history: PrescriptionHistory[];
};

export type AppNotification = {
  support_id?: string | null;
  id: string;
  kind: string;
  title: string;
  message: string;
  title_en: string;
  message_en: string;
  title_ps?: string;
  message_ps?: string;
  prescription_id: string | null;
  order_id: string | null;
  read_at: string | null;
  created_at: string;
};

export type PublicBanner = {
  id: string;
  code: string;
  placement: "HOME_HERO" | "HOME_SECONDARY" | "CATALOGUE";
  title: string;
  title_dari: string;
  title_pashto: string;
  body: string;
  body_dari: string;
  body_pashto: string;
  image_url: string | null;
  mobile_image_url: string | null;
  alt_text: string;
  alt_text_dari: string;
  alt_text_pashto: string;
  action_label: string;
  action_label_dari: string;
  action_label_pashto: string;
  action_url: string;
  text_alignment: "START" | "CENTER" | "END";
  overlay_style: "LIGHT" | "DARK" | "NONE";
  display_order: number;
  publish_from: string | null;
  publish_until: string | null;
  created_at: string;
  updated_at: string;
};

export type PublicAnnouncement = {
  title_pashto?: string;
  body_pashto?: string;
  action_label_pashto?: string;
  id: string;
  level: "INFO" | "SUCCESS" | "WARNING" | "CRITICAL";
  placement: "GLOBAL" | "HOME" | "CHECKOUT";
  title: string;
  title_dari: string;
  body: string;
  body_dari: string;
  action_label: string;
  action_label_dari: string;
  action_url: string;
  display_order: number;
  publish_from: string | null;
  publish_until: string | null;
  created_at: string;
  updated_at: string;
};

export type PublicContentPage = {
  title_pashto?: string;
  body_pashto?: string;
  summary_pashto?: string;
  alt_text_pashto?: string;
  id: string;
  content_type: "INFORMATIONAL" | "HEALTH_ARTICLE";
  slug: string;
  title: string;
  title_dari: string;
  summary: string;
  summary_dari: string;
  body: string;
  body_dari: string;
  image_url: string | null;
  alt_text: string;
  alt_text_dari: string;
  author_source: string;
  display_order: number;
  publish_from: string | null;
  publish_until: string | null;
  created_at: string;
  updated_at: string;
};

export type PublicFeaturedMedicine = {
  id: string;
  medicine_id: string;
  family_code: string;
  medicine_name: string;
  medicine_name_dari: string;
  placement:
    | "HOME_FEATURED"
    | "HOME_RECOMMENDED"
    | "CATALOGUE_FEATURED";
  label: string;
  label_dari: string;
  display_order: number;
  publish_from: string | null;
  publish_until: string | null;
  created_at: string;
  updated_at: string;
};

export type PageResult<T> = {
  count: number;
  next: string | null;
  previous: string | null;
  results: T[];
};
