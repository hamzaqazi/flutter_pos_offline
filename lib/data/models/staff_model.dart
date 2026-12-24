/// Represents a staff member / cashier who can process sales.
class StaffModel {
  final String id;
  final String name;
  final String role; // e.g. "Cashier", "Manager", "Owner"
  final String phone;

  /// Hash of this person's own PIN (see LicenseService.encodePinHash), or ''
  /// when they have none. With a PIN they sign in as themselves, and their
  /// role decides what they can do.
  final String pinHash;
  final DateTime createdAt;

  StaffModel({
    required this.id,
    required this.name,
    this.role = 'Cashier',
    this.phone = '',
    this.pinHash = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get hasPhone => phone.isNotEmpty;
  bool get hasPin => pinHash.isNotEmpty;

  StaffModel copyWith({
    String? id,
    String? name,
    String? role,
    String? phone,
    String? pinHash,
    DateTime? createdAt,
  }) {
    return StaffModel(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      pinHash: pinHash ?? this.pinHash,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'role': role,
      'phone': phone,
      'pinHash': pinHash,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory StaffModel.fromMap(Map<dynamic, dynamic> map) {
    return StaffModel(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      role: map['role'] ?? 'Cashier',
      phone: map['phone'] ?? '',
      pinHash: map['pinHash'] ?? '',
      createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
    );
  }
}
