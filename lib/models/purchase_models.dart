import 'package:flutter/foundation.dart';

@immutable
class PurchaseUser {
  final int id;
  final String name;
  final String? role;

  const PurchaseUser({required this.id, required this.name, this.role});

  factory PurchaseUser.fromJson(Map<String, dynamic> json) => PurchaseUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] as String?) ?? '',
    role: json['role'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (role != null) 'role': role,
  };
}

@immutable
class PurchaseSector {
  final int id;
  final String name;

  const PurchaseSector({required this.id, required this.name});

  factory PurchaseSector.fromJson(Map<String, dynamic> json) => PurchaseSector(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] as String?) ?? '',
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

@immutable
class PurchaseFarm {
  final int id;
  final String name;
  final List<PurchaseSector> sectors;

  const PurchaseFarm({
    required this.id,
    required this.name,
    required this.sectors,
  });

  factory PurchaseFarm.fromJson(Map<String, dynamic> json) {
    final secsRaw = json['sectors'];
    final secs = <PurchaseSector>[];
    if (secsRaw is List) {
      for (final s in secsRaw) {
        if (s is Map<String, dynamic>) {
          secs.add(PurchaseSector.fromJson(s));
        } else if (s is Map) {
          secs.add(PurchaseSector.fromJson(s.cast<String, dynamic>()));
        }
      }
    }
    return PurchaseFarm(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ?? '',
      sectors: secs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sectors': sectors.map((e) => e.toJson()).toList(),
  };
}

@immutable
class PurchaseAccessProfile {
  final String role;
  final String label;
  final String description;
  final List<String> permissions;
  final List<String> restrictions;

  const PurchaseAccessProfile({
    required this.role,
    required this.label,
    required this.description,
    this.permissions = const [],
    this.restrictions = const [],
  });

  factory PurchaseAccessProfile.fromJson(Map<String, dynamic> json) =>
      PurchaseAccessProfile(
        role: json['role'] as String? ?? '',
        label: json['label'] as String? ?? '',
        description: json['description'] as String? ?? '',
        permissions:
            (json['permissions'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        restrictions:
            (json['restrictions'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );

  Map<String, dynamic> toJson() => {
    'role': role,
    'label': label,
    'description': description,
    'permissions': permissions,
    'restrictions': restrictions,
  };
}

@immutable
class PurchaseCapabilities {
  final bool createRequests;
  final bool editOwnRequests;
  final bool manage;
  final bool viewAll;
  final bool configureApprovals;
  final String requestScope;
  final bool createForOthers;
  final bool viewSuppliers;
  final bool manageCatalogs;
  final bool decideAssignedApprovals;
  final bool decideAllApprovals;

  const PurchaseCapabilities({
    required this.createRequests,
    required this.editOwnRequests,
    required this.manage,
    required this.viewAll,
    required this.configureApprovals,
    this.requestScope = 'own',
    this.createForOthers = false,
    this.viewSuppliers = false,
    this.manageCatalogs = false,
    this.decideAssignedApprovals = false,
    this.decideAllApprovals = false,
  });

  bool get isOwnScope => requestScope == 'own';
  bool get isLinkedTerritoriesScope => requestScope == 'linked_territories';
  bool get isAllScope => requestScope == 'all';
  bool get canDecideAnyApproval =>
      decideAllApprovals || decideAssignedApprovals;

  factory PurchaseCapabilities.fromJson(Map<String, dynamic> json) =>
      PurchaseCapabilities(
        createRequests: (json['create_requests'] as bool?) ?? false,
        editOwnRequests: (json['edit_own_requests'] as bool?) ?? false,
        manage: (json['manage'] as bool?) ?? false,
        viewAll: (json['view_all'] as bool?) ?? false,
        configureApprovals: (json['configure_approvals'] as bool?) ?? false,
        requestScope: (json['request_scope'] as String?) ?? 'own',
        createForOthers: (json['create_for_others'] as bool?) ?? false,
        viewSuppliers: (json['view_suppliers'] as bool?) ?? false,
        manageCatalogs: (json['manage_catalogs'] as bool?) ?? false,
        decideAssignedApprovals:
            (json['decide_assigned_approvals'] as bool?) ?? false,
        decideAllApprovals: (json['decide_all_approvals'] as bool?) ?? false,
      );

  Map<String, dynamic> toJson() => {
    'create_requests': createRequests,
    'edit_own_requests': editOwnRequests,
    'manage': manage,
    'view_all': viewAll,
    'configure_approvals': configureApprovals,
    'request_scope': requestScope,
    'create_for_others': createForOthers,
    'view_suppliers': viewSuppliers,
    'manage_catalogs': manageCatalogs,
    'decide_assigned_approvals': decideAssignedApprovals,
    'decide_all_approvals': decideAllApprovals,
  };
}

@immutable
class PurchaseContext {
  final PurchaseUser? currentUser;
  final List<PurchaseUser> users;
  final List<PurchaseFarm> farms;
  final PurchaseCapabilities capabilities;
  final PurchaseAccessProfile? accessProfile;

  const PurchaseContext({
    this.currentUser,
    this.users = const [],
    this.farms = const [],
    required this.capabilities,
    this.accessProfile,
  });

  factory PurchaseContext.fromJson(Map<String, dynamic> json) {
    PurchaseUser? cu;
    final cuRaw = json['current_user'];
    if (cuRaw is Map<String, dynamic>) {
      cu = PurchaseUser.fromJson(cuRaw);
    } else if (cuRaw is Map) {
      cu = PurchaseUser.fromJson(cuRaw.cast<String, dynamic>());
    }

    final usersRaw = json['users'];
    final users = <PurchaseUser>[];
    if (usersRaw is List) {
      for (final u in usersRaw) {
        if (u is Map<String, dynamic>) {
          users.add(PurchaseUser.fromJson(u));
        } else if (u is Map) {
          users.add(PurchaseUser.fromJson(u.cast<String, dynamic>()));
        }
      }
    }

    final farmsRaw = json['farms'];
    final farms = <PurchaseFarm>[];
    if (farmsRaw is List) {
      for (final f in farmsRaw) {
        if (f is Map<String, dynamic>) {
          farms.add(PurchaseFarm.fromJson(f));
        } else if (f is Map) {
          farms.add(PurchaseFarm.fromJson(f.cast<String, dynamic>()));
        }
      }
    }

    PurchaseCapabilities cap = const PurchaseCapabilities(
      createRequests: false,
      editOwnRequests: false,
      manage: false,
      viewAll: false,
      configureApprovals: false,
    );
    final capRaw = json['capabilities'];
    if (capRaw is Map<String, dynamic>) {
      cap = PurchaseCapabilities.fromJson(capRaw);
    } else if (capRaw is Map) {
      cap = PurchaseCapabilities.fromJson(capRaw.cast<String, dynamic>());
    }

    PurchaseAccessProfile? prof;
    final profRaw = json['access_profile'];
    if (profRaw is Map<String, dynamic>) {
      prof = PurchaseAccessProfile.fromJson(profRaw);
    } else if (profRaw is Map) {
      prof = PurchaseAccessProfile.fromJson(profRaw.cast<String, dynamic>());
    }

    return PurchaseContext(
      currentUser: cu,
      users: users,
      farms: farms,
      capabilities: cap,
      accessProfile: prof,
    );
  }

  Map<String, dynamic> toJson() => {
    if (currentUser != null) 'current_user': currentUser!.toJson(),
    'users': users.map((e) => e.toJson()).toList(),
    'farms': farms.map((e) => e.toJson()).toList(),
    'capabilities': capabilities.toJson(),
    if (accessProfile != null) 'access_profile': accessProfile!.toJson(),
  };
}

@immutable
class PurchaseProduct {
  final int id;
  final String name;
  final String? sku;
  final String defaultUnit;
  final String? description;
  final bool isActive;

  const PurchaseProduct({
    required this.id,
    required this.name,
    this.sku,
    this.defaultUnit = 'un',
    this.description,
    this.isActive = true,
  });

  factory PurchaseProduct.fromJson(Map<String, dynamic> json) =>
      PurchaseProduct(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: (json['name'] as String?) ?? '',
        sku: json['sku'] as String?,
        defaultUnit: (json['default_unit'] as String?) ?? 'un',
        description: json['description'] as String?,
        isActive: (json['is_active'] as bool?) ?? true,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (sku != null) 'sku': sku,
    'default_unit': defaultUnit,
    if (description != null) 'description': description,
    'is_active': isActive,
  };
}

@immutable
class PurchaseRequestSummary {
  final Map<String, dynamic> raw;
  const PurchaseRequestSummary(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get number => (raw['number'] as String?) ?? '';
  String? get name => raw['name'] as String?;
  String get status => (raw['status'] as String?) ?? '';
  String get priority => (raw['priority'] as String?) ?? 'normal';
  String get farmName => (raw['farm_name'] as String?) ?? '';
  String get sectorName => (raw['sector_name'] as String?) ?? '';
  int get itemCount => (raw['item_count'] as num?)?.toInt() ?? 0;

  DateTime? get createdAt {
    final s = raw['created_at'] as String?;
    if (s == null) return null;
    return DateTime.tryParse(s);
  }

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseRequestDetail {
  final Map<String, dynamic> raw;
  const PurchaseRequestDetail(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get number => (raw['number'] as String?) ?? '';
  String? get name => raw['name'] as String?;
  String get status => (raw['status'] as String?) ?? '';
  String get priority => (raw['priority'] as String?) ?? 'normal';
  int get farmId => (raw['farm_id'] as num?)?.toInt() ?? 0;
  String get farmName => (raw['farm_name'] as String?) ?? '';
  int get sectorId => (raw['territory_area_id'] as num?)?.toInt() ?? 0;
  String get sectorName => (raw['sector_name'] as String?) ?? '';
  String? get notes => raw['notes'] as String?;
  int get requesterId => (raw['requester_id'] as num?)?.toInt() ?? 0;
  String get requesterName => (raw['requester_name'] as String?) ?? '';
  String? get paymentMethod => raw['payment_method'] as String?;
  String? get paymentMethodOther => raw['payment_method_other'] as String?;

  List<PurchaseItem> get items {
    final itRaw = raw['items'];
    if (itRaw is List) {
      return itRaw
          .whereType<Map>()
          .map((e) => PurchaseItem(e.cast<String, dynamic>()))
          .toList();
    }
    return const [];
  }

  List<PurchaseAttachmentRef> get attachments {
    final attRaw = raw['attachments'];
    if (attRaw is List) {
      return attRaw
          .whereType<Map>()
          .map((e) => PurchaseAttachmentRef(e.cast<String, dynamic>()))
          .toList();
    }
    return const [];
  }

  List<PurchaseAuditEntry> get audit {
    final list = raw['audit'];
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => PurchaseAuditEntry(e.cast<String, dynamic>()))
          .toList();
    }
    return const [];
  }

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseItem {
  final Map<String, dynamic> raw;
  const PurchaseItem(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get productName => (raw['product_name'] as String?) ?? '';
  String? get description => raw['description'] as String?;
  String get quantity {
    final qRaw = raw['quantity'];
    if (qRaw == null) return '0';
    final str = qRaw.toString();
    if (str.contains('.')) {
      final parts = str.split('.');
      if (parts.length > 1 && (int.tryParse(parts[1]) ?? 0) == 0) {
        return parts[0];
      }
    }
    return str;
  }

  double get quantityNum =>
      double.tryParse(raw['quantity']?.toString() ?? '') ?? 0;
  String? get requestedQuantity => raw['requested_quantity']?.toString();
  String get unit => (raw['unit'] as String?) ?? '';
  String get priority => (raw['priority'] as String?) ?? 'normal';
  String? get justification => raw['justification'] as String?;
  String get status => (raw['status'] as String?) ?? '';
  String? get triageReason => raw['triage_reason'] as String?;

  int? get productId => (raw['product_id'] as num?)?.toInt();

  int? get selectedQuoteId => (raw['selected_quote_id'] as num?)?.toInt();

  Map<String, dynamic>? get purchase => (raw['purchase'] is Map)
      ? (raw['purchase'] as Map).cast<String, dynamic>()
      : null;

  PurchaseRecord? get purchaseRecord {
    final p = purchase;
    return p == null ? null : PurchaseRecord(p);
  }

  PurchaseHistorySummary? get history {
    final h = raw['history'];
    if (h is Map) {
      return PurchaseHistorySummary(h.cast<String, dynamic>());
    }
    return null;
  }

  List<String> get suggestedSuppliers {
    final rawList = raw['suggested_suppliers'];
    if (rawList is! List) return const [];
    final out = <String>[];
    for (final entry in rawList) {
      if (entry is String && entry.trim().isNotEmpty) {
        out.add(entry.trim());
      } else if (entry is Map) {
        final name =
            (entry['name'] as String?) ??
            (entry['supplier_name'] as String?) ??
            '';
        if (name.trim().isNotEmpty) out.add(name.trim());
      }
    }
    return out;
  }

  List<PurchaseItemQuote> get quotes {
    final list = raw['quotes'] as List?;
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => PurchaseItemQuote(e.cast<String, dynamic>()))
        .toList();
  }

  List<PurchaseItemApproval> get approvals {
    final list = raw['approvals'] as List?;
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => PurchaseItemApproval(e.cast<String, dynamic>()))
        .toList();
  }

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseItemApproval {
  final Map<String, dynamic> raw;
  const PurchaseItemApproval(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get status => (raw['status'] as String?) ?? '';
  String? get role => raw['role'] as String?;
  int? get approverUserId =>
      (raw['approver_user_id'] as num?)?.toInt() ??
      (raw['approver_id'] as num?)?.toInt();
  int? get approverId => approverUserId;
  String? get approverName => raw['approver_name'] as String?;
  int get sequence => (raw['sequence'] as num?)?.toInt() ?? 0;
  int get round => (raw['round'] as num?)?.toInt() ?? 1;
  String get valueSnapshot => raw['value_snapshot']?.toString() ?? '0';
  String? get reason => raw['reason'] as String?;
  DateTime? get requestedAt => (raw['requested_at'] is String)
      ? DateTime.tryParse(raw['requested_at'] as String)
      : null;
  DateTime? get dueAt => (raw['due_at'] is String)
      ? DateTime.tryParse(raw['due_at'] as String)
      : null;
  DateTime? get decidedAt => (raw['decided_at'] is String)
      ? DateTime.tryParse(raw['decided_at'] as String)
      : null;
  int? get decidedByUserId => (raw['decided_by_user_id'] as num?)?.toInt();
  String? get decidedByName => raw['decided_by_name'] as String?;
  bool get isOverdue => raw['is_overdue'] == true;

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseItemQuote {
  final Map<String, dynamic> raw;
  const PurchaseItemQuote(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  int get supplierId => (raw['supplier_id'] as num?)?.toInt() ?? 0;
  String get supplierName => (raw['supplier_name'] as String?) ?? '';
  double get unitPrice =>
      double.tryParse(raw['unit_price']?.toString() ?? '0') ?? 0.0;
  double get totalPrice =>
      double.tryParse(raw['total_price']?.toString() ?? '0') ?? 0.0;
  int get deliveryDays => (raw['delivery_days'] as num?)?.toInt() ?? 0;
  String? get conditions => raw['conditions'] as String?;
  String? get validUntil => raw['valid_until'] as String?;
  bool get isLowest => raw['is_lowest'] == true;

  Map<String, dynamic> toJson() => raw;
}

@immutable
class Supplier {
  final Map<String, dynamic> raw;
  const Supplier(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get name => (raw['name'] as String?) ?? '';
  String? get taxId =>
      (raw['tax_id'] as String?) ?? (raw['cnpj'] as String?);
  String? get cnpj => taxId;
  String? get contactName => raw['contact_name'] as String?;
  String? get email => raw['email'] as String?;
  String? get phone => raw['phone'] as String?;
  String? get notes => raw['notes'] as String?;
  bool get isActive => (raw['is_active'] as bool?) ?? true;

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseAttachmentRef {
  final Map<String, dynamic> raw;
  const PurchaseAttachmentRef(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get originalName => (raw['original_name'] as String?) ?? '';
  String get contentType => (raw['content_type'] as String?) ?? '';
  int get sizeBytes => (raw['size_bytes'] as num?)?.toInt() ?? 0;
  String get url => (raw['url'] as String?) ?? '';

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseDashboard {
  final Map<String, dynamic> raw;
  const PurchaseDashboard(this.raw);

  int get requests =>
      (raw['requests'] as num?)?.toInt() ??
      (raw['total_requests'] as num?)?.toInt() ??
      0;
  int get items => (raw['items'] as num?)?.toInt() ?? 0;
  int get awaitingValidation =>
      (raw['awaiting_validation'] as num?)?.toInt() ?? 0;
  int get awaitingApproval =>
      (raw['awaiting_approval'] as num?)?.toInt() ??
      (raw['pending_approval'] as num?)?.toInt() ??
      0;
  int get purchased => (raw['purchased'] as num?)?.toInt() ?? 0;
  int get partiallyReceived =>
      (raw['partially_received'] as num?)?.toInt() ?? 0;
  int get overdueApprovals =>
      (raw['overdue_approvals'] as num?)?.toInt() ?? 0;

  double get totalSpent =>
      double.tryParse(raw['total_spent']?.toString() ?? '0') ?? 0.0;
  double get potentialSavings =>
      double.tryParse(raw['potential_savings']?.toString() ?? '0') ?? 0.0;
  double? get averageCycleHours => (raw['average_cycle_hours'] as num?)?.toDouble();

  List<Map<String, dynamic>> _listOfMaps(String key) {
    final v = raw[key];
    if (v is! List) return const [];
    return v
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
  }

  List<Map<String, dynamic>> get averageStageHours =>
      _listOfMaps('average_stage_hours');
  List<Map<String, dynamic>> get byFarm => _listOfMaps('by_farm');
  List<Map<String, dynamic>> get bySector => _listOfMaps('by_sector');
  List<Map<String, dynamic>> get byPriority => _listOfMaps('by_priority');
  List<Map<String, dynamic>> get byRequester => _listOfMaps('by_requester');
  List<Map<String, dynamic>> get bySupplier => _listOfMaps('by_supplier');
  List<Map<String, dynamic>> get byProduct => _listOfMaps('by_product');
}

@immutable
class PurchaseAuditEntry {
  final Map<String, dynamic> raw;
  const PurchaseAuditEntry(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  int? get itemId => (raw['item_id'] as num?)?.toInt();
  String get actorName => (raw['actor_name'] as String?) ?? '';
  String get eventType => (raw['event_type'] as String?) ?? '';
  String? get fromStatus => raw['from_status'] as String?;
  String? get toStatus => raw['to_status'] as String?;
  String? get message => raw['message'] as String?;
  Map<String, dynamic>? get details => (raw['details'] is Map)
      ? (raw['details'] as Map).cast<String, dynamic>()
      : null;
  DateTime? get createdAt => (raw['created_at'] is String)
      ? DateTime.tryParse(raw['created_at'] as String)
      : null;

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseReceipt {
  final Map<String, dynamic> raw;
  const PurchaseReceipt(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  double get quantityReceived =>
      double.tryParse(raw['quantity_received']?.toString() ?? '0') ?? 0.0;
  DateTime? get receivedAt => (raw['received_at'] is String)
      ? DateTime.tryParse(raw['received_at'] as String)
      : null;
  String? get notes => raw['notes'] as String?;
  String get receivedByName => (raw['received_by_name'] as String?) ?? '';
  List<PurchaseAttachmentRef> get attachments {
    final list = raw['attachments'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => PurchaseAttachmentRef(e.cast<String, dynamic>()))
        .toList();
  }

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseRecord {
  final Map<String, dynamic> raw;
  const PurchaseRecord(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  int? get quoteId => (raw['quote_id'] as num?)?.toInt();
  int get supplierId => (raw['supplier_id'] as num?)?.toInt() ?? 0;
  String get supplierName => (raw['supplier_name'] as String?) ?? '';
  String get quantity => raw['quantity']?.toString() ?? '0';
  double get unitPrice =>
      double.tryParse(raw['unit_price']?.toString() ?? '0') ?? 0.0;
  double get totalPrice =>
      double.tryParse(raw['total_price']?.toString() ?? '0') ?? 0.0;
  String? get purchasedOn => raw['purchased_on'] as String?;
  String? get orderNumber => raw['order_number'] as String?;
  String? get invoiceNumber => raw['invoice_number'] as String?;
  bool get isEmergency => raw['is_emergency'] == true;
  String? get emergencyReason => raw['emergency_reason'] as String?;
  String get purchasedByName => (raw['purchased_by_name'] as String?) ?? '';
  String get receivedQuantity => raw['received_quantity']?.toString() ?? '0';
  List<PurchaseReceipt> get receipts {
    final list = raw['receipts'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => PurchaseReceipt(e.cast<String, dynamic>()))
        .toList();
  }

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseHistorySummary {
  final Map<String, dynamic> raw;
  const PurchaseHistorySummary(this.raw);

  int get purchaseCount => (raw['purchase_count'] as num?)?.toInt() ?? 0;
  String get totalQuantity => raw['total_quantity']?.toString() ?? '0';
  String get totalSpent => raw['total_spent']?.toString() ?? '0';
  String? get averageUnitPrice => raw['average_unit_price']?.toString();
  String? get lastUnitPrice => raw['last_unit_price']?.toString();
  List<String> get supplierNames => (raw['supplier_names'] is List)
      ? (raw['supplier_names'] as List).map((e) => e.toString()).toList()
      : const [];

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseHistoryItem {
  final Map<String, dynamic> raw;
  const PurchaseHistoryItem(this.raw);

  String get key => (raw['key'] as String?) ?? '';
  int? get productId => (raw['product_id'] as num?)?.toInt();
  String get description => (raw['description'] as String?) ?? '';
  String get unit => (raw['unit'] as String?) ?? '';
  int get purchaseCount => (raw['purchase_count'] as num?)?.toInt() ?? 0;
  String get totalQuantity => raw['total_quantity']?.toString() ?? '0';
  String get totalSpent => raw['total_spent']?.toString() ?? '0';
  String get averageUnitPrice => raw['average_unit_price']?.toString() ?? '0';
  String? get lastPurchaseOn => raw['last_purchase_on'] as String?;
  List<String> get suppliers => (raw['suppliers'] is List)
      ? (raw['suppliers'] as List).map((e) => e.toString()).toList()
      : const [];
  List<Map<String, dynamic>> get purchases => (raw['purchases'] is List)
      ? (raw['purchases'] as List)
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList()
      : const [];

  Map<String, dynamic> toJson() => raw;
}

@immutable
class PurchaseApprovalRule {
  final Map<String, dynamic> raw;
  const PurchaseApprovalRule(this.raw);

  int get id => (raw['id'] as num?)?.toInt() ?? 0;
  String get name => (raw['name'] as String?) ?? '';
  String? get priority => raw['priority'] as String?;
  String get minValue => raw['min_value']?.toString() ?? '0';
  String? get maxValue => raw['max_value']?.toString();
  String get mode => (raw['mode'] as String?) ?? 'sequential';
  int get requiredApprovals =>
      (raw['required_approvals'] as num?)?.toInt() ?? 1;
  List<int> get approverUserIds => (raw['approver_user_ids'] is List)
      ? (raw['approver_user_ids'] as List)
            .whereType<num>()
            .map((e) => e.toInt())
            .toList()
      : const [];
  bool get autoApproveRecurring => raw['auto_approve_recurring'] == true;
  String get priceTolerancePercent =>
      raw['price_tolerance_percent']?.toString() ?? '10';
  int get slaHours => (raw['sla_hours'] as num?)?.toInt() ?? 24;
  bool get isActive => (raw['is_active'] as bool?) ?? true;
  int? get createdByUserId => (raw['created_by_user_id'] as num?)?.toInt();
  DateTime? get createdAt => (raw['created_at'] is String)
      ? DateTime.tryParse(raw['created_at'] as String)
      : null;
  DateTime? get updatedAt => (raw['updated_at'] is String)
      ? DateTime.tryParse(raw['updated_at'] as String)
      : null;

  Map<String, dynamic> toJson() => raw;
}
