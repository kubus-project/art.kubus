import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_sheet.dart';
import '../forms/kubus_form.dart';
import '../kubus_button.dart';

/// Asks for the price of an offer. Answers with the typed price once it is a
/// number above zero, or null when the person leaves.
Future<String?> showEditionOfferSheet({
  required BuildContext context,
  required String editionName,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showKubusSheet<String>(
    context: context,
    title: l10n.marketplaceListNftForSaleTitle,
    builder: (_) => _OfferForm(editionName: editionName),
  );
}

class _OfferForm extends StatefulWidget {
  const _OfferForm({required this.editionName});

  final String editionName;

  @override
  State<_OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<_OfferForm> {
  final TextEditingController _price = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  bool get _valid {
    final price = double.tryParse(_price.text.trim());
    return price != null && price > 0;
  }

  void _validate(String raw) {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _error = raw.trim().isEmpty
          ? l10n.marketplacePriceRequiredError
          : _valid
              ? null
              : l10n.marketplacePriceInvalidError;
    });
  }

  void _submit() {
    _validate(_price.text);
    if (_valid) Navigator.of(context).pop(_price.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        KubusFamilyBrandText(
          l10n.marketplaceListingDialogDescription(widget.editionName),
          style: KubusFamilyType.of(context).body,
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusFormTextField(
          flat: true,
          label: l10n.marketplacePriceKub8Label,
          controller: _price,
          errorText: _error,
          textInputAction: TextInputAction.done,
          // The same characters as before: the parser decides, not a filter.
          inputFormatters: const [],
          kind: KubusFieldKind.currency,
          onChanged: _validate,
          onFieldSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          isFullWidth: true,
          onPressed: _valid ? _submit : null,
          label: l10n.marketplaceListForSaleButton,
        ),
      ],
    );
  }
}
