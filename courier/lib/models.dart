import 'dart:math';

typedef Json = Map<String, dynamic>;

enum Fault {
  login,
  denied,
  offline,
  rejected,
  expired,
  unavailable,
  permissions,
  disabled,
  notification,
  retry,
  missing,
  conflict,
}

String digits(String input) => input
    .replaceAllMapped(RegExp('[۰-۹٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) & 15}')
    .replaceAll('٫', '.');

/// AFN is transported as a fixed point string. Never round a cash discrepancy.
int? cents(String? raw) {
  final s = digits(raw?.trim() ?? '');
  if (!RegExp(r'^-?\d{1,14}(?:\.\d{1,2})?$').hasMatch(s)) return null;
  final n = s.replaceFirst('-', '').split('.');
  return (int.parse(n.first) * 100 +
          (n.length > 1 ? int.parse(n.last.padRight(2, '0')) : 0)) *
      (s.startsWith('-') ? -1 : 1);
}

String decimal(int n) =>
    '${n < 0 ? '-' : ''}${n.abs() ~/ 100}.${(n.abs() % 100).toString().padLeft(2, '0')}';
String money(int n) => '${decimal(n).replaceFirst(RegExp(r'\.00$'), '')} AFN';
int requiredMoney(dynamic n) =>
    cents(n?.toString()) ?? (throw Fault.unavailable);

String uuid(dynamic value) {
  if (value is! String ||
      !RegExp(
        r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
      ).hasMatch(value)) {
    throw Fault.denied;
  }
  return value;
}

class Person {
  const Person(this.id, this.name, this.branch, this.office, this.available);
  final String id, name, branch, office;
  final bool available;
}

class Destination {
  Destination(Json d)
    : name = d['recipient_name']?.toString() ?? '',
      phone = d['recipient_phone']?.toString() ?? '',
      address = [
        for (final k in ['province', 'city', 'district', 'street_address'])
          if ((d[k] ?? '').toString().trim().isNotEmpty) d[k],
      ].join(', '),
      landmark = d['landmark']?.toString() ?? '',
      instructions = d['delivery_instructions']?.toString() ?? '',
      lat = double.tryParse(d['latitude'].toString()),
      lon = double.tryParse(d['longitude'].toString());
  final String name, phone, address, landmark, instructions;
  final double? lat, lon;
  bool get located =>
      lat != null && lon != null && lat!.abs() <= 90 && lon!.abs() <= 180;
  Uri? get geo => located ? Uri.parse('geo:$lat,$lon?q=$lat,$lon') : null;
  Uri? get dial {
    final number = digits(phone).replaceAll(RegExp(r'[\s()\-]'), '');
    return RegExp(r'^\+?[0-9]{7,15}$').hasMatch(number)
        ? Uri(scheme: 'tel', path: number)
        : null;
  }
}

enum Move {
  accept('ACCEPT'),
  decline('DECLINE'),
  pickup('PICKUP'),
  start('START'),
  deliver('DELIVER'),
  fail('FAIL'),
  refuse('REFUSE'),
  handCash('HANDOVER_CASH');

  const Move(this.wire);
  final String wire;
  bool get terminal => this == deliver || this == fail || this == refuse;
}

class Job {
  Job.from(Json r, Person actor)
    : id = uuid(r['id']),
      number = r['order_number'] as String,
      state = r['state'] as String,
      accepted = r['accepted_at'] != null,
      started = r['started_at'] != null,
      updated = DateTime.parse(
        r['updated_at'] as String,
      ).toUtc().add(const Duration(hours: 4, minutes: 30)),
      method = r['payment_method'] as String,
      payment = r['payment_status'] as String,
      handover = r['handover_status'] as String,
      expected = requiredMoney(r['expected']),
      fee = requiredMoney(r['delivery_fee']),
      collected = requiredMoney(r['collected']),
      outstanding = requiredMoney(r['outstanding']),
      remitted = r['remitted'] == null ? null : requiredMoney(r['remitted']),
      destination = {'ASSIGNED', 'IN_TRANSIT'}.contains(r['state'])
          ? Destination(r['destination'] as Json)
          : null {
    if (r['courier_id'] != actor.id || r['branch_id'] != actor.branch) {
      throw Fault.denied;
    }
  }
  final String id, number, state, method, payment, handover;
  final int expected, fee, collected, outstanding;
  final int? remitted;
  final bool accepted, started;
  final Destination? destination;
  final DateTime updated;
  bool get transit => state == 'IN_TRANSIT';
  bool get tracking => transit && started;
  bool get active => state == 'ASSIGNED' || transit;
  bool get returning => state == 'FAILED' || state == 'REFUSED';
  bool get cod => method == 'CASH_ON_DELIVERY';
  bool get cleared => payment == 'PAID';
  bool get requiresCash =>
      cod && expected > 0 && !cleared && payment == 'UNPAID';
  bool get canSubmit =>
      cod &&
      state == 'DELIVERED' &&
      collected > 0 &&
      collected == expected &&
      cleared &&
      remitted == null &&
      const {'NONE', 'REJECTED'}.contains(handover);
  Move? get next {
    if (!active ||
        !(requiresCash ||
            cleared ||
            cod && expected == 0 && payment == 'UNPAID')) {
      return null;
    }
    if (!transit) return accepted ? Move.pickup : Move.accept;
    return started ? Move.deliver : Move.start;
  }
}

class Finance {
  Finance.from(Json d)
    : collected = requiredMoney(d['collected_today']),
      count = d['completed_today'] as int,
      remitted = requiredMoney(d['remitted_today']),
      held = requiredMoney(d['held']),
      outstanding = requiredMoney(d['outstanding']);
  final int collected, count, remitted, held, outstanding;
}

DateTime kabul(DateTime date) =>
    date.toUtc().add(const Duration(hours: 4, minutes: 30));
String dayOf(DateTime date) => date.toIso8601String().substring(0, 10);

class Transaction {
  Transaction.from(Json d)
    : number = d['order_number'] as String,
      action = d['action'] as String,
      amount = d['amount'] == null ? null : requiredMoney(d['amount']),
      date = kabul(DateTime.parse(d['created_at'] as String));
  final String number, action;
  final int? amount;
  final DateTime date;
}

class Board {
  const Board(this.courier, this.jobs, this.finance);
  final Person courier;
  final List<Job> jobs;
  final Finance finance;
  Job? find(String? id) => jobs.where((e) => e.id == id).firstOrNull;
}

class Attempt {
  Attempt(this.job, this.move, {this.amount, String reason = ''})
    : reason = reason.trim(),
      reference = _reference() {
    if (job.next != move &&
        !(move == Move.decline && job.state == 'ASSIGNED' && !job.accepted) &&
        !(job.transit && (move == Move.fail || move == Move.refuse)) &&
        !(job.canSubmit && move == Move.handCash)) {
      throw Fault.conflict;
    }
    if ((move == Move.fail || move == Move.refuse || move == Move.decline) &&
        this.reason.isEmpty) {
      throw Fault.missing;
    }
    if (this.reason.length > 240) throw Fault.missing;
    if (move == Move.deliver || move == Move.handCash) {
      if (amount == null || amount! < 0 || amount! > 99999999999999) {
        throw Fault.missing;
      }
      if (move == Move.deliver && !job.requiresCash && amount != 0) {
        throw Fault.conflict;
      }
      if (move == Move.handCash && amount != job.collected) {
        throw Fault.conflict;
      }
      if (move == Move.deliver &&
          job.requiresCash &&
          amount != job.expected &&
          this.reason.isEmpty) {
        throw Fault.missing;
      }
    } else if (amount != null) {
      throw Fault.conflict;
    }
  }
  Attempt._restored(Attempt valid, this.reference)
    : job = valid.job,
      move = valid.move,
      reason = valid.reason,
      amount = valid.amount;

  /// Never persist a destination, phone number, customer name or session.
  /// Compare the server revision after fresh MFA before offering a retry.
  Json get recovery => {
    ...body,
    'id': job.id,
    'state': job.state,
    'accepted': job.accepted,
    'started': job.started,
    'handover': job.handover,
    'payment': job.payment,
    'expected': job.expected,
    'collected': job.collected,
    'updated': job.updated.toIso8601String(),
  };

  static Attempt? recover(Board board, Json saved) {
    final j = board.find(saved['id'] as String?);
    if (j == null ||
        j.state != saved['state'] ||
        j.accepted != saved['accepted'] ||
        j.started != saved['started'] ||
        j.handover != saved['handover'] ||
        j.payment != saved['payment'] ||
        j.expected != saved['expected'] ||
        j.collected != saved['collected'] ||
        j.updated.toIso8601String() != saved['updated']) {
      return null;
    }
    final ref = saved['reference'];
    if (ref is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(ref)) {
      throw Fault.conflict;
    }
    final valid = Attempt(
      j,
      Move.values.singleWhere((m) => m.wire == saved['action']),
      amount: saved['amount'] == null ? null : requiredMoney(saved['amount']),
      reason: saved['reason'] as String? ?? '',
    );
    return Attempt._restored(valid, ref);
  }

  final Job job;
  final Move move;
  final int? amount;
  final String reason, reference;
  Json get body => {
    'action': move.wire,
    'reference': reference,
    if (amount != null) 'amount': decimal(amount!),
    if (reason.isNotEmpty) 'reason': reason,
  };
  static String _reference() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
