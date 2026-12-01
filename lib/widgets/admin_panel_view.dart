import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account_model.dart';
import '../services/api_service.dart';
import '../utils/currency_formatter.dart';
import '../utils/security_validators.dart';

/// Panel de Administración para consultar usuarios y editar sus fondos
class AdminPanelView extends StatefulWidget {
  final VoidCallback onBalanceUpdated;

  const AdminPanelView({
    super.key,
    required this.onBalanceUpdated,
  });

  @override
  State<AdminPanelView> createState() => _AdminPanelViewState();
}

class _AdminPanelViewState extends State<AdminPanelView> {
  List<AdminUserAccountModel> _accounts = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await ApiService.adminListarCuentas();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.success && res.data != null) {
        _accounts = res.data!;
      } else {
        _error = res.message;
      }
    });
  }

  bool _isOwnAdminAccount(AdminUserAccountModel acc) {
    final currentEmail = (ApiService.currentCorreo ?? '').trim().toLowerCase();
    return currentEmail.isNotEmpty &&
        acc.correo.trim().toLowerCase() == currentEmail;
  }

  Future<void> _showEditBalanceDialog(AdminUserAccountModel acc) async {
    if (_isOwnAdminAccount(acc)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Por políticas de seguridad, no puedes modificar tus propios fondos ni datos.',
          ),
          backgroundColor: Color(0xFF991B1B),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final amountCtrl = TextEditingController(text: acc.saldo.toStringAsFixed(2));
    String operacion = 'SET';
    bool saving = false;
    String? localError;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  color: const Color(0xFF0F172A),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Editar Fondo de Cuenta',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${acc.nombreCompleto} • ${acc.numeroCuenta}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 13,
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
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Saldo actual:',
                              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                            ),
                            Text(
                              CurrencyFormatter.format(acc.saldo, withMxn: true),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'SET',
                            icon: Icon(Icons.edit_rounded, size: 16),
                            label: Text('Saldo exacto'),
                          ),
                          ButtonSegment(
                            value: 'ADD',
                            icon: Icon(Icons.add_circle_outline_rounded, size: 16),
                            label: Text('Abonar fondo'),
                          ),
                        ],
                        selected: {operacion},
                        onSelectionChanged: saving
                            ? null
                            : (sel) {
                                setDialogState(() {
                                  operacion = sel.first;
                                  localError = null;
                                  amountCtrl.text =
                                      operacion == 'SET' ? acc.saldo.toStringAsFixed(2) : '';
                                });
                              },
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: amountCtrl,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        decoration: InputDecoration(
                          labelText: operacion == 'SET'
                              ? 'Nuevo saldo total (MXN)'
                              : 'Monto a abonar (MXN)',
                          hintText: 'Ej. 500.00',
                          prefixIcon: const Icon(Icons.attach_money_rounded),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      if (localError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          localError!,
                          style: const TextStyle(
                            color: Color(0xFF991B1B),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F172A),
                                side: const BorderSide(color: Color(0xFFCBD5E1)),
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Cancelar', textAlign: TextAlign.center),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final err = SecurityValidators.validateAmount(
                                        amountCtrl.text,
                                        allowZero: operacion == 'SET',
                                      );
                                      if (err != null) {
                                        setDialogState(() => localError = err);
                                        return;
                                      }
                                      final parsed = double.parse(
                                        amountCtrl.text.replaceAll(',', '').trim(),
                                      );
                                      setDialogState(() {
                                        saving = true;
                                        localError = null;
                                      });
                                      final res = await ApiService.adminActualizarSaldo(
                                        numeroCuenta: acc.numeroCuenta,
                                        monto: parsed,
                                        operacion: operacion,
                                      );
                                      if (!ctx.mounted) return;
                                      if (res.success) {
                                        Navigator.of(ctx).pop(true);
                                      } else {
                                        setDialogState(() {
                                          saving = false;
                                          localError = res.message;
                                        });
                                      }
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0F172A),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Guardar Fondo',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontWeight: FontWeight.w600),
                                    ),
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
      ),
    );

    amountCtrl.dispose();

    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Fondo de ${acc.nombreCompleto} actualizado correctamente.'),
          backgroundColor: const Color(0xFF166534),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadAccounts();
      widget.onBalanceUpdated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cleanQ = SecurityValidators.sanitize(_query).toLowerCase();
    final filtered = _accounts.where((a) {
      if (cleanQ.isEmpty) return true;
      return a.nombreCompleto.toLowerCase().contains(cleanQ) ||
          a.correo.toLowerCase().contains(cleanQ) ||
          a.numeroCuenta.toLowerCase().contains(cleanQ);
    }).toList();

    final totalSaldo = _accounts.fold<double>(0.0, (sum, a) => sum + a.saldo);

    return RefreshIndicator(
      onRefresh: _loadAccounts,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1020),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Cabecera administrativa
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Administración de Fondos de Usuarios',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Consulta las cuentas registradas y asigna o abona saldo en tiempo real.',
                                style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              _kpiChip('Cuentas', '${_accounts.length}'),
                              _kpiChip(
                                'Fondo Total',
                                CurrencyFormatter.format(totalSaldo, withMxn: true),
                              ),
                              IconButton(
                                onPressed: _loadAccounts,
                                icon: const Icon(Icons.refresh_rounded),
                                tooltip: 'Actualizar cuentas',
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        maxLength: 80,
                        inputFormatters: [
                          SecurityValidators.safeSearchFormatter,
                          LengthLimitingTextInputFormatter(80),
                        ],
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'Buscar por nombre, correo o número de cuenta...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(36),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Text(
                      'No se encontraron cuentas con ese criterio.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  )
                else
                  ...filtered.map(_buildAccountCard),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kpiChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard(AdminUserAccountModel acc) {
    final isAdmin = acc.rol == 'ADMIN';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        acc.nombreCompleto,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isAdmin
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        acc.rol,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isAdmin ? Colors.white : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  acc.correo,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 2),
                Text(
                  'Cuenta: ${acc.numeroCuenta}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'SALDO DISPONIBLE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  Text(
                    CurrencyFormatter.format(acc.saldoDisponible, withMxn: true),
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  if (acc.saldoRetenido > 0)
                    Text(
                      'Retenido: ${CurrencyFormatter.format(acc.saldoRetenido)}',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFB45309)),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              if (_isOwnAdminAccount(acc))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 16, color: Color(0xFF64748B)),
                      SizedBox(width: 6),
                      Text(
                        'Tu cuenta',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: () => _showEditBalanceDialog(acc),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 17),
                  label: const Text(
                    'Editar Fondo',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
