import 'dart:io';

import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:dio/dio.dart';

const _imageHost = 'https://stitch-fixture.invalid';
String stitchPhoto(String name) => '$_imageHost/$name.webp';

const products = [
  ('paracetamol', 'پراستامول ۵۰۰', '85', 'قرص', 'دواها'),
  ('vitamin-d', 'ویتامین D3 ۱۰۰۰', '360', 'کپسول', 'ویتامین‌ها'),
  ('moisturizer', 'مرطوب‌کننده پوست حساس', '580', 'کرم', 'مراقبت پوست'),
  ('glucose', 'دستگاه قند خون', '1750', 'دستگاه', 'تجهیزات طبی'),
  ('amoxicillin', 'اموکسی‌سیلین ۵۰۰', '140', 'کپسول', 'دواها'),
  ('pressure', 'فشارسنج دیجیتال بازویی', '2420', 'دستگاه', 'تجهیزات طبی'),
  ('cough', 'شربت گیاهی سرفه', '190', 'شربت', 'دواها'),
  ('first-aid', 'کیت کمک‌های اولیه', '780', 'کیت', 'تجهیزات طبی'),
  ('oral', 'ست بهداشت دهان', '220', 'تیوب', 'بهداشت'),
  ('omega', 'کپسول امگا ۳ پلاس', '590', 'کپسول', 'ویتامین‌ها'),
  ('baby', 'ست مراقبت طفل', '540', 'ست', 'مراقبت طفل'),
  ('multivitamin', 'مولتی‌ویتامین روزانه', '640', 'کپسول', 'ویتامین‌ها'),
  ('paracetamol-box', 'پراستامول ۲۵۰ میلی‌گرم', '65', 'قرص', 'دواها'),
  ('iron', 'کپسول زینک پلاس', '220', 'کپسول', 'ویتامین‌ها'),
  ('cleanser', 'سرم آبرسان پوست', '580', 'سرم', 'مراقبت پوست'),
  ('baby-wipes', 'دستمال مراقبت طفل', '180', 'بسته', 'مراقبت طفل'),
];

Medicine stitchPack(
  int index, {
  String? id,
  String? price,
  bool stocked = true,
}) {
  final entry = products[index];
  return Medicine.fromJson({
    'id': id ?? entry.$1,
    'sku': id ?? entry.$1,
    'brand_name': entry.$2,
    'brand_name_dari': entry.$2,
    'generic_name': index == 0 ? 'Paracetamol' : '',
    'strength': switch (index) {
      0 || 4 => '500 mg',
      1 => '1000 IU',
      12 => '250 mg',
      _ => '',
    },
    'dosage_form': {'name': entry.$4, 'name_dari': entry.$4},
    'category': {
      'id': entry.$5,
      'name': entry.$5,
      'name_dari': entry.$5,
      'slug': entry.$5,
    },
    'manufacturer': {'id': 'supplier', 'name': 'داروسازی فارما'},
    'pack_size': index == 0 || index == 4 || index == 12 ? '۲۰ عددی' : '۱ بسته',
    'description_dari': index == 0
        ? 'قرص پراستامول برای تسکین دردهای خفیف و کاهش تب.'
        : '',
    'storage_instructions': 'در مکانی خشک و دور از نور مستقیم نگهداری شود.',
    'price': price ?? entry.$3,
    'available_quantity': stocked ? 24 : 0,
    'prescription_required': index == 4,
    'dispensing_status': index == 4 ? 'prescription' : 'non_prescription',
    'image_url': stitchPhoto(entry.$1),
  });
}

final stitchProducts = [
  for (final i in [0, 2, 1, 4, 5, 11, 9, 12, 10, 13, 7, 6, 3, 14, 8, 15])
    stitchPack(i),
  stitchPack(1, id: 'vitamin-d-extra', price: '420'),
  stitchPack(6, id: 'cough-extra', price: '240'),
];
final stitchSearch = [
  for (final i in [1, 9, 12, 5, 4, 6]) stitchPack(i),
];
final stitchFavorites = [
  stitchPack(2),
  stitchPack(1),
  stitchPack(9),
  stitchPack(0),
  stitchPack(4),
  stitchPack(6, stocked: false),
];

Medicine stitchDetail() {
  final base = stitchPack(0).toJson();
  final header = {
    ...base,
    'family_code': 'paracetamol',
    'brand_name': 'Paracetamol',
    'brand_name_dari': 'قرص پراستامول',
    'image_url': stitchPhoto('paracetamol-hero'),
    'images': [
      for (final name in [
        'paracetamol-hero',
        'paracetamol-pack',
        'paracetamol-box',
      ])
        {'image_url': stitchPhoto(name)},
    ],
  };
  return Medicine.fromJson({
    ...header,
    'family_variants': [
      header,
      {
        ...header,
        'id': 'para-250',
        'sku': 'para-250',
        'strength': '250 mg',
        'price': '65',
      },
      {
        ...header,
        'id': 'para-10',
        'sku': 'para-10',
        'pack_size': '۱۰ عددی',
        'price': '110',
      },
      {
        ...header,
        'id': 'para-extended',
        'sku': 'para-extended',
        'strength': '650 mg',
        'available_quantity': 0,
      },
    ],
  });
}

Address reviewAddress(
  String id,
  String label,
  String district,
  String street,
  String instructions,
) => Address.fromJson({
  'id': id,
  'label': label,
  'recipient_name': 'احمد فرهاد',
  'recipient_phone': '+93700123456',
  'province': 'کابل',
  'city': 'کابل',
  'district': district,
  'street_address': street,
  'landmark': 'نزدیک مسجد جامع کارته چهار',
  'delivery_instructions': instructions,
  'is_default': id == 'home',
  'country_code': 'AF',
});

final reviewAddresses = [
  reviewAddress(
    'home',
    'منزل',
    'شهر نو',
    'کوچه سوم، خانه نمبر ۱۴',
    'زنگ طبقه دوم را بزنید',
  ),
  reviewAddress(
    'work',
    'محل کار',
    'وزیر اکبر خان',
    'سرک چهارم، دفتر مرکزی',
    'تحویل به پذیرش',
  ),
  reviewAddress(
    'family',
    'منزل والدین',
    'کارته سه',
    'سرک دارالامان، خانه ۱۲',
    'تماس قبل از رسیدن',
  ),
];

Cart stitchCart({bool empty = false}) => Cart(
  id: 'stitch-cart',
  items: empty
      ? []
      : [
          for (final (index, price) in [
            (0, '85.00'),
            (4, '140.00'),
            (2, '580.00'),
          ])
            CartItem(
              id: 'line-$index',
              medicine: stitchPack(index),
              quantity: 1,
              availableQuantity: 24,
              unitPrice: price,
              lineTotal: price,
              prescriptionId: index == 4 ? 'RX-20108' : null,
            ),
        ],
  subtotal: empty ? '0.00' : '805.00',
);

Map<String, dynamic> reviewPrescription(String id, String state) => {
  'id': id,
  if (id == '20419') 'original_filename': 'prescription-reference.jpg',
  'patient_name': 'احمد فرهاد',
  'status': state,
  'created_at': '2026-12-10T07:45:00Z',
  'customer_visible_note':
      'نسخه شما دریافت شد و در صف بررسی داروخانه قرار دارد.',
  'can_respond': state == 'CLARIFICATION_REQUESTED',
  'clarification_request': state == 'CLARIFICATION_REQUESTED'
      ? 'لطفاً تصویر روشن‌تر از نام دوا و غلظت آن ارسال کنید.'
      : '',
  'can_add_to_cart': state == 'APPROVED',
  'expires_at': '2040-12-30T12:00:00Z',
  if (id == '20419')
    'history': [
      {
        'to_status': 'SUBMITTED',
        'action': 'SUBMITTED',
        'created_at': '2026-12-10T07:45:00Z',
      },
    ],
  'authorized_medicines': state != 'APPROVED'
      ? []
      : [
          {
            'id': 'auth-5',
            'medicine_id': 'amoxicillin',
            'medicine_name': 'اموکسی‌سیلین ۵۰۰',
            'max_quantity': 2,
            'remaining_quantity': 2,
          },
        ],
};

final reviewPrescriptions = [
  reviewPrescription('20419', 'UNDER_REVIEW'),
  reviewPrescription('RX-20108', 'APPROVED'),
  reviewPrescription('RX-4084', 'CLARIFICATION_REQUESTED'),
  reviewPrescription('RX-4079', 'CANCELLED'),
];

Map<String, dynamic> reviewOrder(
  String number,
  String state, {
  bool confirmation = false,
}) => {
  'id': number,
  'order_number': '#DRM-$number',
  'status': state,
  if (number == '84102') 'prescription_id': '20419',
  'placed_at': '2026-12-11T09:15:00Z',
  'payment_method': 'CASH_ON_DELIVERY',
  'subtotal': confirmation ? '795.00' : '805.00',
  'delivery_fee': '50.00',
  'discount_total': '50.00',
  'grand_total': confirmation ? '795.00' : '805.00',
  'delivery_address': reviewAddresses.first.toJson().map(
    (key, value) => MapEntry(key, '${value ?? ''}'),
  ),
  'items': [
    for (final (index, price)
        in confirmation
            ? [(1, '280'), (9, '450'), (12, '65')]
            : number == '84102'
            ? [(1, '280')]
            : [(0, '85'), (4, '140'), (2, '580')])
      {
        'id': 'item-$index',
        'medicine_id': stitchPack(index).id,
        'medicine_name': stitchPack(index).displayName,
        'quantity': 1,
        'unit_price': price,
        'line_total': price,
        'pack': {
          'medicine_id': stitchPack(index).id,
          'name': stitchPack(index).displayName,
          'thumbnail_url': stitchPack(index).imageUrl,
        },
      },
  ],
  'status_history': [
    for (final step in [
      'PENDING',
      if (state != 'PENDING') 'CONFIRMED',
      if (state == 'OUT_FOR_DELIVERY') ...[
        'PREPARING',
        'READY',
        'OUT_FOR_DELIVERY',
      ],
    ])
      {'to_status': step, 'created_at': '2026-12-11T09:15:00Z', 'note': ''},
  ],
};

final reviewOrders = [
  for (final (number, state) in [
    ('8492', 'OUT_FOR_DELIVERY'),
    ('8501', 'PENDING'),
    ('8410', 'DELIVERED'),
    ('8305', 'DELIVERED'),
    ('8244', 'CANCELLED'),
  ])
    Order.fromJson(reviewOrder(number, state)),
];

final reviewNotifications = [
  for (final (i, kind, title, message) in [
    (
      0,
      'ORDER_STATUS',
      'سفارش #DRM-8492 در مسیر است',
      'پیک درملتون تا ۳۰ دقیقه آینده به آدرس شما می‌رسد.',
    ),
    (
      1,
      'PRESCRIPTION_STATUS',
      'نسخه RX-20419 تایید شد',
      'اقلام نسخه شما آماده سفارش‌گذاری هستند.',
    ),
    (
      2,
      'SUPPORT',
      'پاسخ جدید از پشتیبانی',
      'پاسخ به پرسش شما در گفت‌وگو موجود است.',
    ),
    (
      3,
      'GENERAL',
      'به‌روزرسانی امنیت حساب',
      'تایید ایمیل حساب کاربری شما فعال است.',
    ),
  ])
    <String, dynamic>{
      'id': '$i',
      'kind': kind,
      'title': title,
      'message': message,
      if (i == 0) 'order_id': '8492',
      if (i == 1) 'prescription_id': 'RX-20419',
      if (i == 1) 'event_status': 'PRESCRIPTION_APPROVED',
      if (i == 2) 'support_id': 'consultation',
      'created_at': '2026-12-11T09:15:00Z',
      if (i > 1) 'read_at': '2026-12-11T09:15:00Z',
    },
];

class StitchFavorites extends FavoritesController {
  StitchFavorites(this.saved);
  final Set<String> saved;

  @override
  Future<Set<String>> build() async => saved;

  @override
  Future<void> refresh() async {}
}

class StitchApi extends ApiClient {
  StitchApi({this.empty = false});
  final bool empty;

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    final dynamic payload = switch (path) {
      '/support/channels/' => {
        'accepting_messages': true,
        'phone': '+93700123456',
      },
      '/support/conversations/' => _list([
        {
          'id': 'consultation',
          'topic': 'prescription',
          'closed': false,
          'updated_at': '2026-12-11T10:45:00Z',
        },
        {
          'id': 'delivery',
          'topic': 'order',
          'closed': true,
          'updated_at': '2026-12-10T12:45:00Z',
        },
      ]),
      '/support/conversations/consultation/' => {
        'id': 'consultation',
        'topic': 'prescription',
        'closed': false,
      },
      '/support/conversations/consultation/messages/' => _list([
        {
          'id': '2',
          'body': 'سلام، می‌خواستم وضعیت سفارش و نسخهٔ همراه آن را بپرسم.',
          'from_staff': false,
          'mime': '',
          'created_at': '2026-12-11T09:07:00Z',
        },
        {
          'id': '1',
          'body':
              'سلام! موضوع پیام خود را بنویسید یا تصویر نسخه را ضمیمه کنید.',
          'from_staff': true,
          'mime': '',
          'created_at': '2026-12-11T09:05:00Z',
        },
      ]),
      '/auth/me/medical-profile/' => {
        'allergies': ['پنی‌سیلین'],
        'medical_notes': '',
        'chronic_conditions': ['آسم'],
        'blood_group': 'O+',
        'emergency_phone': '+93798841120',
      },
      '/medicines/' => _list(
        stitchProducts.take(4).map((m) => m.toJson()).toList(),
      ),
      '/notifications/' => _list(empty ? [] : reviewNotifications),
      '/orders/' => _list([], count: empty ? 0 : 5),
      '/prescriptions/' => _list(empty ? [] : reviewPrescriptions),
      '/prescriptions/20419/' => reviewPrescriptions.first,
      '/prescriptions/RX-20108/' => reviewPrescriptions[1],
      '/addresses/home/' => reviewAddresses.first.toJson(),
      '/returns/' => _list([]),
      _ => throw StateError('Unexpected fixture request $path'),
    };
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: payload as T,
    );
  }

  @override
  Future<List<int>> privateDocument(String path) async {
    if (path != '/prescriptions/20419/file/') {
      throw StateError('Unexpected private fixture path $path');
    }
    return File(
      'test/fixtures/stitch/photos/prescription-reference.webp',
    ).readAsBytesSync();
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    if (path != '/orders/quote/') {
      throw StateError('Unexpected fixture write $path');
    }
    final request = data as Map;
    final express = request['delivery_method'] == 'EXPRESS';
    final payload = {
      'address_id': request['address_id'],
      'payment_method': request['payment_method'],
      'delivery_method': request['delivery_method'],
      'payment_options': ['CASH_ON_DELIVERY', 'BANK_TRANSFER'],
      'delivery_options': ['STANDARD', 'EXPRESS'],
      'pricing_version': 'stitch-prices',
      'checkout_version': 'stitch-quote',
      'gross_subtotal': '805.00',
      'subtotal': '805.00',
      'discount_total': '0.00',
      'delivery_fee': express ? '80.00' : '50.00',
      'total': express ? '885.00' : '855.00',
      'product_count': 3,
      'pack_count': 3,
    };
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: payload as T,
    );
  }

  Map<String, dynamic> _list(List results, {int? count}) => {
    'results': results,
    'next': null,
    'count': count ?? results.length,
  };
}
