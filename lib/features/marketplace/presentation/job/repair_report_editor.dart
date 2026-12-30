import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/json.dart';
import '../../data/models/service_request.dart';
import '../../data/services/file_service.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'job_cubit.dart';
import 'part_picker.dart';
import 'quote_editor.dart';

class _Work {
  final PartChoice part;
  final int action;
  final int? condition;
  const _Work(this.part, this.action, this.condition);

  Json toJson() => {
    'componentId': part.componentId,
    'otherText': part.componentId == null ? part.name : null,
    'action': action,
    'partCondition': action == 0 ? condition : null,
  };
}

/// What was wrong, what was done and what it cost. Also corrects a report.
class RepairReportEditorScreen extends StatefulWidget {
  final JobCubit cubit;
  const RepairReportEditorScreen(this.cubit, {super.key});

  @override
  State<RepairReportEditorScreen> createState() =>
      _RepairReportEditorScreenState();
}

class _RepairReportEditorScreenState extends State<RepairReportEditorScreen> {
  late final ServiceRequest _job = widget.cubit.state.job!;
  late final RepairReport? _old = _job.report;
  late final Quote? _quote = _job.acceptedQuote;

  late PartChoice? _fault = _old?.fault == null
      ? null
      : PartChoice(_old!.faultComponentId, _old.fault!);
  late List<_Work> _work = _old != null
      ? [
          for (final item in _old.items)
            _Work(
              PartChoice(item.componentId, item.name),
              item.action,
              item.partCondition,
            ),
        ]
      // Quoted parts were usually replaced
      : [
          for (final item in _quote?.items ?? const <QuoteItem>[])
            if (item.isPart)
              _Work(
                PartChoice(item.componentId, item.description),
                0,
                item.partCondition,
              ),
        ];
  late int? _verdict = _old?.decodeVerdict;
  late int _result = _old?.result ?? 0;
  late List<String> _photos = [...?_old?.photoFileIds];

  late final _labour = TextEditingController(
    text: _amount(_old?.labourAmount ?? _quote?.labourAmount),
  );
  late final _parts = TextEditingController(
    text: _amount(_old?.partsAmount ?? _quote?.partsAmount),
  );
  late final _mileage = TextEditingController(
    text: _old?.mileageKm?.toString() ?? '',
  );
  late final _warranty = TextEditingController(
    text: _old?.warrantyDays?.toString() ?? '',
  );
  late final _partDetails = TextEditingController(
    text: _old?.partDetails ?? '',
  );
  late final _notes = TextEditingController(text: _old?.notes ?? '');

  static String _amount(double? value) =>
      value == null ? '' : quantityText(value);

  @override
  void dispose() {
    for (final c in [
      _labour,
      _parts,
      _mileage,
      _warranty,
      _partDetails,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addWork([int? index]) async {
    final old = index == null ? null : _work[index];
    final part =
        old?.part ?? await pickPart(context, title: 'What did you work on?');
    if (part == null || !mounted) return;
    final item = await showSheet<_Work>(
      context,
      title: part.name,
      builder: (_) => _WorkForm(part: part, old: old),
    );
    if (item == null || !mounted) return;
    setState(() {
      final work = [..._work];
      index == null ? work.add(item) : work[index] = item;
      _work = work;
    });
  }

  Future<void> _send() async {
    final labour = double.tryParse(_labour.text);
    final parts = double.tryParse(_parts.text);
    final problem = _fault == null
        ? 'Say what was wrong.'
        : _work.isEmpty
        ? 'Add at least one thing you did.'
        : labour == null || parts == null
        ? 'Enter what you charged. Use 0 for nothing.'
        : _job.problem?.decode != null && _verdict == null
        ? 'Tell us if the RAPID result was right.'
        : null;
    if (problem != null) return showGlobalSnackBar(problem, isError: true);
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final fault = _fault!;
    await widget.cubit.act(RequestAction.submitRepairReport, {
      'faultComponentId': fault.componentId,
      'faultText': fault.componentId == null ? fault.name : null,
      'items': [for (final item in _work) item.toJson()],
      'decodeVerdict': _verdict,
      'labourAmount': labour,
      'partsAmount': parts,
      'result': _result,
      'mileageKm': int.tryParse(_mileage.text),
      'warrantyDays': int.tryParse(_warranty.text),
      'partDetails': text(_partDetails),
      'notes': text(_notes),
      'photoFileIds': _photos,
    });
    if (!mounted) return;
    showGlobalSnackBar('Report sent');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final decode = _job.problem?.decode;
    return MarketScaffold(
      title: _old == null ? 'Repair report' : 'Correct the report',
      bottom: AsyncButton(text: 'Send report', onPressed: _send),
      body: ListView(
        padding: EdgeInsets.all(20.w),
        children: [
          Field(
            label: 'What was wrong?',
            child: PickerField(
              value: _fault?.name,
              hint: 'Choose the part that failed',
              icon: Icons.search_rounded,
              onTap: () async {
                final part = await pickPart(context, title: 'What was wrong?');
                if (part != null && mounted) setState(() => _fault = part);
              },
            ),
          ),
          Field(
            label: 'What did you do?',
            child: Column(
              children: [
                for (final (index, item) in _work.indexed)
                  MarketCard(
                    onTap: () => _addWork(index),
                    padding: EdgeInsets.fromLTRB(16.w, 8.h, 4.w, 8.h),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Txt.strong(item.part.name),
                              gap(3),
                              Muted(
                                [
                                  repairActions[item.action],
                                  if (item.action == 0 &&
                                      item.condition != null)
                                    partConditions[item.condition!],
                                ].join(' · '),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          onPressed: () => setState(
                            () => _work = [..._work]..removeAt(index),
                          ),
                          icon: Icon(
                            Icons.close_rounded,
                            color: context.mutedColor,
                            size: 20.w,
                          ),
                        ),
                      ],
                    ),
                  ),
                RapidButton(
                  text: 'Add work',
                  isOutline: true,
                  height: 48,
                  icon: Icon(Icons.add_rounded, size: 18.w),
                  onPressed: _addWork,
                ),
              ],
            ),
          ),
          Field(
            label: 'Result',
            child: ChoiceChips.indexed(
              labels: repairResults,
              value: _result,
              onChanged: (v) => setState(() => _result = v),
            ),
          ),
          if (decode != null)
            Field(
              label: 'Was the RAPID result for ${decode.code} right?',
              hint: decode.possibleCauses.isEmpty
                  ? null
                  : 'It suggested: ${decode.possibleCauses.take(3).join(', ')}',
              child: ChoiceChips.indexed(
                labels: const ['Right', 'Partly right', 'Wrong'],
                value: _verdict,
                onChanged: (v) => setState(() => _verdict = v),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Field(
                  label: 'Labour (${_job.currency})',
                  child: Input.number(_labour, decimals: true),
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Field(
                  label: 'Parts (${_job.currency})',
                  child: Input.number(_parts, decimals: true),
                ),
              ),
            ],
          ),
          if (_quote != null)
            Note(
              'The accepted quote is '
              '${money(_quote.totalAmount, _quote.currency)}. You cannot charge '
              'more than that.',
            ),
          Field(
            label: 'Mileage',
            optional: true,
            child: Input.number(_mileage, suffix: 'km', maxLength: 7),
          ),
          Field(
            label: 'Warranty',
            optional: true,
            child: Input.number(_warranty, suffix: 'days', maxLength: 4),
          ),
          Field(
            label: 'Part details',
            optional: true,
            child: Input(_partDetails, hint: 'e.g. NGK', maxLength: 200),
          ),
          Field(
            label: 'Notes for the customer',
            optional: true,
            child: Input(_notes, maxLines: 5, maxLength: 1000),
          ),
          Field(
            label: 'Photos',
            optional: true,
            child: PhotoPicker(
              fileIds: _photos,
              purpose: FilePurpose.repair,
              onChanged: (photos) => setState(() => _photos = photos),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkForm extends StatefulWidget {
  final PartChoice part;
  final _Work? old;
  const _WorkForm({required this.part, required this.old});

  @override
  State<_WorkForm> createState() => _WorkFormState();
}

class _WorkFormState extends State<_WorkForm> {
  late int? _action = widget.old?.action;
  late int? _condition = widget.old?.condition;

  @override
  Widget build(BuildContext context) {
    final needsCondition = _action == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Field(
          label: 'What did you do to it?',
          child: ChoiceChips.indexed(
            labels: repairActions,
            value: _action,
            onChanged: (v) => setState(() => _action = v),
          ),
        ),
        if (needsCondition)
          Field(
            label: 'The part you put in was',
            child: ChoiceChips.indexed(
              labels: partConditions,
              value: _condition,
              onChanged: (v) => setState(() => _condition = v),
            ),
          ),
        RapidButton(
          text: 'Done',
          onPressed: _action == null || (needsCondition && _condition == null)
              ? null
              : () => Navigator.pop(
                  context,
                  _Work(widget.part, _action!, _condition),
                ),
        ),
      ],
    );
  }
}
