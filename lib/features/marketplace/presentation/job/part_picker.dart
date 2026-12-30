import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../state/marketplace.dart';
import '../common/social_sheets.dart';
import '../widgets/forms.dart';

/// A car part from the list, or one that was typed.
class PartChoice {
  final String? componentId;
  final String name;
  const PartChoice(this.componentId, this.name);
}

Future<PartChoice?> pickPart(
  BuildContext context, {
  required String title,
}) async {
  final item = await pickNamedItem(
    context,
    title: title,
    load: context.read<Marketplace>().catalogue.components,
    notListed: "It's not listed, type it",
  );
  if (item == null) return null;
  if (item.id.isNotEmpty) return PartChoice(item.id, item.name);
  if (!context.mounted) return null;
  final text = await askForText(
    context,
    title: title,
    button: 'Done',
    maxLength: 200,
    maxLines: 1,
  );
  return text == null ? null : PartChoice(null, text);
}
