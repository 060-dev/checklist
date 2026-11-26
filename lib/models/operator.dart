import 'package:flutter/foundation.dart';

@immutable
class Operator {
  final String id;
  final String farmId;
  final String name;
  final bool active;
  final String? role; // 'admin' | 'gestor' | 'financeiro' | 'colaborador'
  final String? email;
  final String? phone;
  final List<String> accessibleModules;
  final List<String> editableModules;

  const Operator({
    required this.id,
    required this.farmId,
    required this.name,
    required this.active,
    this.role,
    this.email,
    this.phone,
    this.accessibleModules = const [],
    this.editableModules = const [],
  });

  factory Operator.fromJson(Map<String, dynamic> json) => Operator(
    id: (json['id'] as String?) ?? (json['_id'] as String?) ?? '',
    farmId: (json['farmId'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
    active: (json['active'] as bool?) ?? true,
    role: json['role'] as String?,
    email: json['email'] as String?,
    phone: json['phone'] as String?,
    accessibleModules: (json['accessible_modules'] is List)
        ? (json['accessible_modules'] as List).map((e) => e.toString()).toList()
        : const [],
    editableModules: (json['editable_modules'] is List)
        ? (json['editable_modules'] as List).map((e) => e.toString()).toList()
        : const [],
  );

  /// Converts the Mobile API employee shape:
  /// `{ "id": 3, "name": "João", "role": "colaborador" }`
  factory Operator.fromMobileApiEmployee(Map<String, dynamic> json) => Operator(
    id: (json['id'] as num?)?.toString() ?? (json['id']?.toString() ?? ''),
    farmId: 'morro-do-peao',
    name: (json['name'] as String?) ?? '',
    active: true,
    role: json['role'] as String?,
    phone: json['phone'] as String?,
  );

  /// Converts `MobileEmployeeDetail` returned by `GET /api/mobile/v1/me`.
  factory Operator.fromMobileEmployeeDetail(Map<String, dynamic> json) =>
      Operator.fromMobileApiEmployee(json);

  /// Converts `UserRead` returned inside `MobileTokenResponse`.
  factory Operator.fromUserRead(Map<String, dynamic> json) => Operator(
    id: (json['id'] as num?)?.toString() ?? (json['id']?.toString() ?? ''),
    farmId: 'morro-do-peao',
    name: (json['name'] as String?) ?? '',
    active: (json['is_active'] as bool?) ?? true,
    role: json['role'] as String?,
    email: json['email'] as String?,
    phone: json['phone'] as String?,
    accessibleModules: (json['accessible_modules'] is List)
        ? (json['accessible_modules'] as List).map((e) => e.toString()).toList()
        : const [],
    editableModules: (json['editable_modules'] is List)
        ? (json['editable_modules'] as List).map((e) => e.toString()).toList()
        : const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'farmId': farmId,
    'name': name,
    'active': active,
    if (role != null) 'role': role,
    if (email != null) 'email': email,
    if (phone != null) 'phone': phone,
    if (accessibleModules.isNotEmpty) 'accessible_modules': accessibleModules,
    if (editableModules.isNotEmpty) 'editable_modules': editableModules,
  };
}
