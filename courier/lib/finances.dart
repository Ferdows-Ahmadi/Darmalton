import 'package:flutter/material.dart';
import 'controller.dart';
import 'delivery.dart';
import 'kit.dart';
import 'models.dart';

List<Widget> financeWidgets(BuildContext context, Dispatch c) {
  final ui = CourierStyle.of(context);
  final l = c.lang, b = c.board!, f = b.finance;
  final cash = b.jobs.where(
    (j) => j.cod && j.state == 'DELIVERED' && j.remitted == null,
  );
  return [
    ui.panel([
      ui.note(Icons.account_balance_wallet_outlined, l.held, color: ui.canvas),
      gap,
      Text(
        money(f.held),
        style: ui.bold.copyWith(color: ui.canvas, fontSize: 31),
        textDirection: TextDirection.ltr,
      ),
      const Divider(color: Color(0x55ffffff)),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 10,
        children: [
          Text(
            l.t('Awaiting settlement', 'در انتظار تصفیه', 'تصفیې ته منتظر'),
            style: TextStyle(color: ui.canvas),
          ),
          Text(
            money(f.outstanding),
            textDirection: TextDirection.ltr,
            style: tnum.copyWith(color: ui.canvas),
          ),
        ],
      ),
    ], color: ui.action),
    gap,
    ui.panel([
      Text(l.today, style: ui.bold),
      gap,
      ui.stat(l.t('Completed', 'تکمیل شده', 'بشپړې شوې'), '${f.count}'),
      ui.stat(l.received, money(f.collected)),
      ui.stat(
        l.t('Confirmed by admin', 'تأیید شده توسط اداره', 'ادارې تایید کړې'),
        money(f.remitted),
      ),
    ]),
    space,
    if (cash.isNotEmpty) ...[
      Text(l.t('Cash handovers', 'تسلیمی پول', 'د پیسو سپارل'), style: ui.bold),
      gap,
      for (final j in cash) ...[
        ui.panel([
          ui.stat(j.number, money(j.collected), strong: true),
          if (j.handover != 'NONE')
            ui.note(
              Icons.receipt_long_outlined,
              l.status(j.handover),
              color: ui.action,
            ),
          if (j.outstanding != 0) ui.stat(l.outstanding, money(j.outstanding)),
          if (j.canSubmit) ...[
            gap,
            FilledButton.icon(
              onPressed: c.blocked
                  ? null
                  : () => confirm(context, c, j, Move.handCash),
              icon: const Icon(Icons.outbox_outlined, size: 20),
              label: Text(l.move(Move.handCash)),
            ),
          ],
        ], tap: () => c.open(j)),
        gap,
      ],
    ],
    ui.headed(
      l.t('Transactions', 'تراکنش‌ها', 'راکړه ورکړه'),
      action: TextButton.icon(
        onPressed: c.blocked ? null : () => c.showHistory(),
        icon: const Icon(Icons.history_rounded),
        label: Text(l.history),
      ),
    ),
    ui.panel([
      Row(
        children: [
          IconButton(
            tooltip: l.t('Earlier', 'روز پیش', 'تېره ورځ'),
            onPressed: c.blocked ? null : () => c.daily(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              c.ledgerDate,
              style: tnum.copyWith(fontSize: 15),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            tooltip: l.t('Later', 'روز بعد', 'بله ورځ'),
            onPressed: c.blocked || c.isToday ? null : () => c.daily(1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      if (!c.busy && !c.ledgerReady)
        ui.note(
          Icons.sync_problem_outlined,
          l.t(
            'Transactions unavailable for this day. Refresh to try again.',
            'تراکنش‌های این روز در دسترس نیست. صفحه را دوباره تازه کنید.',
            'د دې ورځې د راکړې ورکړې معلومات نه پرانیستل کېږي. پاڼه بیا تازه کړئ.',
          ),
        )
      else if (c.ledgerReady && c.transactions.isEmpty && !c.busy)
        Text(
          l.t(
            'No transactions for this day',
            'برای این روز تراکنشی نیست',
            'په دې ورځ راکړه ورکړه نشته',
          ),
          style: ui.mutedType,
          textAlign: TextAlign.center,
        ),
      if (c.ledgerReady)
        for (final entry in c.transactions) ...[
          const Divider(),
          ui.stat(
            entry.number,
            entry.amount == null ? '' : money(entry.amount!),
          ),
          ui.stat(switch (entry.action) {
            'SETTLE' => l.status('CONFIRMED'),
            'HANDOVER_CASH' => l.status('PENDING'),
            'REJECT_HANDOVER' => l.status('REJECTED'),
            'ADJUST' => l.t('Adjustment', 'اصلاح', 'سمون'),
            'DELIVER' => l.status('DELIVERED'),
            _ => l.t(
              'Unrecognized transaction',
              'تراکنش ناشناخته',
              'ناپېژندل شوې راکړه ورکړه',
            ),
          }, timeOf(entry.date)),
        ],
    ]),
  ];
}

List<Widget> historyWidgets(BuildContext context, Dispatch c) {
  final ui = CourierStyle.of(context);
  final l = c.lang;
  return [
    ui.note(
      Icons.history_rounded,
      l.t(
        'Delivery records · last updated in Kabul time',
        'سوابق تحویلی · آخرین تغییر به وقت کابل',
        'د سپارلو مخینه · وروستی بدلون د کابل پر وخت',
      ),
    ),
    gap,
    if (!c.busy && c.fault == null && c.archive.isEmpty)
      ui.empty(l.noJobs, Icons.history_rounded),
    for (final j in c.archive) ...[
      ui.panel([
        ui.orderHeader(l, j),
        gap,
        Text(
          '${dayOf(j.updated)}  ·  ${timeOf(j.updated)}',
          style: ui.mutedType,
          textDirection: TextDirection.ltr,
        ),
        ui.stat(paymentName(l, j), l.status(j.payment)),
        if (j.cod) ui.stat(l.received, money(j.collected)),
        if (j.handover != 'NONE')
          ui.stat(
            l.t('Cash handover', 'تسلیمی پول', 'د پیسو سپارل'),
            l.status(j.handover),
          ),
      ], tap: () => c.open(j)),
      gap,
    ],
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: l.t('Previous page', 'صفحهٔ پیشین', 'مخکینۍ پاڼه'),
          onPressed: c.page == 1 || c.blocked
              ? null
              : () => c.showHistory(c.page - 1),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        Text('${c.page}'),
        IconButton(
          tooltip: l.t('Next page', 'صفحهٔ بعدی', 'راتلونکې پاڼه'),
          onPressed: c.hasMore && !c.blocked
              ? () => c.showHistory(c.page + 1)
              : null,
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ],
    ),
  ];
}
