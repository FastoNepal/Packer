import 'package:flutter_test/flutter_test.dart';
import 'package:packer/features/views/audit_product/providers/store_audit_provider.dart';

void main() {
  test('store audit tag rules', () {
    final p = StoreAuditProvider();

    expect(StoreAuditProvider.isRackCode('rack-12'), isTrue);
    expect(p.addTag('carton-9'), StoreAuditTagResult.invalid);

    // first tag picks the product, any count allowed
    expect(p.addTag('42-a'), StoreAuditTagResult.ok);
    expect(p.productId, 42);
    expect(p.addTag('42-b'), StoreAuditTagResult.ok);
    expect(p.addTag('42-a'), StoreAuditTagResult.duplicate);
    expect(p.addTag('7-x'), StoreAuditTagResult.otherProduct);
    expect(p.tags.length, 2);

    p.clearProduct();
    expect(p.addTag('7-x'), StoreAuditTagResult.ok);
  });

  test('rack name parsed from QR', () {
    expect(StoreAuditProvider.rackNameOf('fasto_rack_WAR-S-F-5-L_6714'),
        'WAR-S-F-5-L');
    expect(StoreAuditProvider.rackNameOf('rack_A1'), 'A1');
  });
}
