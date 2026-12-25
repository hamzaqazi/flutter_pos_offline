/// One stretch of work: someone clocked in and, later, clocked out.
class ShiftModel {
  final String id;

  /// A staff member's id, or 'owner' (see Access.ownerId).
  final String personId;

  /// Their name when they clocked in, so the time sheet still reads right
  /// after a staff member is renamed or removed.
  final String name;
  final DateTime clockIn;

  /// Null while they are still on shift.
  final DateTime? clockOut;

  /// A manager or the owner changed the times by hand.
  final bool edited;

  /// Cash in the drawer at clock-in, if it was entered.
  final double? openingCash;

  /// Cash counted in the drawer at clock-out, if it was counted.
  final double? countedCash;

  const ShiftModel({
    required this.id,
    required this.personId,
    required this.name,
    required this.clockIn,
    this.clockOut,
    this.edited = false,
    this.openingCash,
    this.countedCash,
  });

  bool get isOpen => clockOut == null;

  /// How long the shift ran, up to [now] for one still open.
  Duration length([DateTime? now]) {
    final end = clockOut ?? now ?? DateTime.now();
    final d = end.difference(clockIn);
    return d.isNegative ? Duration.zero : d;
  }

  ShiftModel copyWith({
    String? name,
    DateTime? clockIn,
    DateTime? clockOut,
    bool clearClockOut = false,
    bool? edited,
    double? countedCash,
  }) => ShiftModel(
    id: id,
    personId: personId,
    name: name ?? this.name,
    clockIn: clockIn ?? this.clockIn,
    clockOut: clearClockOut ? null : (clockOut ?? this.clockOut),
    edited: edited ?? this.edited,
    openingCash: openingCash,
    countedCash: countedCash ?? this.countedCash,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'personId': personId,
    'name': name,
    'clockIn': clockIn.toIso8601String(),
    'clockOut': clockOut?.toIso8601String(),
    'edited': edited,
    'openingCash': openingCash,
    'countedCash': countedCash,
  };

  factory ShiftModel.fromMap(Map<dynamic, dynamic> map) => ShiftModel(
    id: map['id'] ?? '',
    personId: map['personId'] ?? '',
    name: map['name'] ?? '',
    clockIn: DateTime.tryParse(map['clockIn'] ?? '') ?? DateTime.now(),
    clockOut: map['clockOut'] == null
        ? null
        : DateTime.tryParse(map['clockOut']),
    edited: map['edited'] == true,
    openingCash: (map['openingCash'] as num?)?.toDouble(),
    countedCash: (map['countedCash'] as num?)?.toDouble(),
  );
}
