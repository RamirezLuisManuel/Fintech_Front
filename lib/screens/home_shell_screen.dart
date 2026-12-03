import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account_model.dart';
import '../models/product_model.dart';
import '../models/transaction_model.dart';
import '../services/api_service.dart';
import '../utils/currency_formatter.dart';
import '../utils/security_validators.dart';
import '../utils/session_close_handler.dart';
import 'card_detail_screen.dart';
import 'create_card_screen.dart';
import 'login_screen.dart';
import 'product_detail_screen.dart';
import 'purchase_dialog.dart';
import 'transaction_detail_screen.dart';
import '../widgets/admin_panel_view.dart';
import '../widgets/monograma.dart';

class HomeShellScreen extends StatefulWidget {
  const HomeShellScreen({super.key});

  @override
  State<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends State<HomeShellScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;

  UserProfileModel? _profile;
  List<GestoPagoProductModel> _products = [];
  List<TransactionModel> _transactions = [];

  bool _loadingProfile = true;
  bool _loadingCatalog = true;
  bool _loadingHistory = true;

  String _searchQuery = '';
  String _selectedCategory = 'Todos';
  bool _onlyAvailableProducts = true;
  bool _onlySuccessfulPurchases = true;
  static const int _catalogPageSize = 20;
  static const int _historyPageSize = 10;
  int _catalogPage = 1;
  int _historyPage = 1;

  Timer? _sessionWatchdogTimer;
  String? _preferredAccountForPurchase;

  // Bloqueo con PIN / Google Authenticator para Seguridad y Perfil + Panel Administrador
  bool _profileSecurityUnlocked = false;
  bool _verifyingProfilePin = false;
  String? _profilePinError;
  final _profilePinCtrl = TextEditingController();
  bool _adminPanelUnlocked = false;
  bool _verifyingAdminPin = false;
  String? _adminPinError;
  final _adminPinCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _passActualCtrl = TextEditingController();
  final _passNuevaCtrl = TextEditingController();
  final _passConfirmCtrl = TextEditingController();
  bool _obscurePassActual = true;
  bool _obscurePassNueva = true;
  bool _obscurePassConfirm = true;

  static const List<String> _categories = [
    'Todos',
    'Recargas Telefónicas',
    'Paquetes de Datos',
    'Servicios y Recibos',
    'Pines y Entretenimiento',
    'Comercio y Otros',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    registerWebUnloadLogout(
      getLogoutUrl: () => '${ApiService.apiBaseUrl}/auth/logout',
      getAccessToken: () => ApiService.currentAccessToken,
      getCorreo: () => ApiService.currentCorreo,
    );
    ApiService.onSessionInvalidated = _handleSessionInvalidated;
    _loadAllData();
    // Monitoreo periódico de inactividad real y renovación automática de token si el usuario está activo
    _sessionWatchdogTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (ApiService.isInactivityExpired()) {
        await ApiService.logout();
        if (!mounted) return;
        _handleSessionInvalidated('Tu sesión expiró por inactividad.');
      } else {
        if (ApiService.needsTokenRefresh()) {
          await ApiService.refreshAccessToken();
        }
        if (!mounted) return;
        _silentSessionCheck();
      }
    });
    HardwareKeyboard.instance.addHandler(_handleKeyActivity);
  }

  bool _handleKeyActivity(KeyEvent event) {
    ApiService.recordUserActivity();
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      ApiService.logout();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyActivity);
    WidgetsBinding.instance.removeObserver(this);
    unregisterWebUnloadLogout();
    _sessionWatchdogTimer?.cancel();
    _profilePinCtrl.dispose();
    _adminPinCtrl.dispose();
    _newPinCtrl.dispose();
    _passActualCtrl.dispose();
    _passNuevaCtrl.dispose();
    _passConfirmCtrl.dispose();
    if (ApiService.onSessionInvalidated == _handleSessionInvalidated) {
      ApiService.onSessionInvalidated = null;
    }
    super.dispose();
  }

  void _handleSessionInvalidated(String reason) {
    if (!mounted) return;
    _sessionWatchdogTimer?.cancel();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(initialAlertMessage: reason),
      ),
      (route) => false,
    );
  }

  Future<void> _silentSessionCheck() async {
    final res = await ApiService.obtenerPerfilYCuentas();
    if (!mounted) return;
    if (res.success && res.data != null) {
      setState(() => _profile = res.data);
    }
  }

  Future<void> _loadAllData() async {
    ApiService.recordUserActivity();
    await Future.wait([
      _fetchProfile(),
      _fetchCatalog(),
      _fetchHistory(),
    ]);
  }

  Future<void> _fetchProfile() async {
    if (!mounted) return;
    setState(() => _loadingProfile = true);
    final res = await ApiService.obtenerPerfilYCuentas();
    if (!mounted) return;
    setState(() {
      _loadingProfile = false;
      if (res.success && res.data != null) {
        _profile = res.data;
      }
    });
  }

  Future<void> _fetchCatalog() async {
    if (!mounted) return;
    setState(() => _loadingCatalog = true);
    final res = await ApiService.obtenerCatalogoProductos();
    if (!mounted) return;
    setState(() {
      _loadingCatalog = false;
      if (res.success && res.data != null) {
        _products = res.data!;
      }
    });
  }

  Future<void> _fetchHistory() async {
    if (!mounted) return;
    setState(() => _loadingHistory = true);
    final res = await ApiService.obtenerHistorialCompras();
    if (!mounted) return;
    setState(() {
      _loadingHistory = false;
      if (res.success && res.data != null) {
        _transactions = res.data!;
      }
    });
  }

  Future<void> _confirmAndLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                color: const Color(0xFF0F172A),
                child: Column(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFFCA5A5),
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Cerrar Sesión',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '¿Deseas finalizar tu sesión actual? Tu token de acceso se invalidará de inmediato.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF334155),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F172A),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF991B1B),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Cerrar sesión', style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true) {
      await ApiService.logout();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  void _openPurchaseModal(GestoPagoProductModel product) {
    ApiService.recordUserActivity();
    if (!product.isAvailableForPurchase) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este producto no está habilitado para compra directa.'),
        ),
      );
      return;
    }
    final cuentas = _orderedCuentasForPurchase();
    if (cuentas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontraron cuentas activas para realizar el cargo.'),
          backgroundColor: Color(0xFF8B3A3A),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseDialog(
          product: product,
          cuentas: cuentas,
          onPurchaseCompleted: () {
            _fetchProfile();
            _fetchHistory();
          },
        ),
      ),
    );
  }

  List<CuentaModel> _orderedCuentasForPurchase() {
    final active = (_profile?.cuentas ?? []).where((c) => c.activo).toList();
    if (_preferredAccountForPurchase == null || active.length <= 1) return active;
    final idx = active.indexWhere((c) => c.numeroCuenta == _preferredAccountForPurchase);
    if (idx <= 0) return active;
    final reordered = [...active];
    final chosen = reordered.removeAt(idx);
    reordered.insert(0, chosen);
    return reordered;
  }

  Future<void> _openCreateCardScreen() async {
    ApiService.recordUserActivity();
    final activeCount = (_profile?.cuentas ?? []).where((c) => c.activo).length;
    final holder = (_profile?.nombreCompleto ?? 'Cliente Fintech').trim();
    final created = await Navigator.of(context).push<CuentaModel>(
      MaterialPageRoute(
        builder: (_) => CreateCardScreen(
          holderName: holder.isNotEmpty ? holder : 'Cliente Fintech',
          nextCardNumber: activeCount + 1,
        ),
      ),
    );
    if (created != null && mounted) {
      await _fetchProfile();
    }
  }

  Future<void> _openCardDetailScreen(CuentaModel cuenta, int cardIndex) async {
    ApiService.recordUserActivity();
    final activeCount = (_profile?.cuentas ?? []).where((c) => c.activo).length;
    final holder = (_profile?.nombreCompleto ?? 'Cliente Fintech').trim();
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CardDetailScreen(
          cuenta: cuenta,
          cardIndex: cardIndex,
          holderName: holder.isNotEmpty ? holder : 'Cliente Fintech',
          allTransactions: _transactions,
          totalActiveCards: activeCount,
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result == 'refresh') {
      await _loadAllData();
    } else if (result.startsWith('pay:')) {
      final numCuenta = result.substring(4);
      setState(() {
        _preferredAccountForPurchase = numCuenta;
        _selectedIndex = 1;
      });
    }
  }

  void _showProductDetailSheet(GestoPagoProductModel product) {
    ApiService.recordUserActivity();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          product: product,
          cuentas: _orderedCuentasForPurchase(),
          onPurchaseCompleted: () {
            _fetchProfile();
            _fetchHistory();
          },
        ),
      ),
    );
  }

  Future<void> _openTransactionDetailModal(TransactionModel item) async {
    ApiService.recordUserActivity();
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TransactionDetailScreen(transaction: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 860;
    final cuentaPrincipal =
        (_profile?.cuentas.isNotEmpty ?? false) ? _profile!.cuentas.first : null;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => ApiService.recordUserActivity(),
      onPointerMove: (_) => ApiService.recordUserActivity(),
      onPointerHover: (_) => ApiService.recordUserActivity(),
      onPointerSignal: (_) => ApiService.recordUserActivity(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: isWide
            ? null
            : AppBar(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                title: Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_rounded,
                        color: Color(0xFF38BDF8), size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Fintech GestoPago',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (cuentaPrincipal != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F766E),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          CurrencyFormatter.format(cuentaPrincipal.saldoDisponible),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                actions: [
                  IconButton(
                    onPressed: _loadAllData,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Actualizar datos',
                  ),
                  IconButton(
                    onPressed: _confirmAndLogout,
                    icon: const Icon(Icons.logout_rounded, color: Color(0xFFFCA5A5)),
                    tooltip: 'Cerrar sesión',
                  ),
                ],
              ),
        body: isWide
            ? Row(
                children: [
                  _buildDesktopSidebar(cuentaPrincipal),
                  Expanded(
                    child: Column(
                      children: [
                        _buildDesktopTopBar(cuentaPrincipal),
                        Expanded(child: _buildSelectedBody()),
                      ],
                    ),
                  ),
                ],
              )
            : _buildSelectedBody(),
        bottomNavigationBar: isWide
            ? null
            : NavigationBar(
                selectedIndex: (_profile?.isAdmin ?? false)
                    ? _selectedIndex
                    : (_selectedIndex > 3 ? 0 : _selectedIndex),
                onDestinationSelected: (idx) {
                  ApiService.recordUserActivity();
                  setState(() {
                    if (idx != 3) _profileSecurityUnlocked = false;
                    if (idx != 4) _adminPanelUnlocked = false;
                    _selectedIndex = idx;
                  });
                },
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard_rounded),
                    label: 'Resumen',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.storefront_outlined),
                    selectedIcon: Icon(Icons.storefront_rounded),
                    label: 'Catálogo',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long_rounded),
                    label: 'Historial',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.shield_outlined),
                    selectedIcon: Icon(Icons.shield_rounded),
                    label: 'Seguridad',
                  ),
                  if (_profile?.isAdmin ?? false)
                    const NavigationDestination(
                      icon: Icon(Icons.admin_panel_settings_outlined),
                      selectedIcon: Icon(Icons.admin_panel_settings_rounded),
                      label: 'Admin',
                    ),
                ],
              ),
      ),
    );
  }

  Widget _buildDesktopSidebar(CuentaModel? cuentaPrincipal) {
    return Container(
      width: 265,
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E3A8A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Color(0xFF38BDF8),
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fintech Digital',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Pasarela GestoPago',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 30),
          _sidebarItem(0, Icons.dashboard_rounded, 'Resumen y Cuenta'),
          const SizedBox(height: 8),
          _sidebarItem(1, Icons.storefront_rounded, 'Catálogo de Productos'),
          const SizedBox(height: 8),
          _sidebarItem(2, Icons.receipt_long_rounded, 'Historial de Compras'),
          const SizedBox(height: 8),
          _sidebarItem(3, Icons.shield_rounded, 'Seguridad y Perfil'),
          if (_profile?.isAdmin ?? false) ...[
            const SizedBox(height: 8),
            _sidebarItem(4, Icons.admin_panel_settings_rounded, 'Panel Administrador'),
          ],
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified_user_rounded,
                        color: Color(0xFF4ADE80), size: 16),
                    const SizedBox(width: 6),
                    Text(
                      kIsWeb ? 'Sesión Única Web' : 'Sesión Única Móvil',
                      style: const TextStyle(
                        color: Color(0xFF4ADE80),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _profile?.correo ?? 'Usuario autenticado',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _confirmAndLogout,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFCA5A5),
              side: const BorderSide(color: Color(0xFF8B3A3A)),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Cerrar Sesión Segura'),
          ),
        ],
      ),
    );
  }

  Widget _sidebarItem(int index, IconData icon, String title) {
    final selected = _selectedIndex == index;
    return Material(
      color: selected ? Colors.white.withValues(alpha: 0.10) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          ApiService.recordUserActivity();
          setState(() {
            if (index != 3) _profileSecurityUnlocked = false;
            if (index != 4) _adminPanelUnlocked = false;
            _selectedIndex = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: Colors.white.withValues(alpha: 0.14))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: selected ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8),
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFFCBD5E1),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopTopBar(CuentaModel? cuentaPrincipal) {
    final titles = [
      'Resumen Financiero y Cuenta Digital',
      'Catálogo Oficial de Servicios y Productos GestoPago',
      'Historial de Compras y Comprobantes',
      'Seguridad 2FA, Administración de Sesión y Perfil',
      'Panel de Administración y Gestión de Fondos',
    ];
    final safeIdx = _selectedIndex < titles.length ? _selectedIndex : 0;
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              titles[safeIdx],
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cuentaPrincipal != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF16A34A),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Saldo Disponible: ${CurrencyFormatter.format(cuentaPrincipal.saldoDisponible, withMxn: true)}',
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 10),
              IconButton(
                onPressed: _loadAllData,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFF8FAFC),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.refresh_rounded, color: Color(0xFF334155), size: 20),
                tooltip: 'Actualizar información',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedBody() {
    switch (_selectedIndex) {
      case 0:
        return _buildOverviewTab();
      case 1:
        return _buildCatalogTab();
      case 2:
        return _buildHistoryTab();
      case 3:
        return _buildSecurityAndProfileTab();
      case 4:
        if (!(_profile?.isAdmin ?? false)) return _buildOverviewTab();
        if (!_adminPanelUnlocked) return _buildAdminPinGate();
        return AdminPanelView(onBalanceUpdated: _fetchProfile);
      default:
        return _buildOverviewTab();
    }
  }

  // ==================== TAB 0: RESUMEN Y CUENTA ====================
  Widget _buildOverviewTab() {
    if (_loadingProfile) {
      return const Center(child: CircularProgressIndicator());
    }
    final activeCuentas = (_profile?.cuentas ?? []).where((c) => c.activo).toList();
    final totalDisponible = activeCuentas.fold<double>(0.0, (sum, c) => sum + c.saldoDisponible);
    final totalContable = activeCuentas.fold<double>(0.0, (sum, c) => sum + c.saldo);
    final totalRetenido = activeCuentas.fold<double>(0.0, (sum, c) => sum + c.saldoRetenido);

    return RefreshIndicator(
      onRefresh: _loadAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Resumen Consolidado (sin exponer número de cuenta ni compras individuales)
                Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0F172A)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bienvenido(a), ${_profile?.nombreCompleto ?? "Cliente Fintech"}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${activeCuentas.length} ${activeCuentas.length == 1 ? "Tarjeta Digital Activa" : "Tarjetas Digitales Activas"} • Selecciona una tarjeta para ver su detalle',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 13,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.verified_user_rounded,
                                    color: Color(0xFF5EEAD4), size: 15),
                                const SizedBox(width: 6),
                                Text(
                                  kIsWeb ? 'Web Verificada (2FA)' : 'Móvil Verificado (2FA)',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      const Text(
                        'SALDO TOTAL CONSOLIDADO',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        CurrencyFormatter.format(totalDisponible, withMxn: true),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 14,
                        runSpacing: 10,
                        children: [
                          _balanceMiniPill(
                            'Saldo Total Contable',
                            CurrencyFormatter.format(totalContable),
                          ),
                          _balanceMiniPill(
                            'En Retención GestoPago',
                            CurrencyFormatter.format(totalRetenido),
                          ),
                          _balanceMiniPill(
                            'Tarjetas Activas',
                            '${activeCuentas.length} de 5',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                _buildMyCardsSection(activeCuentas),
                const SizedBox(height: 32),
                const Text(
                  'Accesos Rápidos al Catálogo GestoPago',
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final quickItems = [
                      (
                        'Recargas Telefónicas',
                        'Telcel, Movistar, AT&T, Bait',
                        Icons.phone_iphone_rounded,
                        const Color(0xFF1E3A8A),
                      ),
                      (
                        'Paquetes de Datos',
                        'Internet Amigo, eSIM, Roaming',
                        Icons.wifi_tethering_rounded,
                        const Color(0xFF0284C7),
                      ),
                      (
                        'Servicios y Recibos',
                        'Agua, Luz, Gas, Telecom',
                        Icons.receipt_long_rounded,
                        const Color(0xFF0F766E),
                      ),
                      (
                        'Pines y Entretenimiento',
                        'Amazon, Streaming, Gaming',
                        Icons.card_giftcard_rounded,
                        const Color(0xFFB45309),
                      ),
                    ];
                    final cols = constraints.maxWidth >= 900
                        ? 4
                        : (constraints.maxWidth >= 520 ? 2 : 1);
                    const spacing = 14.0;
                    final rows = <Widget>[];
                    for (int i = 0; i < quickItems.length; i += cols) {
                      final slice = quickItems.skip(i).take(cols).toList();
                      rows.add(
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (int j = 0; j < slice.length; j++) ...[
                                if (j > 0) const SizedBox(width: spacing),
                                Expanded(
                                  child: _quickCategoryCard(
                                    slice[j].$1,
                                    slice[j].$2,
                                    slice[j].$3,
                                    slice[j].$4,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                      if (i + cols < quickItems.length) {
                        rows.add(const SizedBox(height: spacing));
                      }
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: rows,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMyCardsSection(List<CuentaModel> cuentas) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mis Tarjetas',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Selecciona una tarjeta para ver su número de cuenta y compras.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: cuentas.length >= 5 ? null : _openCreateCardScreen,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.add_card_rounded, size: 18),
              label: Text(
                cuentas.length >= 5 ? 'Límite alcanzado (5)' : '+ Nueva Tarjeta',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (cuentas.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.credit_card_off_outlined, size: 42, color: Color(0xFF94A3B8)),
                  const SizedBox(height: 10),
                  const Text(
                    'Aún no tienes tarjetas activas.',
                    style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _openCreateCardScreen,
                    icon: const Icon(Icons.add_card_rounded),
                    label: const Text('Crear mi primera tarjeta'),
                  ),
                ],
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 3
                  : (constraints.maxWidth >= 560 ? 2 : 1);
              const spacing = 14.0;
              final rows = <Widget>[];
              for (int i = 0; i < cuentas.length; i += cols) {
                final slice = cuentas.skip(i).take(cols).toList();
                rows.add(
                  Row(
                    children: [
                      for (int j = 0; j < slice.length; j++) ...[
                        if (j > 0) const SizedBox(width: spacing),
                        Expanded(
                          child: _buildSelectableCardTile(
                            slice[j],
                            i + j + 1,
                          ),
                        ),
                      ],
                      if (slice.length < cols)
                        for (int k = 0; k < cols - slice.length; k++) ...[
                          const SizedBox(width: spacing),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                    ],
                  ),
                );
                if (i + cols < cuentas.length) {
                  rows.add(const SizedBox(height: spacing));
                }
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
      ],
    );
  }

  Widget _buildSelectableCardTile(CuentaModel cuenta, int cardIndex) {
    final cleanNum = cuenta.numeroCuenta.trim();
    final last4 = cleanNum.length >= 4
        ? cleanNum.substring(cleanNum.length - 4)
        : cleanNum;
    final gradientColors = cardIndex.isOdd
        ? const [Color(0xFF0F172A), Color(0xFF1E3A8A)]
        : const [Color(0xFF064E3B), Color(0xFF0F766E)];

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openCardDetailScreen(cuenta, cardIndex),
      child: Ink(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.14),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Tarjeta Digital #$cardIndex',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'ACTIVA',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '•••• $last4',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 15,
                letterSpacing: 2.2,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              CurrencyFormatter.format(cuenta.saldoDisponible, withMxn: true),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Ver cuenta y compras',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _balanceMiniPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickCategoryCard(
    String category,
    String subtitle,
    IconData icon,
    Color color,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            ApiService.recordUserActivity();
            setState(() {
              _selectedCategory = category;
              _selectedIndex = 1;
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 1: CATÁLOGO DE PRODUCTOS ====================
  Widget _buildCatalogTab() {
    final cleanQuery = SecurityValidators.sanitize(_searchQuery).toLowerCase();
    final filtered = _products.where((p) {
      if (_onlyAvailableProducts && !p.isAvailableForPurchase) return false;
      if (_selectedCategory != 'Todos' && p.categoria != _selectedCategory) {
        return false;
      }
      if (cleanQuery.isNotEmpty) {
        final matchServicio = p.servicio.toLowerCase().contains(cleanQuery);
        final matchProducto = p.producto.toLowerCase().contains(cleanQuery);
        final matchLegend = (p.legend ?? '').toLowerCase().contains(cleanQuery);
        final matchId = p.idProducto.toString() == cleanQuery;
        return matchServicio || matchProducto || matchLegend || matchId;
      }
      return true;
    }).toList();

    final totalCatalogPages =
        filtered.isEmpty ? 1 : (filtered.length / _catalogPageSize).ceil();
    final safeCatalogPage = _catalogPage.clamp(1, totalCatalogPages);
    final catalogStart = (safeCatalogPage - 1) * _catalogPageSize;
    final pagedProducts =
        filtered.skip(catalogStart).take(_catalogPageSize).toList();
    final catalogFrom = filtered.isEmpty ? 0 : catalogStart + 1;
    final catalogTo = catalogStart + pagedProducts.length;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    maxLength: 80,
                    inputFormatters: [
                      SecurityValidators.safeSearchFormatter,
                      LengthLimitingTextInputFormatter(80),
                    ],
                    onChanged: (v) => setState(() {
                      _searchQuery = SecurityValidators.sanitize(v);
                      _catalogPage = 1;
                    }),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText:
                          'Buscar por compañía, servicio o producto (ej. Telcel, Amazon, Agua, 100)...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () => setState(() {
                                _searchQuery = '';
                                _catalogPage = 1;
                              }),
                              icon: const Icon(Icons.clear_rounded),
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ..._categories.map(
                          (cat) {
                            final isSelected = _selectedCategory == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  cat,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                    color: isSelected ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                selected: isSelected,
                                selectedColor: const Color(0xFF0F172A),
                                backgroundColor: Colors.white,
                                checkmarkColor: Colors.white,
                                onSelected: (_) => setState(() {
                                  _selectedCategory = cat;
                                  _catalogPage = 1;
                                }),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: Text(
                            'Solo disponibles para compra',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _onlyAvailableProducts ? FontWeight.w600 : FontWeight.w500,
                              color: _onlyAvailableProducts ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          selected: _onlyAvailableProducts,
                          selectedColor: const Color(0xFF0F172A),
                          backgroundColor: Colors.white,
                          checkmarkColor: Colors.white,
                          onSelected: (v) => setState(() {
                            _onlyAvailableProducts = v;
                            _catalogPage = 1;
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _loadingCatalog
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.search_off_rounded,
                              size: 56, color: Color(0xFF94A3B8)),
                          const SizedBox(height: 12),
                          const Text(
                            'No se encontraron productos con los filtros seleccionados.',
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 15),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () {
                              setState(() {
                                _searchQuery = '';
                                _selectedCategory = 'Todos';
                                _catalogPage = 1;
                              });
                            },
                            child: const Text('Restablecer filtros'),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1120),
                              child: GridView.builder(
                                padding: const EdgeInsets.all(20),
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 340,
                                  mainAxisExtent: 235,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                ),
                                itemCount: pagedProducts.length,
                                itemBuilder: (ctx, i) =>
                                    _buildProductCard(pagedProducts[i]),
                              ),
                            ),
                          ),
                        ),
                        if (totalCatalogPages > 1)
                          _buildPaginationBar(
                            currentPage: safeCatalogPage,
                            totalPages: totalCatalogPages,
                            summaryText:
                                'Mostrando $catalogFrom–$catalogTo de ${filtered.length} productos',
                            onPageChanged: (p) =>
                                setState(() => _catalogPage = p),
                          ),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildProductCard(GestoPagoProductModel p) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showProductDetailSheet(p),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Monograma(
                      idServicio: p.idServicio,
                      nombre: p.servicio,
                      size: 46,
                      borderRadius: 12,
                      accentColor: p.brandColor,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.servicio,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.producto,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Text(
                    p.descripcionDetallada,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF64748B),
                      height: 1.4,
                    ),
                  ),
                ),
                const Divider(height: 18, color: Color(0xFFF1F5F9)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.isFixedAmount ? 'PRECIO FIJO' : 'PAGO DE SERVICIO',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              p.precio > 0
                                  ? CurrencyFormatter.format(p.precio, withMxn: true)
                                  : 'Monto Libre',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: p.isAvailableForPurchase
                          ? () => _openPurchaseModal(p)
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 15),
                      label: const Text(
                        'Comprar',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 2: HISTORIAL DE COMPRAS ====================
  Widget _buildHistoryTab() {
    final displayed = _onlySuccessfulPurchases
        ? _transactions.where((t) => t.isSucceeded).toList()
        : _transactions;
    final totalHistoryPages =
        displayed.isEmpty ? 1 : (displayed.length / _historyPageSize).ceil();
    final safeHistoryPage = _historyPage.clamp(1, totalHistoryPages);
    final historyStart = (safeHistoryPage - 1) * _historyPageSize;
    final pagedHistory =
        displayed.skip(historyStart).take(_historyPageSize).toList();
    final historyFrom = displayed.isEmpty ? 0 : historyStart + 1;
    final historyTo = historyStart + pagedHistory.length;

    return RefreshIndicator(
      onRefresh: _fetchHistory,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Mis Operaciones Registradas en GestoPago',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              displayed.isEmpty
                                  ? 'Mostrando 0 operaciones'
                                  : 'Mostrando $historyFrom–$historyTo de ${displayed.length} operaciones',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilterChip(
                              label: Text(
                                'Mostrar únicamente compras exitosas',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _onlySuccessfulPurchases
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: _onlySuccessfulPurchases
                                      ? const Color(0xFF166534)
                                      : const Color(0xFF334155),
                                ),
                              ),
                              selected: _onlySuccessfulPurchases,
                              selectedColor: const Color(0xFFDCFCE7),
                              backgroundColor: const Color(0xFFF8FAFC),
                              checkmarkColor: const Color(0xFF166534),
                              side: BorderSide(
                                color: _onlySuccessfulPurchases
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFCBD5E1),
                              ),
                              onSelected: (v) => setState(() {
                                _onlySuccessfulPurchases = v;
                                _historyPage = 1;
                              }),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: _fetchHistory,
                              icon: const Icon(Icons.refresh_rounded),
                              tooltip: 'Actualizar historial',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_loadingHistory)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (displayed.isEmpty)
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(40),
                      child: Column(
                        children: [
                          Icon(Icons.history_toggle_off_rounded,
                              size: 52, color: Color(0xFF94A3B8)),
                          SizedBox(height: 12),
                          Text(
                            'No hay compras exitosas registradas para mostrar.',
                            style: TextStyle(
                              fontSize: 15,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  ...pagedHistory.map(_buildTransactionTile),
                  if (totalHistoryPages > 1) ...[
                    const SizedBox(height: 8),
                    _buildPaginationBar(
                      currentPage: safeHistoryPage,
                      totalPages: totalHistoryPages,
                      summaryText:
                          'Mostrando $historyFrom–$historyTo de ${displayed.length} compras',
                      onPageChanged: (p) => setState(() => _historyPage = p),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationBar({
    required int currentPage,
    required int totalPages,
    required String summaryText,
    required ValueChanged<int> onPageChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Text(
            summaryText,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: currentPage > 1
                    ? () => onPageChanged(currentPage - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                label: const Text('Anterior'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Página $currentPage de $totalPages',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: currentPage < totalPages
                    ? () => onPageChanged(currentPage + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                label: const Text('Siguiente'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(TransactionModel tx) {
    final statusColor = tx.isSucceeded
        ? const Color(0xFF166534)
        : (tx.isPending ? const Color(0xFFB45309) : const Color(0xFF991B1B));
    final statusBg = tx.isSucceeded
        ? const Color(0xFFDCFCE7)
        : (tx.isPending ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2));
    final hasValidAuth = tx.providerAuthorization != null &&
        tx.providerAuthorization!.trim().isNotEmpty &&
        tx.providerAuthorization!.trim() != '-1';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openTransactionDetailModal(tx),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Cabecera estilo card de producto: Monograma + Título completo + Estado
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Monograma(
                          idServicio: tx.idServicio,
                          nombre: tx.servicioNombre ?? tx.displayTitle,
                          size: 46,
                          borderRadius: 12,
                          accentColor: statusColor,
                        ),
                        Positioned(
                          right: -3,
                          bottom: -3,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.8),
                            ),
                            child: Icon(
                              tx.isSucceeded
                                  ? Icons.check_rounded
                                  : (tx.isPending
                                      ? Icons.schedule_rounded
                                      : Icons.close_rounded),
                              color: Colors.white,
                              size: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.displayTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              height: 1.25,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: statusBg,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  tx.estadoLabel,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                tx.formattedDate,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Datos clave en franja limpia
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      Text(
                        'Folio UPC: ${tx.upc}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF475569),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hasValidAuth)
                        Text(
                          'Aut: ${tx.providerAuthorization}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF475569),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 12),
                // Pie estilo card de producto: Importe a la izquierda + botón Ver detalle a la derecha
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'IMPORTE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          CurrencyFormatter.format(tx.monto, withMxn: true),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ver detalle',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: Color(0xFF0F172A),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 3 y 4: BLOQUEO CON PIN O GOOGLE AUTHENTICATOR ====================
  Future<void> _verifyProfileAccessPin() async {
    final code = _profilePinCtrl.text.trim();
    final err = SecurityValidators.validate2faOrPin(code, onlyFourDigits: false);
    if (err != null) {
      setState(() => _profilePinError = err);
      return;
    }
    setState(() {
      _verifyingProfilePin = true;
      _profilePinError = null;
    });
    final res = await ApiService.verificarPin(code);
    if (!mounted) return;
    if (res.success) {
      setState(() {
        _verifyingProfilePin = false;
        _profileSecurityUnlocked = true;
        _profilePinCtrl.clear();
      });
    } else {
      setState(() {
        _verifyingProfilePin = false;
        _profilePinError = res.message;
      });
    }
  }

  Future<void> _verifyAdminAccessPin() async {
    final code = _adminPinCtrl.text.trim();
    final err = SecurityValidators.validate2faOrPin(code, onlyFourDigits: false);
    if (err != null) {
      setState(() => _adminPinError = err);
      return;
    }
    setState(() {
      _verifyingAdminPin = true;
      _adminPinError = null;
    });
    final res = await ApiService.verificarPin(code);
    if (!mounted) return;
    if (res.success) {
      setState(() {
        _verifyingAdminPin = false;
        _adminPanelUnlocked = true;
        _adminPinCtrl.clear();
      });
    } else {
      setState(() {
        _verifyingAdminPin = false;
        _adminPinError = res.message;
      });
    }
  }

  Widget _buildProfilePinGate() {
    return _buildSecurityCodeGate(
      icon: Icons.lock_outline_rounded,
      title: 'Acceso a Seguridad y Perfil',
      subtitle:
          'Ingresa tu PIN de seguridad (4 dígitos) o tu código de Google Authenticator (6 dígitos) para consultar o modificar tus datos personales y credenciales.',
      controller: _profilePinCtrl,
      verifying: _verifyingProfilePin,
      errorText: _profilePinError,
      buttonLabel: 'Desbloquear Seguridad y Perfil',
      onSubmit: _verifyProfileAccessPin,
    );
  }

  Widget _buildAdminPinGate() {
    return _buildSecurityCodeGate(
      icon: Icons.admin_panel_settings_outlined,
      title: 'Acceso al Panel Administrador',
      subtitle:
          'Por seguridad, ingresa tu PIN de administrador (4 dígitos) o tu código de Google Authenticator (6 dígitos) para gestionar fondos de usuarios.',
      controller: _adminPinCtrl,
      verifying: _verifyingAdminPin,
      errorText: _adminPinError,
      buttonLabel: 'Desbloquear Panel Administrador',
      onSubmit: _verifyAdminAccessPin,
    );
  }

  Widget _buildSecurityCodeGate({
    required IconData icon,
    required String title,
    required String subtitle,
    required TextEditingController controller,
    required bool verifying,
    required String? errorText,
    required String buttonLabel,
    required VoidCallback onSubmit,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, color: Colors.white, size: 28),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5, color: Color(0xFF64748B), height: 1.45),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: controller,
                  obscureText: true,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontSize: 24,
                    letterSpacing: 6,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onSubmitted: (_) => verifying ? null : onSubmit(),
                  decoration: InputDecoration(
                    labelText: 'PIN (4 dígitos) o Google Authenticator (6 dígitos)',
                    floatingLabelAlignment: FloatingLabelAlignment.center,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      errorText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: verifying ? null : onSubmit,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: verifying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_open_rounded, size: 18),
                  label: Text(
                    verifying ? 'Verificando código...' : buttonLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _profileInfoTile(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Icon(icon, size: 18, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityAndProfileTab() {
    if (!_profileSecurityUnlocked) {
      return _buildProfilePinGate();
    }

    final pinCtrl = _newPinCtrl;
    final passActualCtrl = _passActualCtrl;
    final passNuevaCtrl = _passNuevaCtrl;
    final passConfirmCtrl = _passConfirmCtrl;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 640;
              final infoItems = [
                ('Nombre Completo', _profile?.nombreCompleto ?? 'N/A', Icons.person_outline_rounded),
                ('Correo Autenticado', _profile?.correo ?? 'N/A', Icons.email_outlined),
                ('Teléfono Móvil', _profile?.telefonoMovil ?? 'N/A', Icons.phone_android_rounded),
                ('RFC', _profile?.rfc ?? 'N/A', Icons.assignment_ind_outlined),
                ('CURP', _profile?.curp ?? 'N/A', Icons.fingerprint_rounded),
                (
                  'Sesión Activa',
                  'Única (${kIsWeb ? "Web" : "App Móvil"})',
                  Icons.devices_rounded,
                ),
              ];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Encabezado del perfil con botón de bloqueo
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F172A),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.verified_user_outlined,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Información del Titular',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      '2FA activo con Google Authenticator y PIN criptográfico',
                                      style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            OutlinedButton.icon(
                              onPressed: () => setState(() => _profileSecurityUnlocked = false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F172A),
                                side: const BorderSide(color: Color(0xFFCBD5E1)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.lock_outline_rounded, size: 16),
                              label: const Text('Bloquear', style: TextStyle(fontSize: 12.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        if (isNarrow)
                          Column(
                            children: [
                              for (int i = 0; i < infoItems.length; i++) ...[
                                _profileInfoTile(infoItems[i].$1, infoItems[i].$2, infoItems[i].$3),
                                if (i < infoItems.length - 1) const SizedBox(height: 12),
                              ],
                            ],
                          )
                        else
                          Column(
                            children: [
                              for (int i = 0; i < infoItems.length; i += 2) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: _profileInfoTile(
                                        infoItems[i].$1,
                                        infoItems[i].$2,
                                        infoItems[i].$3,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: i + 1 < infoItems.length
                                          ? _profileInfoTile(
                                              infoItems[i + 1].$1,
                                              infoItems[i + 1].$2,
                                              infoItems[i + 1].$3,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                                if (i + 2 < infoItems.length) const SizedBox(height: 14),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Actualizar PIN
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Actualizar PIN de Seguridad (4 dígitos)',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Solicitado al abrir Seguridad y Perfil y antes de autorizar compras en GestoPago.',
                          style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: isNarrow ? double.infinity : 280,
                              child: TextField(
                                controller: pinCtrl,
                                obscureText: true,
                                maxLength: 4,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: InputDecoration(
                                  labelText: 'Nuevo PIN de 4 dígitos',
                                  counterText: '',
                                  prefixIcon: const Icon(Icons.pin_outlined),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: () async {
                                final err = SecurityValidators.validate2faOrPin(
                                  pinCtrl.text,
                                  onlyFourDigits: true,
                                );
                                if (err != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(err),
                                      backgroundColor: const Color(0xFF8B3A3A),
                                    ),
                                  );
                                  return;
                                }
                                final messenger = ScaffoldMessenger.of(context);
                                final res = await ApiService.actualizarPin(pinCtrl.text);
                                if (!mounted) return;
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(res.message),
                                    backgroundColor: res.success
                                        ? const Color(0xFF236B51)
                                        : const Color(0xFF8B3A3A),
                                  ),
                                );
                                if (res.success) {
                                  pinCtrl.clear();
                                }
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0F172A),
                                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.save_outlined, size: 18),
                              label: const Text('Actualizar PIN'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Cambiar Contraseña
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Cambiar Contraseña de Acceso',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Debe contener entre 8 y 13 caracteres, sin espacios, con mayúscula, minúscula, número y símbolo.',
                          style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            SizedBox(
                              width: isNarrow ? double.infinity : 265,
                              child: TextField(
                                controller: passActualCtrl,
                                obscureText: _obscurePassActual,
                                decoration: InputDecoration(
                                  labelText: 'Contraseña Actual',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassActual
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: const Color(0xFF64748B),
                                    ),
                                    tooltip: _obscurePassActual ? 'Mostrar contraseña' : 'Ocultar contraseña',
                                    onPressed: () =>
                                        setState(() => _obscurePassActual = !_obscurePassActual),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: isNarrow ? double.infinity : 265,
                              child: TextField(
                                controller: passNuevaCtrl,
                                obscureText: _obscurePassNueva,
                                maxLength: 12,
                                inputFormatters: [
                                  FilteringTextInputFormatter.deny(RegExp(r'\s')),
                                  LengthLimitingTextInputFormatter(12),
                                ],
                                decoration: InputDecoration(
                                  labelText: 'Nueva Contraseña (8-12)',
                                  counterText: '',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassNueva
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: const Color(0xFF64748B),
                                    ),
                                    tooltip: _obscurePassNueva ? 'Mostrar contraseña' : 'Ocultar contraseña',
                                    onPressed: () =>
                                        setState(() => _obscurePassNueva = !_obscurePassNueva),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: isNarrow ? double.infinity : 265,
                              child: TextField(
                                controller: passConfirmCtrl,
                                obscureText: _obscurePassConfirm,
                                maxLength: 12,
                                inputFormatters: [
                                  FilteringTextInputFormatter.deny(RegExp(r'\s')),
                                  LengthLimitingTextInputFormatter(12),
                                ],
                                decoration: InputDecoration(
                                  labelText: 'Confirmar Contraseña',
                                  counterText: '',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassConfirm
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: const Color(0xFF64748B),
                                    ),
                                    tooltip: _obscurePassConfirm ? 'Mostrar contraseña' : 'Ocultar contraseña',
                                    onPressed: () =>
                                        setState(() => _obscurePassConfirm = !_obscurePassConfirm),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Align(
                          alignment: isNarrow ? Alignment.center : Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: () async {
                              if (SecurityValidators.containsInjectionAttempt(passActualCtrl.text) ||
                                  SecurityValidators.containsInjectionAttempt(passConfirmCtrl.text)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Se detectaron caracteres no permitidos por seguridad.'),
                                    backgroundColor: Color(0xFF8B3A3A),
                                  ),
                                );
                                return;
                              }
                              final err = SecurityValidators.validateStrongPassword(
                                passNuevaCtrl.text,
                              );
                              if (err != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(err),
                                    backgroundColor: const Color(0xFF8B3A3A),
                                  ),
                                );
                                return;
                              }
                              final messenger = ScaffoldMessenger.of(context);
                              final res = await ApiService.cambiarPassword(
                                passwordActual: passActualCtrl.text,
                                passwordNueva: passNuevaCtrl.text,
                                passwordConfirmacion: passConfirmCtrl.text,
                              );
                              if (!mounted) return;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(res.message),
                                  backgroundColor: res.success
                                      ? const Color(0xFF236B51)
                                      : const Color(0xFF8B3A3A),
                                ),
                              );
                              if (res.success) {
                                passActualCtrl.clear();
                                passNuevaCtrl.clear();
                                passConfirmCtrl.clear();
                              }
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF0F172A),
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.key_rounded, size: 18),
                            label: const Text('Actualizar Contraseña'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}



