import type { Medicine } from "./types";

// Display-only illustrations for exact public records. Never used in receipts,
// structured product data, order snapshots or to infer availability.
const packs = new Map<string, readonly [string, string, string, string, string, string]>([
  ["MED-0001", ["14b3231c-90ee-4fc8-92ed-20306225d734", "Panadol", "500 mg", "tablet", "20 tablets", "GSK"]],
  ["MED-0002", ["c8d1034d-c170-43d7-a4b2-1886d6a9d606", "TotalVit", "", "tablet", "30 tablets", "TOTAL Pharma"]],
  ["MED-0003", ["0f3dd92a-73f7-4b4a-9b5f-4c027bbe2c0c", "Osteo One", "", "tablet", "30 tablets", "TOTAL Pharma"]],
  ["MED-0004", ["2781d901-31b0-4e03-898c-e5c31532a1c0", "Oligo Care", "", "tablet", "30 tablets", "MEYER Pharma"]],
  ["MED-0008", ["1300409a-56a0-461f-a484-4971579c428c", "Agexi-Clav", "375mg", "tablet", "6 tablets", "AGP Pharma"]],
  ["MED-0009", ["20a4a17e-0675-4816-848e-407e2f2bb6bb", "Agexi-Clav", "625 mg", "tablet", "6 tablets", "AGP Pharma"]],
  ["MED-0012", ["4324ef65-c2bc-4b54-a776-ee7122a269b6", "Mercip", "750 mg", "tablet", "10 tablets", "Martin Dow"]],
  ["MED-0013", ["a4fbb085-6f06-4591-a41e-b84f54418bee", "Rubifer", "", "syrup", "1 bottle", "AGP Pharma"]],
  ["MED-0014", ["286772ac-5fc0-4bef-9882-896ecb5085ab", "Moxiget", "400mg", "tablet", "4 tablets", "Getz Pharma"]],
  ["MED-0015", ["69c08a7a-4225-4a1a-bebe-0738b2542143", "Agipcin", "500mg", "tablet", "6 tablets", "AGP Pharma"]],
  ["MED-0016", ["f975852f-c01d-4e03-9286-a1a1763e62a0", "Agipcin", "250mg", "capsule", "6 capsules", "AGP Pharma"]],
  ["MED-0020", ["799b0f49-22bb-4186-b405-357f5ad1c58e", "Leflox", "250mg", "tablet", "12 tablets", "Getz Pharma"]],
  ["MED-0021", ["f29df12e-2aa3-4777-9ebf-071d85368aa4", "Mageston B6", "", "syrup", "1 bottle", "MEYER Pharma"]],
  ["MED-0029", ["04a2c6ea-8ce5-43b7-a54b-342c68743400", "Flagyl", "400mg", "tablet", "10 tablets", "Hoechst Pharma"]],
  ["MED-0030", ["17c7754e-e402-4c1f-ae8d-758edd3592e5", "Metrozin", "200mg", "tablet", "10 tablets", "Searle"]],
  ["MED-0044", ["b05579e3-dd4c-4ad5-a8ea-eec98768b9f6", "Toni-5", "", "syrup", "1 bottle", "AGP Pharma"]],
  ["MED-0045", ["5b5ee47e-7a19-4b76-92e1-d92aaa4c90dc", "Nero One Plus", "", "syrup", "1 bottle", "TOTAL Pharma"]],
  ["MED-0046", ["7c956ed3-c432-4c75-bde7-3cf6537e9450", "Bislari", "", "chewable tablet", "1 pack 30 tablet", "SAMI Pharma"]],
  ["MED-0047", ["48e11797-00e0-4bf2-bbf3-32eba1a020f2", "Bislari", "", "capsule", "1 pack 30 tablet", "SAMI Pharma"]],
  ["MED-0048", ["e149a24a-1670-408f-9ddd-5296de71520f", "Bislari", "", "syrup", "1 bottle", "SAMI Pharma"]],
  ["MED-0049", ["1ab7a707-53d5-4d12-8bd9-754a1896def3", "Tres-Orex Forte", "", "syrup", "1 bottle", "Highnoon Pharma"]],
  ["MED-0050", ["ead3aafd-255b-4a3e-9f6d-f451cf2d771d", "Oxidil", "250mg", "injection", "1 vial", "SAMI Pharma"]],
  ["MED-0051", ["4dfcb167-2b0c-43f5-abff-149fbaf2d68f", "Oxidil", "500mg", "injection", "1 vial", "SAMI Pharma"]],
  ["MED-0056", ["c7265352-bdc7-4766-976d-33af6213465e", "Risek", "40 mg", "powder", "10 powders", "Getz Pharma"]],
  ["MED-0057", ["4d7eb532-6d25-4eb3-b89f-60a9c247edc2", "Risek", "20mg", "powder", "10 powders", "Getz Pharma"]],
  ["MED-0059", ["15301b43-7688-4b63-83e3-186c3a0a7e80", "Amlo", "10mg", "tablet", "20 tablets", "Getz Pharma"]],
  ["MED-0060", ["faba9135-9343-420d-8f37-dfd668a12989", "Neurozin", "", "syrup", "1 bottle", "Pinewood Healthcare"]],
  ["MED-0061", ["4ca612a9-444f-4d0d-b4c3-39b00c518f4d", "Pedifen", "100mg", "syrup", "1 bottle", "ATABAY Pharma"]],
]);

export function packIllustration(medicine: Medicine, photo: string) {
  if (photo) return;
  const expected = packs.get(medicine.sku);
  if (!expected) return;
  const [id, name, strength, form, pack, manufacturer] = expected;
  if (medicine.id !== id || medicine.brand_name !== name || medicine.strength !== strength ||
      medicine.dosage_form?.name.toLowerCase() !== form || medicine.pack_size !== pack ||
      medicine.manufacturer?.name !== manufacturer) return;
  const retail = medicine.retail;
  if (retail && (retail.name.en !== name || retail.form?.en.toLowerCase() !== form ||
      retail.strength.en.replaceAll(" ", "") !== strength.replaceAll(" ", ""))) return;
  return "/pack-illustrations/" + medicine.sku + ".svg";
}
