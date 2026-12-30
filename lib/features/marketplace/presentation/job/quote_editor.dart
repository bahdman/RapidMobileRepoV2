import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/json.dart';
import '../../data/models/service_request.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'job_cubit.dart';
import 'part_picker.dart';

class _Line {
  final bool isPart;
  final String? componentId;
  final String description;
  final double quantity;
  final double unitPrice;
  final int? condition;

  const _Line({
    required this.isPart,
    this.componentId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    this.condition,
  });

  double get amount => quantity * unitPrice;

  Json toJson() => {
    'type': isPart ? 1 : 0,
    'componentId': componentId,
    'description': description,
    'quantity': quantity,
    'unitPrice': unitPrice,
    'partCondition': isPart ? condition : null,
  };
}

/// "2" or "1.5".
String quantityText(double quantity) => quantity == quantity.roundToDouble()
    ? quantity.toStringAsFixed(0)
    : '$quantity';

/// Builds a quote from labour and parts. Starts from the last one, because a
/// new quote usually adds something to it.
class QuoteEditorScreen extends StatefulWidget {
  final JobCubit cubit;
  const QuoteEditorScreen(this.cubit, {super.key});

  @override
  State<QuoteEditorScreen> createState() => _QuoteEditorScreenState();
}

class _QuoteEditorScreenState extends State<QuoteEditorScreen> {
  late final ServiceRequest _job = widget.cubit.state.job!;
  late List<_Line> _lines = [
    for (final item in _job.latestQuote?.items ?? const <QuoteItem>[])
      _Line(
        isPart: item.isPart,
        componentId: item.componentId,
        description: item.description,
        quantity: item.quantity,
        unitPrice: item.unitPrice,
        condition: item.partCondition,
      ),
  ];
  late final _note = TextEditingController(text: _job.latestQuote?.note ?? '');

  double get _total => _lines.fold(0, (sum, line) => sum + line.amount);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _edit({required bool isPart, int? index}) async {
    final line = await showSheet<_Line>(
      context,
      title: isPart ? 'Part' : 'Labour',
      builder: (_) => _LineForm(
        isPart: isPart,
        line: index == null ? null : _lines[index],
        currency: _job.currency,
      ),
    );
    if (line == null || !mounted) return;
    setState(() {
      final lines = [..._lines];
      index == null ? lines.add(line) : lines[index] = line;
      _lines = lines;
    });
  }

  Future<void> _send() async {
    await widget.cubit.act(RequestAction.sendQuote, {
      'items': [for (final line in _lines) line.toJson()],
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
    });
    if (!mounted) return;
    showGlobalSnackBar('Quote sent');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: _job.quotes.isEmpty ? 'Send a quote' : 'Send a new quote',
    bottom: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueRow('Total', money(_total, _job.currency), strong: true),
        gap(8),
        AsyncButton(
          text: 'Send to ${_job.otherName}',
          onPressed: _lines.isEmpty ? null : _send,
        ),
      ],
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        const Note(
          'The quote is the most the final price can be. If you find more work '
          'later, send a new one. The call-out fee is separate, so leave it '
          'out.',
        ),
        for (final (index, line) in _lines.indexed)
          MarketCard(
            onTap: () => _edit(isPart: line.isPart, index: index),
            child: Row(
              children: [
                IconBadge(
                  line.isPart
                      ? Icons.settings_outlined
                      : Icons.handyman_outlined,
                  size: 40,
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt.strong(line.description),
                      gap(3),
                      Muted(
                        [
                          '${quantityText(line.quantity)} × '
                              '${money(line.unitPrice, _job.currency)}',
                          if (line.isPart && line.condition != null)
                            partConditions[line.condition!],
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
                Txt.strong(money(line.amount, _job.currency)),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () =>
                      setState(() => _lines = [..._lines]..removeAt(index)),
                  icon: Icon(
                    Icons.close_rounded,
                    color: context.mutedColor,
                    size: 20.w,
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: RapidButton(
                text: 'Add labour',
                isOutline: true,
                height: 48,
                fontSize: 14.sp,
                icon: Icon(Icons.add_rounded, size: 18.w),
                onPressed: () => _edit(isPart: false),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: RapidButton(
                text: 'Add part',
                isOutline: true,
                height: 48,
                fontSize: 14.sp,
                icon: Icon(Icons.add_rounded, size: 18.w),
                onPressed: () => _edit(isPart: true),
              ),
            ),
          ],
        ),
        gap(24),
        Field(
          label: 'Note',
          optional: true,
          child: Input(
            _note,
            hint: 'e.g. I can finish the same day',
            maxLines: 4,
            maxLength: 500,
          ),
        ),
      ],
    ),
  );
}

class _LineForm extends StatefulWidget {
  final bool isPart;
  final _Line? line;
  final String currency;
  const _LineForm({
    required this.isPart,
    required this.line,
    required this.currency,
  });

  @override
  State<_LineForm> createState() => _LineFormState();
}

class _LineFormState extends State<_LineForm> {
  late String? _componentId = widget.line?.componentId;
  late int? _condition = widget.line?.condition;
  late final _description = TextEditingController(
    text: widget.line?.description ?? '',
  );
  late final _quantity = TextEditingController(
    text: quantityText(widget.line?.quantity ?? 1),
  );
  late final _price = TextEditingController(
    text: widget.line == null ? '' : quantityText(widget.line!.unitPrice),
  );

  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final part = await pickPart(context, title: 'Choose the part');
    if (part == null || !mounted) return;
    setState(() {
      _componentId = part.componentId;
      _description.text = part.name;
    });
  }

  void _done() {
    final description = _description.text.trim();
    final quantity = double.tryParse(_quantity.text) ?? 0;
    final price = double.tryParse(_price.text);
    final problem = description.isEmpty
        ? 'Describe this item.'
        : quantity <= 0
        ? 'Enter a quantity.'
        : price == null
        ? 'Enter a price.'
        : widget.isPart && _condition == null
        ? 'Say if the part is new, used or refurbished.'
        : null;
    if (problem != null) return showGlobalSnackBar(problem, isError: true);
    Navigator.pop(
      context,
      _Line(
        isPart: widget.isPart,
        componentId: _componentId,
        description: description,
        quantity: quantity,
        unitPrice: price!,
        condition: _condition,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.isPart)
        Padding(
          padding: EdgeInsets.only(bottom: 12.h),
          child: PickerField(
            value: null,
            hint: 'Choose from the parts list',
            icon: Icons.search_rounded,
            onTap: _pick,
          ),
        ),
      Field(
        label: 'Description',
        child: Input(
          _description,
          hint: widget.isPart ? 'e.g. Spark plug' : 'e.g. Replace spark plugs',
          maxLength: 200,
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Field(
              label: 'Quantity',
              child: Input.number(_quantity, decimals: true),
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            flex: 2,
            child: Field(
              label: 'Price each (${widget.currency})',
              child: Input.number(_price, decimals: true),
            ),
          ),
        ],
      ),
      if (widget.isPart)
        Field(
          label: 'Condition',
          child: ChoiceChips.indexed(
            labels: partConditions,
            value: _condition,
            onChanged: (v) => setState(() => _condition = v),
          ),
        ),
      RapidButton(text: 'Done', onPressed: _done),
    ],
  );
}
