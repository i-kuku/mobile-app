import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ikuku/features/Inventory/provider/inventory_provider.dart';
import 'package:ikuku/theme/app_theme.dart';
import 'package:provider/provider.dart';

class RestockDialog extends StatefulWidget {
  final String itemId;
  final String itemName;
  final String unit;
  final num lastPrice;

  const RestockDialog({
    super.key,
    required this.itemId,
    required this.itemName,
    required this.unit,
    required this.lastPrice,
  });

  @override
  State<RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends State<RestockDialog> {
  final _qtyController = TextEditingController();
  late final TextEditingController _priceController = TextEditingController(
    text: widget.lastPrice > 0 ? '${widget.lastPrice}' : '',
  );
  DateTime _date = DateTime.now();
  String? _qtyError;
  String? _priceError;
  bool _busy = false;

  @override
  void dispose() {
    _qtyController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  int get _qty => int.tryParse(_qtyController.text.trim()) ?? 0;

  /// Blank price means "same as last time".
  double get _price {
    final typed = double.tryParse(_priceController.text.trim());
    return typed ?? widget.lastPrice.toDouble();
  }

  bool get _priceChanged =>
      _priceController.text.trim().isNotEmpty &&
      _price != widget.lastPrice.toDouble();

  InputDecoration _decoration(String label, {String? error, String? helper}) =>
      InputDecoration(
        labelText: label,
        errorText: error,
        helperText: helper,
        helperMaxLines: 2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    setState(() {
      _qtyError = _qty <= 0 ? 'enter_valid_quantity'.tr() : null;
      _priceError = _price <= 0 ? 'enter_valid_price'.tr() : null;
    });
    if (_qtyError != null || _priceError != null) return;

    setState(() => _busy = true);
    final provider = context.read<InventoryProvider>();
    final navigator = Navigator.of(context);
    await provider.restock(
      itemId: widget.itemId,
      date: _date,
      quantity: _qty,
      pricePerUnit: _price,
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final total = _qty * _price;
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${'restock'.tr()}: ${widget.itemName}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: CustomColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              child: InputDecorator(
                decoration: _decoration('date'.tr()),
                child: Text(DateFormat('d MMM yyyy').format(_date)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _qtyController,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: _decoration(
                '${'quantity'.tr()} (${widget.unit})',
                error: _qtyError,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: _decoration(
                '${'price_per_unit'.tr()} (KSh) - ${'optional'.tr()}',
                error: _priceError,
                helper: _priceChanged
                    ? 'new_price_note'.tr()
                    : 'same_price_note'.tr(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${'total_cost'.tr()}: KSh ${total.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CustomColors.text,
                      side: BorderSide(color: Colors.orange.shade400),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text('cancel'.tr().toUpperCase()),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: CustomColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text('restock'.tr()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}