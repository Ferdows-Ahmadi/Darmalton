import 'package:darmalton_pharmacy/src/core/favorite_ledger.dart';
import 'package:flutter_test/flutter_test.dart';
void main(){
 test('legacy guest packs migrate once and pending changes persist per account',(){
 final ledger=FavoriteLedger.decode(['a','b']);
 final one=ledger.claim('one');expect(one.add,{'a','b'});one.change({'a'});
 expect(one.remove,{'b'});expect(one.add,{'a'});
 final restored=FavoriteLedger.decode(ledger.toJson());
 expect(restored.claim('two').ids,isEmpty);
 expect(restored.claim('one').ids,{'a'});expect(restored.guest,isEmpty);
 restored.guest.add('c');expect(restored.claim('two').add,{'c'});
 expect(restored.claim('one').ids,{'a'});
 });
}
