import assert from "node:assert/strict";
import test from "node:test";
import * as storefront from "../lib/storefront.ts";

test("photo holds match exact public and proxied assets and preserve pack facts and replacements", () => {
  const held = [
    "e750f0a0-1dd4-4205-9463-eabaeea08938",
    "cb5b70f2-14ed-4934-9757-032516de809d",
    "e7bfdb07-a716-4477-8b95-9c3c85293dee",
    "f012dc8a-94e1-40f5-a1b0-ac2355397ee8",
    "a2b737e4-503e-4f8b-a4a9-e675ccf748d4",
    "2ac7e7f9-d216-46b8-96b6-c1c8529de2c8",
    "01e646b8-24f3-4c84-8556-e7e689398622",
    "8eae8d6a-97a8-4dd1-b9a6-a2c95ddb9835",
    "6dd4e015-f090-4b5d-ba08-e5aa385aeb5f",
    "1d9f9bea-947b-4812-8a4b-ec8c20594e76"
  ];
  const replacement = "/api/assets/api/v1/medicine-images/00000000-0000-0000-0000-000000000002/content";
  for (const id of held) {
    const original = `https://api.darmalton.com/api/v1/medicine-images/${id}/content/`;
    const proxy = `/api/assets/api/v1/medicine-images/${id}/content?size=thumbnail`;
    const retail = { image_kind:"catalogue upload", strength:{en:"100 mg"}, pack:{en:"6 tablets"},
      thumbnail_url:proxy, image_url:original, detail_image_url:original };
    const item = { retail };
    assert.ok(storefront.excludedPackImage(retail.image_kind, original));
    assert.ok(storefront.excludedPackImage(retail.image_kind, proxy));
    assert.equal(storefront.snapshotPack({ thumbnail_url:proxy },"en",{medicine_name:"Test"}).image,"");
    for (const size of ["thumbnail", "detail"]) {
      assert.deepEqual(storefront.retailPack(item,"en",size), {image:"",strength:"100 mg",pack:"6 tablets"});
      const next = {...item, retail:{...retail,thumbnail_url:null,image_url:replacement,detail_image_url:null}};
      assert.equal(storefront.retailPack(next,"en",size).image,replacement);
    }
  }
});
