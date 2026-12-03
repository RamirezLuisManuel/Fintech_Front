import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account_model.dart';
import '../models/transaction_model.dart';
import '../services/api_service.dart';
import '../utils/currency_formatter.dart';
import 'transaction_detail_screen.dart';

class CardDetailScreen extends StatefulWidget {
  final CuentaModel cuenta;
  final int cardIndex;
  final String holderName;
  final List<TransactionModel> allTransactions;
  final int totalActiveCards;

  const CardDetailScreen({
    super.key,
    required this.cuenta,
    required this.cardIndex,
    required this.holderName,
    required this.allTransactions,
    required this.totalActiveCards,
  });

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

class _CardDetailScreenState extends State<CardDetailScreen> {
  static const int _pageSize = 10;
  bool _showFullNumber = false;
  bool _onlySucceeded = false;
  bool _deactivating = false;
  int _currentPage = 1;

  List<TransactionModel> get _cardTransactions {
    final matching = widget.allTransactions.where((tx) {
      return (tx.numeroCuenta ?? '').trim() == widget.cuenta.numeroCuenta.trim();
    }).toList();
    if (_onlySucceeded) {
      return matching.where((tx) => tx.isSucceeded).toList();
    }
    return matching;
  }

  String _maskedAccount(String num) {
    final clean = num.trim();
    if (clean.length <= 4) return clean;
    return '•••• ••${clean.substring(clean.length - 4)}';
  }

  Future<void> _confirmDeactivate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Dar de baja tarjeta'),
        content: Text(
          '¿Deseas desactivar la Tarjeta Digital #${widget.cardIndex} (${_maskedAccount(widget.cuenta.numeroCuenta)})? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF991B1B)),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deactivating = true);
    final res = await ApiService.darDeBajaCuenta(widget.cuenta.numeroCuenta);
    if (!mounted) return;
    setState(() => _deactivating = false);

    if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: const Color(0xFF166534),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop('refresh');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: const Color(0xFF991B1B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cuenta;
    final txs = _cardTransactions;
    final totalPages = txs.isEmpty ? 1 : (txs.length / _pageSize).ceil();
    final safePage = _currentPage.clamp(1, totalPages);
    final startIdx = (safePage - 1) * _pageSize;
    final pagedTxs = txs.skip(startIdx).take(_pageSize).toList();
    final canDeactivate = widget.totalActiveCards > 1 &&
        c.saldo <= 0.001 &&
        c.saldoRetenido <= 0.001;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: Text(
          'Tarjeta Digital #${widget.cardIndex}',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Tarjeta visual interactiva con número de cuenta
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: widget.cardIndex.isOdd
                            ? const [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF1E293B)]
                            : const [Color(0xFF064E3B), Color(0xFF0F766E), Color(0xFF0F172A)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.22),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'TARJETA DIGITAL #${widget.cardIndex} • ACTIVA',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: _showFullNumber
                                  ? 'Ocultar número de cuenta'
                                  : 'Mostrar número de cuenta',
                              icon: Icon(
                                _showFullNumber
                                    ? Icons.visibility_off_rounded
                                    : Icons.visibility_rounded,
                                color: Colors.white,
                              ),
                              onPressed: () =>
                                  setState(() => _showFullNumber = !_showFullNumber),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'SALDO DISPONIBLE',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          CurrencyFormatter.format(c.saldoDisponible, withMxn: true),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (c.saldoRetenido > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Saldo retenido: ${CurrencyFormatter.format(c.saldoRetenido, withMxn: true)}',
                            style: const TextStyle(
                              color: Color(0xFFFDE68A),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        const Text(
                          'NÚMERO DE CUENTA',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 10.5,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _showFullNumber
                                    ? c.numeroCuenta
                                    : _maskedAccount(c.numeroCuenta),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2.2,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                            if (_showFullNumber)
                              IconButton(
                                tooltip: 'Copiar número de cuenta',
                                icon: const Icon(Icons.copy_rounded, color: Colors.white, size: 18),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: c.numeroCuenta));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Número de cuenta copiado'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'TITULAR: ${widget.holderName.toUpperCase()}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Acciones de esta tarjeta
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).pop('pay:${c.numeroCuenta}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1E3A8A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text(
                          'Pagar / Comprar con esta tarjeta',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (canDeactivate)
                        OutlinedButton.icon(
                          onPressed: _deactivating ? null : _confirmDeactivate,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF991B1B),
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          icon: _deactivating
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.delete_outline_rounded, size: 18),
                          label: const Text('Dar de baja tarjeta'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Compras filtradas por esta tarjeta
                  Container(
                    padding: const EdgeInsets.all(20),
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
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            Text(
                              'Compras de esta tarjeta (${txs.length})',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            FilterChip(
                              label: Text(
                                'Solo exitosas',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _onlySucceeded
                                      ? const Color(0xFF166534)
                                      : const Color(0xFF334155),
                                ),
                              ),
                              selected: _onlySucceeded,
                              selectedColor: const Color(0xFFDCFCE7),
                              backgroundColor: const Color(0xFFF8FAFC),
                              checkmarkColor: const Color(0xFF166534),
                              side: BorderSide(
                                color: _onlySucceeded
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFCBD5E1),
                              ),
                              onSelected: (v) => setState(() {
                                _onlySucceeded = v;
                                _currentPage = 1;
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (txs.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Column(
                              children: [
                                Icon(Icons.receipt_long_outlined, size: 36, color: Color(0xFF94A3B8)),
                                SizedBox(height: 8),
                                Text(
                                  'Aún no hay compras registradas con esta tarjeta.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13.5, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: pagedTxs.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (context, idx) {
                              final tx = pagedTxs[idx];
                              final statusColor = tx.isSucceeded
                                  ? const Color(0xFF166534)
                                  : (tx.isFailed ? const Color(0xFF991B1B) : const Color(0xFFB45309));
                              final statusBg = tx.isSucceeded
                                  ? const Color(0xFFDCFCE7)
                                  : (tx.isFailed ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7));
                              return Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => TransactionDetailScreen(transaction: tx),
                                        ),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              CircleAvatar(
                                                radius: 19,
                                                backgroundColor: statusBg,
                                                child: Icon(
                                                  tx.isSucceeded
                                                      ? Icons.check_circle_outline_rounded
                                                      : (tx.isFailed
                                                          ? Icons.cancel_outlined
                                                          : Icons.hourglass_top_rounded),
                                                  color: statusColor,
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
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
                                                        fontSize: 14,
                                                        height: 1.25,
                                                        color: Color(0xFF0F172A),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 5),
                                                    Wrap(
                                                      spacing: 8,
                                                      runSpacing: 4,
                                                      crossAxisAlignment: WrapCrossAlignment.center,
                                                      children: [
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 2,
                                                          ),
                                                          decoration: BoxDecoration(
                                                            color: statusBg,
                                                            borderRadius: BorderRadius.circular(999),
                                                          ),
                                                          child: Text(
                                                            tx.estadoLabel,
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight: FontWeight.w700,
                                                              color: statusColor,
                                                            ),
                                                          ),
                                                        ),
                                                        Text(
                                                          tx.formattedDate,
                                                          style: const TextStyle(
                                                            fontSize: 11.5,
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
                                          const SizedBox(height: 10),
                                          const Divider(height: 1, color: Color(0xFFE2E8F0)),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                CurrencyFormatter.format(tx.monto, withMxn: true),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15,
                                                  color: Color(0xFF0F172A),
                                                ),
                                              ),
                                              const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'Ver detalle',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF334155),
                                                    ),
                                                  ),
                                                  SizedBox(width: 2),
                                                  Icon(
                                                    Icons.chevron_right_rounded,
                                                    size: 16,
                                                    color: Color(0xFF64748B),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          if (totalPages > 1) ...[
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: safePage > 1
                                      ? () => setState(() => _currentPage = safePage - 1)
                                      : null,
                                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                                  label: const Text('Anterior'),
                                ),
                                Text(
                                  'Página $safePage de $totalPages',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: safePage < totalPages
                                      ? () => setState(() => _currentPage = safePage + 1)
                                      : null,
                                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                                  label: const Text('Siguiente'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
