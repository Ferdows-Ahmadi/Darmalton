import test from "node:test";
import assert from "node:assert/strict";
import {availablePictures, catalogueFilters, matchesCatalogue} from "../lib/working-catalogue.ts";

const item = {
  id:"pack", sku:"SKU-AB", status:"DRAFT", photos:[], pending:true,
  fields:{brand_name:"New pack", brand_name_dari:"نمونه", barcode:"0002"},
  source:{scope:"new", linked_at_import:true, confirmed:"one", origin:{B:"Prior name"}, flags:["SHARED BARCODE"]},
  missing:["price"], duplicates:[],
};

test("search and filters preserve the intake classification and optional fields",()=>{
  assert.equal(matchesCatalogue(item,"sku-ab نمونه"),true);
  assert.equal(matchesCatalogue(item,"prior 0002"),true);
  assert.equal(matchesCatalogue(item,"another"),false);
  for(const key of ["drafted","photos","prices","review","duplicates","incomplete"]) {
    assert.equal(catalogueFilters[key](item),true,key);
  }
  assert.equal(catalogueFilters.held(item),false);
  const archived={...item,archived:true};
  assert.deepEqual(Object.keys(catalogueFilters).filter(k=>catalogueFilters[k](archived)),["archived"]);
});

test("comparison photos and uploads for other drafts cannot be selected",()=>{
  const pictures=[
    {reference:"one",proposal_id:null}, {reference:"two",proposal_id:null,related:["SKU-AB"]},
    {reference:"three",proposal_id:"pack"}, {reference:"four",proposal_id:"other"},
  ];
  assert.deepEqual(availablePictures(item,pictures).map(p=>p.reference),["one","three"]);
});
