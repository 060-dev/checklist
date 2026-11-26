import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:morro_do_peo/models/mobile_api_models.dart';
import 'package:morro_do_peo/models/operator.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/services/api_config_store.dart';
import 'package:morro_do_peo/services/local_cache_service.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';

class AppSession extends ChangeNotifier {
  Operator? _selectedOperator;

  // --- Mobile API v1 configuration -----------------------------------------
  ApiConfig? _apiConfig;
  bool _loaded = false;

  static const String _origin = kDebugMode
      ? 'https://homolog-morro-peao.yplanejamento.com.br'
      : 'https://morropeao.yplanejamento.com.br';

  static const String _apiBaseUrl = kDebugMode
      ? 'https://homolog-morro-peao.yplanejamento.com.br/api/mobile/v1'
      : 'https://morropeao.yplanejamento.com.br/api/mobile/v1';

  /// Environment injection (build-time), e.g.:
  /// `--dart-define=MORROPEAO_API_KEY=...`
  static const String envApiKey = kDebugMode
      ? String.fromEnvironment('MORROPEAO_DEV_API_KEY')
      : String.fromEnvironment('MORROPEAO_API_KEY');

  static const String _kLastEmployeeId = 'last_employee_id_v1';
  static const String _kLastEmployeeName = 'last_employee_name_v1';
  static const String _kEmployeeCode = 'employee_code_v1';

  // --- First-time app activation (QR code / manual PIN) --------------------
  static const String _kIsActivated = 'is_activated_v1';

  bool _isActivated = false;
  String? _employeeCode;
  String? _accessToken;
  String? _refreshToken;
  Future<String?>? _refreshInFlight;
  MobileProfileDetail? _profileDetail;
  MobileTerritoryData? _territories;
  PurchaseContext? _purchaseContext;

  bool get isActivated => _isActivated;
  String? get employeeCode => _employeeCode;
  String? get accessToken => _accessToken;
  bool get isJwtAuthenticated => (_accessToken ?? '').trim().isNotEmpty;
  MobileProfileDetail? get profileDetail => _profileDetail;
  MobileTerritoryData? get territories => _territories;

  Operator? get selectedOperator => _selectedOperator;
  PurchaseContext? get purchaseContext => _purchaseContext;
  
  PurchaseCapabilities get purchaseCapabilities =>
      _purchaseContext?.capabilities ??
      const PurchaseCapabilities(
        createRequests: false,
        editOwnRequests: false,
        manage: false,
        viewAll: false,
        configureApprovals: false,
      );
  PurchaseAccessProfile? get purchaseAccessProfile =>
      _purchaseContext?.accessProfile;
  PurchaseUser? get purchaseCurrentUser => _purchaseContext?.currentUser;

  /// Headers required for authenticated media/binary URLs (`Image.network`,
  /// `VideoPlayerController`, etc.).
  Map<String, String> get mediaAuthHeaders {
    final token = (_accessToken ?? '').trim();
    if (token.isNotEmpty) {
      return <String, String>{
        'Authorization': 'Bearer $token',
        if (apiKey.trim().isNotEmpty) 'X-API-Key': apiKey.trim(),
      };
    }
    return <String, String>{
      'Authorization': 'Bearer $apiKey',
      if (_employeeCode != null && _employeeCode!.isNotEmpty)
        'X-Employee-Code': _employeeCode!,
    };
  }

  /// Creates an API client configured for the active session (JWT or QR/PIN)
  /// with automatic 401 refresh handling when a refresh token is present.
  MobileApiClient createApiClient({String? employeeCodeOverride}) =>
      MobileApiClient(
        apiBaseUrl: apiBaseUrl.trim(),
        apiKey: apiKey.trim(),
        employeeCode: employeeCodeOverride ?? _employeeCode,
        accessToken: _accessToken,
        onUnauthorized:
            (_refreshToken ?? '').trim().isNotEmpty ? refreshAccessToken : null,
        requestTimeout: Duration(seconds: requestTimeoutSeconds),
        uploadTimeout: Duration(seconds: uploadTimeoutSeconds),
      );

  /// For audio URLs (which are relative to origin, not the API base URL).
  String get origin => _origin;
  String get apiBaseUrl => _apiBaseUrl;

  /// Resolution order: secure storage -> `--dart-define` -> empty (no
  /// hardcoded fallback key). An empty key means the API-driven screens are
  /// unavailable until credentials are configured.
  String get apiKey {
    final injected = envApiKey.trim();
    if (injected.isNotEmpty) return injected;

    final stored = _apiConfig?.apiKey.trim() ?? '';
    if (stored.isNotEmpty) return stored;

    return '';
  }

  int get requestTimeoutSeconds => _apiConfig?.requestTimeoutSeconds ?? 30;
  int get uploadTimeoutSeconds => _apiConfig?.uploadTimeoutSeconds ?? 120;

  bool get hasApiConfig =>
      apiBaseUrl.trim().isNotEmpty &&
      (apiKey.trim().isNotEmpty || isJwtAuthenticated);

  bool get isLoaded => _loaded;

  /// Restores API config (secure storage) and the last selected employee
  /// (SharedPreferences) for the API-driven flow. Safe to call more than
  /// once; only runs once.
  Future<void> ensureLoaded() async {
    if (_loaded) return;
    try {
      _apiConfig = await ApiConfigStore.instance.load();

      final injectedKey = envApiKey.trim();
      if (_apiConfig == null && injectedKey.isNotEmpty) {
        final cfg = ApiConfig(
          apiBaseUrl: _apiBaseUrl,
          apiKey: injectedKey,
          requestTimeoutSeconds: 30,
          uploadTimeoutSeconds: 120,
        );
        await ApiConfigStore.instance.save(cfg);
        _apiConfig = cfg;
      }

      final tokens = await ApiConfigStore.instance.loadAuthTokens();
      if (tokens != null) {
        if (tokens.accessToken.isNotEmpty) _accessToken = tokens.accessToken;
        if (tokens.refreshToken.isNotEmpty) _refreshToken = tokens.refreshToken;
      }

      final prefs = await SharedPreferences.getInstance();
      _isActivated = prefs.getBool(_kIsActivated) ?? false;
      _employeeCode = prefs.getString(_kEmployeeCode);

      final id = (prefs.getString(_kLastEmployeeId) ?? '').trim();
      final name = (prefs.getString(_kLastEmployeeName) ?? '').trim();
      if (id.isNotEmpty && name.isNotEmpty && _selectedOperator == null) {
        _selectedOperator = Operator(
          id: id,
          farmId: 'morro-do-peao',
          name: name,
          active: true,
        );
      }

      // Try to load cached purchase context and territories
      final cachedCtx = await LocalCacheService.instance.getPurchaseContext();
      if (cachedCtx != null) {
        _purchaseContext = cachedCtx.$2;
      }
      final cachedTerritories =
          await LocalCacheService.instance.getTerritories();
      if (cachedTerritories != null) {
        _territories = cachedTerritories.$2;
      }

      // Fetch fresh session data if authenticated & online
      if ((_employeeCode != null || isJwtAuthenticated) && hasApiConfig) {
        unawaited(refreshPurchaseContext());
        unawaited(refreshMe());
        unawaited(refreshTerritories());
      }
    } catch (e) {
      debugPrint('AppSession ensureLoaded failed: $e');
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<PurchaseContext?> refreshPurchaseContext() async {
    if ((_employeeCode == null && !isJwtAuthenticated) || !hasApiConfig) {
      return _purchaseContext;
    }
    final tempClient = createApiClient();
    try {
      final api = MobileApiServices(client: tempClient);
      final ctx = await api.getPurchaseContext();
      _purchaseContext = ctx;
      await LocalCacheService.instance.savePurchaseContext(ctx);
      notifyListeners();
      return ctx;
    } catch (e) {
      debugPrint('Failed to refresh purchase context: $e');
      return _purchaseContext;
    } finally {
      tempClient.dispose();
    }
  }

  Future<MobileProfileDetail?> refreshMe() async {
    if ((_employeeCode == null && !isJwtAuthenticated) || !hasApiConfig) {
      return _profileDetail;
    }
    final client = createApiClient();
    try {
      final api = MobileApiServices(client: client);
      final me = await api.getMe();
      _profileDetail = me;
      if (_selectedOperator != null && me.id > 0) {
        _selectedOperator = Operator(
          id: _selectedOperator!.id,
          farmId: _selectedOperator!.farmId,
          name: me.name.isNotEmpty ? me.name : _selectedOperator!.name,
          active: _selectedOperator!.active,
          role: me.role.isNotEmpty ? me.role : _selectedOperator!.role,
          email: _selectedOperator!.email,
          phone: me.phone ?? _selectedOperator!.phone,
          accessibleModules: _selectedOperator!.accessibleModules,
          editableModules: _selectedOperator!.editableModules,
        );
      }
      notifyListeners();
      return me;
    } catch (e) {
      debugPrint('Failed to refresh /me: $e');
      return _profileDetail;
    } finally {
      client.dispose();
    }
  }

  Future<MobileTerritoryData?> refreshTerritories() async {
    if ((_employeeCode == null && !isJwtAuthenticated) || !hasApiConfig) {
      return _territories;
    }
    final client = createApiClient();
    try {
      final api = MobileApiServices(client: client);
      final data = await api.getMyTerritories();
      _territories = data;
      await LocalCacheService.instance.saveTerritories(data);
      notifyListeners();
      return data;
    } catch (e) {
      debugPrint('Failed to refresh territories: $e');
      return _territories;
    } finally {
      client.dispose();
    }
  }

  Future<String?> refreshAccessToken() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;
    final future = _doRefreshAccessToken();
    _refreshInFlight = future;
    return future.whenComplete(() => _refreshInFlight = null);
  }

  Future<String?> _doRefreshAccessToken() async {
    final refresh = (_refreshToken ?? '').trim();
    if (refresh.isEmpty) return null;
    final client = MobileApiClient(
      apiBaseUrl: apiBaseUrl,
      apiKey: apiKey,
      requestTimeout: Duration(seconds: requestTimeoutSeconds),
    );
    try {
      final api = MobileApiServices(client: client);
      final tokens = await api.mobileRefresh(
        origin: origin,
        refreshToken: refresh,
      );
      if (tokens.accessToken.trim().isEmpty) return null;
      _accessToken = tokens.accessToken;
      _refreshToken = tokens.refreshToken.isNotEmpty
          ? tokens.refreshToken
          : refresh;
      await ApiConfigStore.instance.saveAuthTokens(
        accessToken: _accessToken!,
        refreshToken: _refreshToken!,
        expiresAt: DateTime.now().toUtc().add(
          Duration(seconds: tokens.expiresIn),
        ),
      );
      notifyListeners();
      return _accessToken;
    } catch (e) {
      debugPrint('Token refresh failed: $e');
      return null;
    } finally {
      client.dispose();
    }
  }

  Future<String?> loginWithEmailPassword(String email, String password) async {
    final client = MobileApiClient(
      apiBaseUrl: apiBaseUrl,
      apiKey: apiKey,
      requestTimeout: Duration(seconds: requestTimeoutSeconds),
    );
    try {
      final api = MobileApiServices(client: client);
      final tokens = await api.mobileLogin(
        origin: origin,
        email: email,
        password: password,
      );
      if (tokens.accessToken.trim().isEmpty) {
        return 'Resposta de login inválida.';
      }
      _accessToken = tokens.accessToken;
      _refreshToken = tokens.refreshToken;
      _isActivated = true;
      _selectedOperator = tokens.user;

      await ApiConfigStore.instance.saveAuthTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        expiresAt: DateTime.now().toUtc().add(
          Duration(seconds: tokens.expiresIn),
        ),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kIsActivated, true);
      await _persistSelectedOperator(tokens.user);

      unawaited(refreshPurchaseContext());
      unawaited(refreshMe());
      unawaited(refreshTerritories());
      notifyListeners();
      return null;
    } on MobileApiException catch (e) {
      return e.message;
    } catch (e) {
      debugPrint('Email/password login failed: $e');
      return 'Falha ao autenticar. Verifique conexão e credenciais.';
    } finally {
      client.dispose();
    }
  }

  void selectOperator(Operator op) {
    _selectedOperator = op;
    unawaited(_persistSelectedOperator(op));
    notifyListeners();
  }

  Future<void> _persistSelectedOperator(Operator op) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLastEmployeeId, op.id);
      await prefs.setString(_kLastEmployeeName, op.name);
    } catch (e) {
      debugPrint('Failed to persist selected employee: $e');
    }
  }

  Future<void> _clearSessionPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLastEmployeeId);
      await prefs.remove(_kLastEmployeeName);
      await prefs.remove(_kIsActivated);
      await prefs.remove(_kEmployeeCode);
      await ApiConfigStore.instance.clearAuthTokens();
    } catch (e) {
      debugPrint('Failed to clear session prefs: $e');
    }
  }

  /// Clears the selected operator, JWT tokens, and persisted employee prefs.
  void resetAll() {
    _selectedOperator = null;
    _employeeCode = null;
    _accessToken = null;
    _refreshToken = null;
    _profileDetail = null;
    _territories = null;
    _purchaseContext = null;
    _isActivated = false;
    unawaited(_clearSessionPrefs());
    notifyListeners();
  }

  /// Validates [rawInput] against the API.
  /// On success, persists activation and the selected operator.
  Future<bool> activateWithCode(String rawInput) async {
    if (!hasApiConfig) return false;

    final tempClient = MobileApiClient(
      apiBaseUrl: apiBaseUrl,
      apiKey: apiKey,
      employeeCode: rawInput,
    );
    try {
      final api = MobileApiServices(client: tempClient);
      final op = await api.validateEmployeeCode(rawInput);

      if (op == null) return false;

      _isActivated = true;
      _employeeCode = rawInput;
      _selectedOperator = op;

      try {
        final ctx = await api.getPurchaseContext();
        _purchaseContext = ctx;
        await LocalCacheService.instance.savePurchaseContext(ctx);
      } catch (e) {
        debugPrint('Failed to fetch purchase context during activation: $e');
      }

      unawaited(refreshMe());
      unawaited(refreshTerritories());

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_kIsActivated, true);
        await prefs.setString(_kEmployeeCode, rawInput);
        await _persistSelectedOperator(op);
      } catch (e) {
        debugPrint('Failed to persist activation: $e');
      }
      notifyListeners();
      return true;
    } finally {
      tempClient.dispose();
    }
  }
}
