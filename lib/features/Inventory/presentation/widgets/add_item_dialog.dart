import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ikuku/features/Inventory/model/inventoryitem.dart';
import 'package:ikuku/features/Inventory/provider/inventory_provider.dart';
import 'package:ikuku/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

void addItemDialog(
  BuildContext context,
  String category, {
  InventoryItem? itemToEdit,
}) {
  showDialog(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SizedBox(
        width: MediaQuery.of(context).size.width * 1.0,
        height: 650,
        child: AddItemForm(category: category, itemToEdit: itemToEdit),
      ),
    ),
  );
}

class AddItemForm extends StatefulWidget {
  final String category;
  final InventoryItem? itemToEdit;

  const AddItemForm({super.key, required this.category, this.itemToEdit});

  @override
  State<AddItemForm> createState() => _AddItemFormState();
}

class _AddItemFormState extends State<AddItemForm> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _quantityController;
  late TextEditingController _priceController;
  String? _selectedUnit = "Kg";

  bool get _isEditing => widget.itemToEdit != null;

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(
      text: widget.itemToEdit?.name ?? "",
    );
    _quantityController = TextEditingController(
      text: widget.itemToEdit?.quantity.toString() ?? "",
    );
    _priceController = TextEditingController(
      text: widget.itemToEdit?.price.toString() ?? "",
    );

    _selectedUnit = widget.itemToEdit?.unit ?? "Kg";
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    super.dispose();
  }

    Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';
    final editing = widget.itemToEdit;
    final quantity = int.tryParse(_quantityController.text.trim()) ?? 0;
    final price = double.tryParse(_priceController.text.trim()) ?? 0;
    final provider = context.read<InventoryProvider>();
    final navigator = GoRouter.of(context);

     if (editing != null) {
      await provider.updateInventoryItem(
        InventoryItem(
          id: editing.id,
          name: _nameController.text.trim(),
          quantity: editing.quantity,
          unit: _selectedUnit ?? "Kg",
          price: editing.price,
          category: widget.category,
          userId: currentUserId,
          addedOn: editing.addedOn,
        ),
      );
      final ok = await provider.correctItem(
        itemId: editing.id,
        newQuantity: quantity,
        newPrice: price,
      );
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('cannot_reduce_that_much'.tr())),
          );
        }
        return; 
      }
    } else {
      await provider.addInventoryItem(
        InventoryItem(
          id: const Uuid().v4(),
          name: _nameController.text.trim(),
          quantity: quantity,
          unit: _selectedUnit ?? "Kg",
          price: price,
          category: widget.category,
          userId: currentUserId,
          addedOn: DateTime.now(),
        ),
      );
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 28, vertical: 30),
          child: Text(
            _isEditing
                ? "edit_${widget.category}".tr()
                : "add_${widget.category}_to_store".tr(),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w400,
              fontSize: 20,
              color: CustomColors.text,
            ),
          ),
        ),
        Expanded(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildLabel("name_of_item".tr()),
                _buildTextField(_nameController),

                _buildLabel("quantity".tr()),
                _buildTextField(_quantityController, isNumber: true),

                _buildLabel("unit".tr()),
                DropdownButtonFormField<String>(
                  initialValue: _selectedUnit,
                  decoration: _inputDecoration(),
                  icon: const Icon(Icons.keyboard_arrow_down),
                  items: ['Kg', 'L', 'g', 'bags']
                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: (val) => setState(() => _selectedUnit = val!),
                ),
                SizedBox(height: 16),
                _buildLabel("price_per_unit".tr()),
                _buildTextField(
                  _priceController,
                  isNumber: true,

                  validator: (v) => (double.tryParse(v ?? '') ?? 0) > 0
                      ? null
                      : "enter_valid_price".tr(),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CustomColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _save,
                  child: Text(
                    _isEditing ? "update".tr() : "add_item".tr(),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.white,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    context.pop();
                  },
                  style: ElevatedButton.styleFrom(
                    side: BorderSide(color: CustomColors.secondary),
                    padding: EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: Text(
                    "cancel".tr(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge!.copyWith(color: CustomColors.text),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: CustomColors.text,
          fontSize: 18,
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller, {
    bool isNumber = false,
    bool readOnly = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        readOnly: readOnly,
        enabled: !readOnly,
        keyboardType: isNumber ? TextInputType.number : TextInputType.text,
        decoration: _inputDecoration(),
        validator:
            validator ??
            (value) {
              if (value == null || value.trim().isEmpty) {
                return "field_required".tr();
              }
              return null;
            },
      ),
    );
  }

  InputDecoration _inputDecoration() {
    return InputDecoration(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: Colors.grey.shade600),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: Colors.grey.shade400),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: CustomColors.primary),
      ),
    );
  }
}
