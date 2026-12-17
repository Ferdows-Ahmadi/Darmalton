import 'package:flutter/material.dart';
import 'controller.dart';
import 'kit.dart';
import 'models.dart';
import 'strings.dart';

List<Widget> assignments(BuildContext context, Dispatch c) {
  final ui = CourierStyle.of(context);
  final board = c.board!, l = c.lang;
  final active = board.jobs.where((j) => j.active).toList()
    ..sort((a, b) => (b.transit ? 1 : 0).compareTo(a.transit ? 1 : 0));
  final returns = board.jobs.where((j) => j.returning);
  return [
    ui.panel([
      ui.note(
        Icons.storefront_outlined,
        board.courier.office,
        color: ui.canvas,
      ),
      space,
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.t('Active', 'فعال', 'فعالې'),
                  style: TextStyle(color: ui.canvas),
                ),
                Text(
                  '${active.length}',
                  style: ui.bold.copyWith(color: ui.canvas, fontSize: 34),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.t('Done today', 'تحویل امروز', 'نن سپارل شوې'),
                  style: TextStyle(color: ui.canvas),
                ),
                Text(
                  '${board.finance.count}',
                  style: ui.bold.copyWith(color: ui.canvas, fontSize: 34),
                ),
              ],
            ),
          ),
          Icon(Icons.route_rounded, size: 54, color: ui.canvas),
        ],
      ),
    ], color: ui.action),
    gap,
    ui.headed(
      l.t('My route', 'مسیر من', 'زما لار'),
      action: TextButton.icon(
        onPressed: c.blocked ? null : () => c.showHistory(),
        icon: const Icon(Icons.history_rounded, size: 20),
        label: Text(l.history),
      ),
    ),
    if (active.isEmpty) ui.empty(l.noJobs, Icons.inventory_2_outlined),
    for (final j in active) ...[
      ui.panel([
        ui.orderHeader(l, j),
        gap,
        if (j.destination!.name.isNotEmpty)
          Text(j.destination!.name, style: ui.type),
        ui.note(Icons.location_on_outlined, j.destination!.address),
        const Divider(),
        Row(
          children: [
            Expanded(
              child: Text(
                j.next == null
                    ? l.status(j.payment)
                    : j.requiresCash
                    ? money(j.expected)
                    : l.noCash,
                textDirection: j.requiresCash ? TextDirection.ltr : null,
                style: ui.bold.copyWith(color: ui.action, fontSize: 16),
              ),
            ),
            Icon(Icons.arrow_forward_rounded, color: ui.action),
          ],
        ),
        if (j.tracking) ...[
          gap,
          ui.note(
            Icons.gps_fixed_rounded,
            l.status(c.trackingState(j)),
            color: c.trackingState(j) == 'live' ? ui.success : ui.action,
          ),
        ],
      ], tap: () => c.open(j)),
      gap,
    ],
    if (returns.isNotEmpty) ...[
      space,
      Text(l.t('Returns', 'برگشتی‌ها', 'بېرته ستنېدنې'), style: ui.bold),
      gap,
      ui.note(Icons.assignment_return_outlined, l.returnTip, color: ui.action),
      gap,
      for (final j in returns) ...[
        ui.panel([ui.orderHeader(l, j)], tap: () => c.open(j)),
        gap,
      ],
    ],
  ];
}

Widget address(BuildContext context, Dispatch c, Job j, {bool map = false}) {
  final ui = CourierStyle.of(context);
  final l = c.lang, d = j.destination!;
  return ui.panel([
    ui.note(
      Icons.place_outlined,
      l.t('Destination', 'مقصد', 'منزل'),
      color: ui.action,
    ),
    gap,
    if (d.name.isNotEmpty) Text(d.name, style: ui.bold),
    if (d.phone.isNotEmpty)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          d.phone,
          textDirection: TextDirection.ltr,
          style: ui.mutedType,
        ),
      ),
    gap,
    Text(d.address, style: ui.type),
    if (d.landmark.isNotEmpty) ...[
      gap,
      ui.note(Icons.flag_outlined, d.landmark),
    ],
    if (d.instructions.isNotEmpty) ...[
      gap,
      ui.note(Icons.chat_bubble_outline_rounded, d.instructions),
    ],
    gap,
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (d.dial != null)
          OutlinedButton.icon(
            onPressed: () => external(c, d.dial!),
            icon: const Icon(Icons.phone_outlined, size: 19),
            label: Text(l.t('Call', 'تماس', 'زنګ')),
          ),
        if (!map && d.located)
          OutlinedButton.icon(
            onPressed: () => c.tab(1, address: j.id),
            icon: const Icon(Icons.map_outlined, size: 19),
            label: Text(l.map),
          ),
        if (map && d.geo != null)
          OutlinedButton.icon(
            onPressed: () => external(c, d.geo!),
            icon: const Icon(Icons.near_me_outlined, size: 19),
            label: Text(l.t('Navigate', 'مسیریابی', 'لارښوونه')),
          ),
      ],
    ),
  ]);
}

List<Widget> detailWidgets(BuildContext context, Dispatch c, Job j) {
  final ui = CourierStyle.of(context);
  final l = c.lang, next = j.next;
  final last = c.gps['id'] == j.id ? c.gps['last'] as int? : null;
  final state = c.trackingState(j);
  final accuracy = c.gps['accuracy'] as num?;
  final active = j.active;
  final collect = j.requiresCash;
  return [
    if (j.returning) ...[
      ui.panel([
        ui.orderHeader(l, j),
        gap,
        ui.note(
          Icons.assignment_return_outlined,
          l.returnTip,
          color: ui.action,
        ),
      ], color: ui.soft),
      gap,
    ],
    if (j.destination != null) ...[address(context, c, j), gap],
    ui.panel([
      ui.headed(
        l.payment,
        action: ui.chip(l.status(j.payment), good: j.cleared),
      ),
      gap,
      Text(paymentName(l, j), style: ui.type),
      ui.stat(
        l.t('Delivery fee', 'هزینه تحویل', 'د سپارلو لګښت'),
        money(j.fee),
      ),
      if (j.cod)
        ui.stat(
          l.t('Expected cash', 'مبلغ تعیین‌شده', 'ټاکل شوې نغدې'),
          money(j.expected),
        ),
      if (!active || j.cod) ui.stat(l.received, money(j.collected)),
      if (j.cod && j.state == 'DELIVERED')
        ui.stat(
          l.outstanding,
          money(j.outstanding),
          strong: j.outstanding != 0,
        ),
      if (j.remitted != null)
        ui.stat(l.t('Remitted', 'تسلیم شده', 'سپارل شوې'), money(j.remitted!)),
      if (j.handover != 'NONE')
        ui.stat(
          l.t('Cash handover', 'تسلیمی پول', 'د پیسو سپارل'),
          l.status(j.handover),
        ),
      if (active) ...[
        const Divider(),
        if (next == null)
          ui.note(
            Icons.warning_amber_rounded,
            l.t(
              'Wait for payment review. Contact dispatch.',
              'منتظر تأیید پرداخت باشید. با مسئول توزیع تماس بگیرید.',
              'د تادیې تایید ته انتظار وکړئ. د وېش له مسوول سره اړیکه ونیسئ.',
            ),
            color: ui.action,
          )
        else if (collect)
          ui.stat(l.due, money(j.expected), strong: true)
        else
          ui.note(Icons.verified_rounded, l.noCash, color: ui.success),
      ],
    ]),
    gap,
    if (next == Move.start) ...[
      ui.note(Icons.location_on_outlined, l.gpsHint),
      gap,
    ],
    if (j.tracking) ...[
      ui.panel([
        ui.note(
          Icons.my_location,
          l.status(state),
          color: state == 'live' ? ui.success : ui.action,
        ),
        if (last != null && last > 0)
          ui.stat(
            l.t(
              'Last fix · Kabul',
              'آخرین موقعیت · کابل',
              'وروستی موقعیت · کابل',
            ),
            timeOf(kabul(DateTime.fromMillisecondsSinceEpoch(last))),
          ),
        if (accuracy != null)
          ui.stat(l.t('Accuracy', 'دقت', 'دقت'), '±${accuracy.ceil()} m'),
        if (state == 'stopped' || state == 'disabled') ...[
          gap,
          OutlinedButton(
            onPressed: c.blocked ? null : () => c.share(j),
            child: Text(l.startGps),
          ),
        ],
      ]),
      gap,
    ],
    if (next != null)
      FilledButton(
        onPressed: c.blocked
            ? null
            : () => next == Move.accept
                  ? c.submit(Attempt(j, next))
                  : confirm(context, c, j, next),
        child: Text(l.move(next)),
      ),
    if (next == Move.accept)
      OutlinedButton(
        onPressed: c.blocked
            ? null
            : () => confirm(context, c, j, Move.decline),
        child: Text(l.move(Move.decline)),
      ),
    if (j.transit) ...[
      gap,
      Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.spaceAround,
        children: [
          for (final m in [Move.fail, Move.refuse])
            TextButton(
              onPressed: c.blocked ? null : () => confirm(context, c, j, m),
              child: Text(l.move(m)),
            ),
        ],
      ),
    ],
    if (j.canSubmit)
      FilledButton(
        onPressed: c.blocked
            ? null
            : () => confirm(context, c, j, Move.handCash),
        child: Text(l.move(Move.handCash)),
      ),
    if (j.state == 'DELIVERED' && j.outstanding != 0)
      ui.note(
        Icons.warning_amber_rounded,
        l.t(
          'Ask administration to review this difference before handover.',
          'پیش از تسلیمی از اداره بخواهید تفاوت را بررسی کند.',
          'د سپارلو وړاندې له ادارې د توپیر د کتنې غوښتنه وکړئ.',
        ),
        color: ui.action,
      ),
  ];
}

Future<void> confirm(
  BuildContext context,
  Dispatch c,
  Job job,
  Move move,
) async {
  final attempt = await showDialog<Attempt>(
    context: context,
    builder: (_) => Confirmation(c, job, move),
  );
  if (attempt != null && c.board != null) await c.submit(attempt);
}

class Confirmation extends StatefulWidget {
  const Confirmation(this.c, this.job, this.move, {super.key});
  final Dispatch c;
  final Job job;
  final Move move;
  @override
  State<Confirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<Confirmation> {
  late final TextEditingController amount = TextEditingController(
    text: decimal(widget.job.requiresCash ? widget.job.expected : 0),
  );
  final reason = TextEditingController();
  bool handover = false;
  Fault? issue;
  @override
  void dispose() {
    reason.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = CourierStyle.of(context);
    final c = widget.c, j = widget.job, m = widget.move, l = c.lang;
    final collect = m == Move.deliver && j.requiresCash;
    final failure = m == Move.fail || m == Move.refuse;
    final difference = collect && cents(amount.text) != j.expected;
    return ListenableBuilder(
      listenable: c,
      builder: (context, child) {
        final actual = c.board?.find(j.id);
        if (actual == null ||
            actual.phase != j.phase ||
            actual.payment != j.payment ||
            actual.collected != j.collected ||
            actual.handover != j.handover ||
            actual.expected != j.expected) {
          return AlertDialog(
            content: Text(l.error(Fault.conflict)),
            actions: [CloseButton(onPressed: () => Navigator.pop(context))],
          );
        }
        return AlertDialog(
          scrollable: true,
          backgroundColor: ui.canvas,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 22,
          ),
          title: Text(l.move(m), style: ui.bold.copyWith(fontSize: 21)),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                j.number,
                style: ui.mutedType,
                textDirection: TextDirection.ltr,
              ),
              if (m == Move.pickup) ...[
                gap,
                ui.note(
                  Icons.inventory_2_outlined,
                  l.t(
                    'Confirm you collected the sealed package for this order.',
                    'دریافت بسته مهرشده این سفارش را تأیید کنید.',
                    'د دې فرمایش د تړلې بستې ترلاسه کول تایید کړئ.',
                  ),
                ),
              ],
              if (m == Move.start) ...[
                gap,
                ui.note(Icons.my_location, l.gpsHint),
              ],
              if (m == Move.deliver) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: handover,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    l.t(
                      'I handed over the package',
                      'بسته را تحویل دادم',
                      'بسته مې وسپارله',
                    ),
                  ),
                  onChanged: (v) => setState(() => handover = v == true),
                ),
                if (!collect)
                  ui.note(Icons.verified_rounded, l.noCash, color: ui.success),
              ],
              if (collect) ...[
                ui.stat(l.due, money(j.expected)),
                gap,
                TextField(
                  controller: amount,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {
                    issue = null;
                  }),
                  decoration: InputDecoration(
                    labelText: l.received,
                    suffixText: 'AFN',
                  ),
                ),
                if (difference && cents(amount.text) != null)
                  ui.stat(
                    l.outstanding,
                    money(j.expected - cents(amount.text)!),
                  ),
              ],
              if (m == Move.handCash) ...[
                ui.stat(l.held, money(j.collected), strong: true),
                gap,
                ui.note(
                  Icons.admin_panel_settings_outlined,
                  l.t(
                    'Administration must confirm receipt separately.',
                    'اداره باید دریافت پول را جداگانه تأیید کند.',
                    'اداره باید د پیسو ترلاسه کول په جلا ډول تایید کړي.',
                  ),
                ),
              ],
              if (failure) ...[
                gap,
                ui.note(Icons.assignment_return_outlined, l.returnTip),
              ],
              if (m == Move.decline)
                ui.note(
                  Icons.local_shipping_outlined,
                  l.t(
                    'Dispatch can assign another courier. The customer order stays open.',
                    'مسؤول توزیع می‌تواند پیک دیگری تعیین کند. سفارش مشتری باز می‌ماند.',
                    'د وېش مسؤول بل رسوونکی ټاکلی شي. د پېرودونکي فرمایش پرانیستی پاتې کېږي.',
                  ),
                ),
              if (failure || difference || m == Move.decline) ...[
                gap,
                TextField(
                  controller: reason,
                  onChanged: (_) => setState(() {
                    issue = null;
                  }),
                  maxLength: 240,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: l.reason),
                ),
              ],
              if (issue != null) ...[
                gap,
                ui.note(Icons.info_outline, l.error(issue!), color: ui.action),
              ],
              space,
              FilledButton(
                onPressed: c.blocked || m == Move.deliver && !handover
                    ? null
                    : () {
                        try {
                          final a = Attempt(
                            j,
                            m,
                            amount: m == Move.handCash
                                ? j.collected
                                : m == Move.deliver
                                ? (collect ? cents(amount.text) : 0)
                                : null,
                            reason: failure || difference || m == Move.decline
                                ? reason.text
                                : '',
                          );
                          Navigator.pop(context, a);
                        } on Fault catch (e) {
                          setState(() => issue = e);
                        }
                      },
                child: Text(l.t('Confirm', 'تأیید', 'تایید')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.t('Cancel', 'انصراف', 'لغوه کول')),
              ),
            ],
          ),
        );
      },
    );
  }
}
