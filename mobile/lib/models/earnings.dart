import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'json.dart';

/// One student's fee for the month, as the driver sees it (`EarningLine`).
class EarningLine {
  const EarningLine({
    this.studentId,
    this.studentName,
    this.parentName,
    this.amount,
    this.status,
    this.dueDate,
  });

  factory EarningLine.fromJson(JsonMap json) => EarningLine(
    studentId: asInt(json['studentId']),
    studentName: asString(json['studentName']),
    parentName: asString(json['parentName']),
    amount: asDouble(json['amount']),
    status: parseWire(InvoiceStatus.values, json['status']),
    dueDate: asDay(json['dueDate']),
  );

  final int? studentId;
  final String? studentName;
  final String? parentName;
  final double? amount;
  final InvoiceStatus? status;
  final Day? dueDate;

  bool get isPaid => status == InvoiceStatus.paid;

  bool get isOverdue => status == InvoiceStatus.overdue;

  JsonMap toJson() => withoutNulls({
    'studentId': studentId,
    'studentName': studentName,
    'parentName': parentName,
    'amount': amount,
    'status': status?.wire,
    'dueDate': dueDate?.toIso(),
  });
}

/// Money NovaSys sends to the driver for one month (`PayoutDto`).
class Payout {
  const Payout({
    this.id,
    this.driverId,
    this.driverName,
    this.payoutMonth,
    this.grossAmount,
    this.commission,
    this.netAmount,
    this.status,
    this.reference,
    this.paidAt,
    this.bankName,
    this.bankAccountNo,
  });

  factory Payout.fromJson(JsonMap json) => Payout(
    id: asInt(json['id']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    payoutMonth: asString(json['payoutMonth']),
    grossAmount: asDouble(json['grossAmount']),
    commission: asDouble(json['commission']),
    netAmount: asDouble(json['netAmount']),
    status: parseWire(PayoutStatus.values, json['status']),
    reference: asString(json['reference']),
    paidAt: asInstant(json['paidAt']),
    bankName: asString(json['bankName']),
    bankAccountNo: asString(json['bankAccountNo']),
  );

  final int? id;
  final int? driverId;
  final String? driverName;

  /// The month the money was collected for, `YYYY-MM`.
  final String? payoutMonth;
  final double? grossAmount;
  final double? commission;
  final double? netAmount;
  final PayoutStatus? status;
  final String? reference;
  final DateTime? paidAt;
  final String? bankName;

  /// Masked by the server: only the last digits are readable.
  final String? bankAccountNo;

  bool get isPaid => status == PayoutStatus.paid;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'driverId': driverId,
    'driverName': driverName,
    'payoutMonth': payoutMonth,
    'grossAmount': grossAmount,
    'commission': commission,
    'netAmount': netAmount,
    'status': status?.wire,
    'reference': reference,
    'paidAt': paidAt?.toIso8601String(),
    'bankName': bankName,
    'bankAccountNo': bankAccountNo,
  });
}

/// The driver's Payments tab for one month (`EarningsDto`).
class Earnings {
  const Earnings({
    this.month,
    this.lines = const [],
    this.paidCount = 0,
    this.dueCount = 0,
    this.overdueCount = 0,
    this.collected,
    this.outstanding,
    this.commissionRate,
    this.commission,
    this.netPayout,
    this.payouts = const [],
  });

  factory Earnings.fromJson(JsonMap json) => Earnings(
    month: asString(json['month']),
    lines: asList(json['lines'], EarningLine.fromJson),
    paidCount: asInt(json['paidCount']) ?? 0,
    dueCount: asInt(json['dueCount']) ?? 0,
    overdueCount: asInt(json['overdueCount']) ?? 0,
    collected: asDouble(json['collected']),
    outstanding: asDouble(json['outstanding']),
    commissionRate: asDouble(json['commissionRate']),
    commission: asDouble(json['commission']),
    netPayout: asDouble(json['netPayout']),
    payouts: asList(json['payouts'], Payout.fromJson),
  );

  /// `YYYY-MM`.
  final String? month;
  final List<EarningLine> lines;
  final int paidCount;
  final int dueCount;
  final int overdueCount;

  /// What parents have paid for this month so far.
  final double? collected;

  /// What parents still owe for this month.
  final double? outstanding;

  /// The share NovaSys keeps, for example 0.05 for 5 %.
  final double? commissionRate;
  final double? commission;

  /// [collected] minus [commission].
  final double? netPayout;

  /// Every payout of the driver, newest first (not only this month's).
  final List<Payout> payouts;

  /// How many fees are not paid yet, due or overdue.
  int get unpaidCount => dueCount + overdueCount;

  /// The payout for [month], when NovaSys has already created it.
  Payout? get payoutOfMonth {
    for (final payout in payouts) {
      if (payout.payoutMonth == month) return payout;
    }
    return null;
  }

  JsonMap toJson() => withoutNulls({
    'month': month,
    'lines': [for (final line in lines) line.toJson()],
    'paidCount': paidCount,
    'dueCount': dueCount,
    'overdueCount': overdueCount,
    'collected': collected,
    'outstanding': outstanding,
    'commissionRate': commissionRate,
    'commission': commission,
    'netPayout': netPayout,
    'payouts': [for (final payout in payouts) payout.toJson()],
  });
}
