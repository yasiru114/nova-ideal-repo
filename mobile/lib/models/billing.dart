import '../core/formatters/colombo_time.dart';
import 'enums.dart';
import 'json.dart';

/// One child's share of an invoice (`InvoiceLineDto`).
class InvoiceLine {
  const InvoiceLine({
    this.studentId,
    this.studentName,
    this.driverId,
    this.driverName,
    this.description,
    this.amount,
  });

  factory InvoiceLine.fromJson(JsonMap json) => InvoiceLine(
    studentId: asInt(json['studentId']),
    studentName: asString(json['studentName']),
    driverId: asInt(json['driverId']),
    driverName: asString(json['driverName']),
    description: asString(json['description']),
    amount: asDouble(json['amount']),
  );

  final int? studentId;
  final String? studentName;
  final int? driverId;
  final String? driverName;
  final String? description;
  final double? amount;

  JsonMap toJson() => withoutNulls({
    'studentId': studentId,
    'studentName': studentName,
    'driverId': driverId,
    'driverName': driverName,
    'description': description,
    'amount': amount,
  });
}

/// A monthly transport bill (`InvoiceDto`).
class Invoice {
  const Invoice({
    required this.id,
    this.invoiceNo,
    this.billingMonth,
    this.amount,
    this.dueDate,
    this.status,
    this.paidAt,
    this.lastReminderOn,
    this.parentId,
    this.parentName,
    this.parentPhone,
    this.lines = const [],
  });

  factory Invoice.fromJson(JsonMap json) => Invoice(
    id: asInt(json['id']) ?? 0,
    invoiceNo: asString(json['invoiceNo']),
    billingMonth: asString(json['billingMonth']),
    amount: asDouble(json['amount']),
    dueDate: asDay(json['dueDate']),
    status: parseWire(InvoiceStatus.values, json['status']),
    paidAt: asInstant(json['paidAt']),
    lastReminderOn: asDay(json['lastReminderOn']),
    parentId: asInt(json['parentId']),
    parentName: asString(json['parentName']),
    parentPhone: asString(json['parentPhone']),
    lines: asList(json['lines'], InvoiceLine.fromJson),
  );

  final int id;
  final String? invoiceNo;

  /// `YYYY-MM`.
  final String? billingMonth;
  final double? amount;
  final Day? dueDate;
  final InvoiceStatus? status;
  final DateTime? paidAt;

  /// The day the server last sent a payment reminder for this invoice.
  final Day? lastReminderOn;

  /// Who the invoice is for: the signed-in parent's own account.
  final int? parentId;
  final String? parentName;
  final String? parentPhone;
  final List<InvoiceLine> lines;

  /// Unpaid or overdue: the parent can still pay it.
  bool get isPayable =>
      status == InvoiceStatus.unpaid || status == InvoiceStatus.overdue;

  bool get isOverdue => status == InvoiceStatus.overdue;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'invoiceNo': invoiceNo,
    'billingMonth': billingMonth,
    'amount': amount,
    'dueDate': dueDate?.toIso(),
    'status': status?.wire,
    'paidAt': paidAt?.toIso8601String(),
    'lastReminderOn': lastReminderOn?.toIso(),
    'parentId': parentId,
    'parentName': parentName,
    'parentPhone': parentPhone,
    'lines': [for (final line in lines) line.toJson()],
  });
}

/// One payment attempt (`PaymentDto`). A declined payment is a normal
/// reply with status FAILED, not an HTTP error.
class Payment {
  const Payment({
    required this.id,
    this.invoiceId,
    this.invoiceNo,
    this.billingMonth,
    this.amount,
    this.method,
    this.methodDetail,
    this.status,
    this.receiptNo,
    this.failureReason,
    this.createdAt,
    this.parentName,
  });

  factory Payment.fromJson(JsonMap json) => Payment(
    id: asInt(json['id']) ?? 0,
    invoiceId: asInt(json['invoiceId']),
    invoiceNo: asString(json['invoiceNo']),
    billingMonth: asString(json['billingMonth']),
    amount: asDouble(json['amount']),
    method: parseWire(PaymentMethod.values, json['method']),
    methodDetail: asString(json['methodDetail']),
    status: parseWire(PaymentStatus.values, json['status']),
    receiptNo: asString(json['receiptNo']),
    failureReason: asString(json['failureReason']),
    createdAt: asInstant(json['createdAt']),
    parentName: asString(json['parentName']),
  );

  final int id;
  final int? invoiceId;
  final String? invoiceNo;
  final String? billingMonth;
  final double? amount;
  final PaymentMethod? method;

  /// What was paid with: "Card ending 4242", a bank or a wallet.
  final String? methodDetail;
  final PaymentStatus? status;
  final String? receiptNo;
  final String? failureReason;
  final DateTime? createdAt;

  /// Who paid: the signed-in parent's own name.
  final String? parentName;

  bool get succeeded => status == PaymentStatus.success;

  JsonMap toJson() => withoutNulls({
    'id': id,
    'invoiceId': invoiceId,
    'invoiceNo': invoiceNo,
    'billingMonth': billingMonth,
    'amount': amount,
    'method': method?.wire,
    'methodDetail': methodDetail,
    'status': status?.wire,
    'receiptNo': receiptNo,
    'failureReason': failureReason,
    'createdAt': createdAt?.toIso8601String(),
    'parentName': parentName,
  });
}

/// The receipt of a successful payment (`ReceiptDto`).
class Receipt {
  const Receipt({
    this.receiptNo,
    this.paidAt,
    this.amount,
    this.method,
    this.methodDetail,
    this.invoiceNo,
    this.billingMonth,
    this.parentName,
    this.parentPhone,
    this.lines = const [],
  });

  factory Receipt.fromJson(JsonMap json) => Receipt(
    receiptNo: asString(json['receiptNo']),
    paidAt: asInstant(json['paidAt']),
    amount: asDouble(json['amount']),
    method: parseWire(PaymentMethod.values, json['method']),
    methodDetail: asString(json['methodDetail']),
    invoiceNo: asString(json['invoiceNo']),
    billingMonth: asString(json['billingMonth']),
    parentName: asString(json['parentName']),
    parentPhone: asString(json['parentPhone']),
    lines: asList(json['lines'], InvoiceLine.fromJson),
  );

  final String? receiptNo;
  final DateTime? paidAt;
  final double? amount;
  final PaymentMethod? method;

  /// What was paid with: "Card ending 4242", a bank or a wallet.
  final String? methodDetail;
  final String? invoiceNo;
  final String? billingMonth;
  final String? parentName;
  final String? parentPhone;
  final List<InvoiceLine> lines;

  JsonMap toJson() => withoutNulls({
    'receiptNo': receiptNo,
    'paidAt': paidAt?.toIso8601String(),
    'amount': amount,
    'method': method?.wire,
    'methodDetail': methodDetail,
    'invoiceNo': invoiceNo,
    'billingMonth': billingMonth,
    'parentName': parentName,
    'parentPhone': parentPhone,
    'lines': [for (final line in lines) line.toJson()],
  });
}

/// Body of `POST /api/parent/invoices/{id}/pay` (`PayRequest`).
///
/// Payments are simulated. A card number never leaves the phone: there is
/// deliberately no field for it here, only [cardLast4].
class PayInput {
  const PayInput({
    required this.method,
    this.cardLast4,
    this.provider,
    this.simulateFailure = false,
  });

  final PaymentMethod method;

  /// The last four digits of the card; needed when paying by card. A
  /// card ending 0002 is declined by the demo backend.
  final String? cardLast4;

  /// The bank or wallet, one of the names the server lists; needed for
  /// online banking and for a mobile wallet.
  final String? provider;

  /// Asks the demo backend to decline the payment.
  final bool simulateFailure;

  JsonMap toJson() => withoutNulls({
    'method': method.wire,
    'cardLast4': cardLast4,
    'provider': provider,
    'simulateFailure': simulateFailure,
  });
}
