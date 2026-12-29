/// Things the activity log records: the sensitive ones an owner wants to
/// see after the fact.
enum AuditAction {
  saleVoided('Sale voided'),
  saleEdited('Sale changed'),
  refund('Refund'),
  returnDeleted('Return deleted'),
  paymentDeleted('Khata payment deleted'),
  discount('Discount'),
  dayClosed('Day closed'),
  shiftEdited('Shift changed'),
  shiftDeleted('Shift deleted'),
  customerDeleted('Customer deleted'),
  backupRestored('Backup restored'),
  backupSaved('Backup saved'),
  backupUploaded('Backup uploaded'),
  pinOn('PIN lock turned on'),
  pinOff('PIN lock turned off'),
  pinChanged('PIN changed'),
  settingsChanged('Settings changed'),
  staffAdded('Staff added'),
  staffChanged('Staff changed'),
  staffRemoved('Staff removed'),
  productDeleted('Product deleted'),
  priceChanged('Price changed'),
  purchaseRecorded('Stock bought'),
  purchaseVoided('Purchase voided'),
  supplierPaid('Supplier paid'),
  supplierPaymentDeleted('Supplier payment deleted'),
  supplierDeleted('Supplier deleted');

  const AuditAction(this.label);
  final String label;

  static AuditAction? byName(String name) {
    for (final a in values) {
      if (a.name == name) return a;
    }
    return null;
  }
}

/// One line in the activity log. Entries are only ever added: the app has
/// no way to change or remove one.
class AuditEntryModel {
  final String id;
  final DateTime at;
  final AuditAction action;

  /// Who did it: a staff id or 'owner', and their name at the time.
  final String personId;
  final String personName;

  /// Who approved it, when the person needed approval.
  final String approvedBy;

  /// What happened, in a line: "INV-0042 · Rs 2,450 · Rung up twice".
  final String summary;

  /// The record it was about (a sale id, a return id …).
  final String refId;

  /// The money involved, if any.
  final double amount;

  const AuditEntryModel({
    required this.id,
    required this.at,
    required this.action,
    required this.personId,
    required this.personName,
    this.approvedBy = '',
    required this.summary,
    this.refId = '',
    this.amount = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'at': at.toIso8601String(),
    'action': action.name,
    'personId': personId,
    'personName': personName,
    'approvedBy': approvedBy,
    'summary': summary,
    'refId': refId,
    'amount': amount,
  };

  /// Null for an entry whose action this version doesn't know (written by a
  /// newer app), so it is skipped rather than shown wrong.
  static AuditEntryModel? fromMap(Map<dynamic, dynamic> m) {
    final action = AuditAction.byName(m['action'] ?? '');
    if (action == null) return null;
    return AuditEntryModel(
      id: m['id'] ?? '',
      at: DateTime.tryParse(m['at'] ?? '') ?? DateTime.now(),
      action: action,
      personId: m['personId'] ?? '',
      personName: m['personName'] ?? '',
      approvedBy: m['approvedBy'] ?? '',
      summary: m['summary'] ?? '',
      refId: m['refId'] ?? '',
      amount: (m['amount'] as num?)?.toDouble() ?? 0,
    );
  }
}
