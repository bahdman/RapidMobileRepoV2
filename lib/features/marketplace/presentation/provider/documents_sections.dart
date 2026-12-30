import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/issue.dart' show proofTypes;
import '../../data/models/json.dart';
import '../../data/models/provider_profile.dart';
import '../../data/models/service_request.dart';
import '../../data/services/file_service.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'sections.dart';

Future<DateTime?> _pickDay(
  BuildContext context, {
  required DateTime? initial,
  required bool isPast,
}) {
  final now = DateTime.now();
  final first = isPast ? DateTime(1950) : now;
  final last = isPast ? now : DateTime(now.year + 30);
  final isInRange =
      initial != null && !initial.isBefore(first) && !initial.isAfter(last);
  return showDatePicker(
    context: context,
    firstDate: first,
    lastDate: last,
    initialDate: isInRange ? initial : now,
  );
}

class IdentitySection extends StatefulWidget {
  final ProviderProfile profile;
  const IdentitySection(this.profile, {super.key});

  @override
  State<IdentitySection> createState() => _IdentitySectionState();
}

class _IdentitySectionState extends State<IdentitySection> {
  late final IdentityDocument? _old = widget.profile.identityDocument;
  late int? _type = _old?.type;
  late String? _front = _old?.frontFileId;
  late String? _back = _old?.backFileId;
  late DateTime? _expiresOn = _old?.expiresOn;

  /// A passport and a driver's licence always run out.
  bool get _needsExpiry => _type == 1 || _type == 2;

  Future<void> _save() async {
    final problem = _type == null
        ? 'Choose the kind of ID.'
        : _front == null
        ? 'Add a photo of the front.'
        : _needsExpiry && _expiresOn == null
        ? 'Enter the date it expires.'
        : null;
    if (problem != null) return showGlobalSnackBar(problem, isError: true);
    final Json document = {
      'type': _type,
      'countryCode': _old?.countryCode ?? widget.profile.countryCode ?? 'NG',
      'frontFileId': _front,
      'backFileId': _back,
      'expiresOn': _expiresOn == null ? null : dayToJson(_expiresOn!),
    };
    final providers = context.read<Marketplace>().providers;
    await finishSaving(context, () => providers.setIdentity(document));
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.identity.title,
    bottom: AsyncButton(
      text: 'Save',
      onPressed: widget.profile.canEdit ? _save : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        EditNotice(widget.profile, isReviewed: true),
        const Muted(
          'Only RAPID sees your ID, to check who you are. Customers never do.',
          size: 14,
        ),
        gap(20),
        Field(
          label: 'Kind of ID',
          child: ChoiceChips.indexed(
            labels: identityDocumentTypes,
            value: _type,
            onChanged: (v) => setState(() => _type = v),
          ),
        ),
        Field(
          label: 'Front',
          child: DocumentPicker(
            fileId: _front,
            label: 'Add the front',
            purpose: FilePurpose.identity,
            onChanged: (id) => setState(() => _front = id),
          ),
        ),
        Field(
          label: 'Back',
          optional: true,
          child: DocumentPicker(
            fileId: _back,
            label: 'Add the back',
            purpose: FilePurpose.identity,
            onChanged: (id) => setState(() => _back = id),
          ),
        ),
        Field(
          label: 'Expires on',
          optional: !_needsExpiry,
          child: PickerField(
            value: _expiresOn == null ? null : dateText(_expiresOn),
            hint: 'Choose a date',
            icon: Icons.calendar_today_rounded,
            onClear: () => setState(() => _expiresOn = null),
            onTap: () async {
              final day = await _pickDay(
                context,
                initial: _expiresOn,
                isPast: false,
              );
              if (day != null && mounted) setState(() => _expiresOn = day);
            },
          ),
        ),
      ],
    ),
  );
}

class PhotosSection extends StatefulWidget {
  final ProviderProfile profile;
  const PhotosSection(this.profile, {super.key});

  @override
  State<PhotosSection> createState() => _PhotosSectionState();
}

class _PhotosSectionState extends State<PhotosSection> {
  static const _max = 10;
  late final List<List<String>> _photos = [
    for (var type = 0; type < providerPhotoTypes.length; type++)
      [
        for (final photo in widget.profile.photos)
          if (photo.type == type) photo.fileId,
      ],
  ];

  int get _count => _photos.fold(0, (sum, list) => sum + list.length);

  Future<void> _save() async {
    final market = context.read<Marketplace>();
    // Replaces the whole list, so this holds the old ones as well
    final profile = await market.providers.setPhotos([
      for (final (type, files) in _photos.indexed)
        for (final id in files) ProviderPhoto(id, type),
    ]);
    market.provider.show(profile);
    showGlobalSnackBar('Saved');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.photos.title,
    bottom: AsyncButton(
      text: 'Save',
      onPressed: widget.profile.canEdit ? _save : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        EditNotice(widget.profile),
        Muted(
          'Customers see these once you accept their job. $_count of $_max '
          'added.',
          size: 14,
        ),
        gap(16),
        for (final (type, label) in providerPhotoTypes.indexed)
          Field(
            label: label,
            child: PhotoPicker(
              fileIds: _photos[type],
              purpose: FilePurpose.providerPhoto,
              max: _photos[type].length + _max - _count,
              onChanged: (files) => setState(() => _photos[type] = files),
            ),
          ),
      ],
    ),
  );
}

class ServicesSection extends StatelessWidget {
  final ProviderProfile profile;
  const ServicesSection(this.profile, {super.key});

  Future<void> _add(BuildContext context) async {
    final catalogue = context.read<Marketplace>().catalogue;
    final has = profile.services.map((s) => s.categoryId).toSet();
    final item = await pickNamedItem(
      context,
      title: 'What do you do?',
      canSearch: false,
      load: (_, skip) async => skip > 0
          ? const []
          : [
              for (final category in await catalogue.categories())
                if (!has.contains(category.id))
                  NamedItem(category.id, category.name),
            ],
    );
    if (item == null || !context.mounted) return;
    await openPage<void>(
      context,
      _ProofScreen(name: item.name, categoryId: item.id),
    );
  }

  Future<void> _change(BuildContext context, ProviderService service) async {
    if (service.status == ReviewStatus.approved) {
      final sure = await confirm(
        context,
        title: 'Change the proof?',
        text:
            'Customers cannot find you for ${service.name} until RAPID has '
            'checked the new proof.',
        yes: 'Change it',
      );
      if (!sure || !context.mounted) return;
    }
    await openPage<void>(
      context,
      _ProofScreen(name: service.name, service: service),
    );
  }

  Future<void> _remove(BuildContext context, ProviderService service) async {
    final market = context.read<Marketplace>();
    final sure = await confirm(
      context,
      title: 'Remove ${service.name}?',
      text: 'You no longer get these jobs. To add it again you need proof.',
      yes: 'Remove',
      danger: true,
    );
    if (!sure) return;
    try {
      market.provider.show(await market.providers.removeService(service.id));
    } catch (e) {
      showGlobalSnackBar(errorText(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.services.title,
    bottom: RapidButton(
      text: 'Add a service',
      onPressed: profile.canEdit ? () => _add(context) : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        EditNotice(profile),
        if (profile.services.isEmpty)
          const EmptyView(
            icon: Icons.build_outlined,
            title: 'Add what you do',
            text: 'Each service needs a certificate, trade test or letter.',
          ),
        for (final service in profile.services)
          MarketCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Txt.strong(service.name, size: 16)),
                    SizedBox(width: 8.w),
                    switch (service.status) {
                      ReviewStatus.waiting => const Pill(
                        'To be checked',
                        color: Tone.warn,
                      ),
                      ReviewStatus.approved => const Pill(
                        'Approved',
                        color: Tone.good,
                      ),
                      ReviewStatus.rejected => const Pill(
                        'Not approved',
                        color: Tone.bad,
                      ),
                    },
                  ],
                ),
                gap(4),
                Muted(
                  service.proofs
                      .map(
                        (p) => [
                          labelAt(proofTypes, p.type),
                          p.issuedBy,
                        ].nonNulls.join(', '),
                      )
                      .join('\n'),
                ),
                if (service.reason != null) ...[
                  gap(8),
                  Txt(service.reason!, size: 14, color: Tone.bad),
                ],
                if (profile.canEdit)
                  Padding(
                    padding: EdgeInsets.only(top: 6.h),
                    child: Row(
                      spacing: 24.w,
                      children: [
                        TextAction(
                          'Change proof',
                          onTap: () => _change(context, service),
                        ),
                        TextAction(
                          'Remove',
                          color: AppColors.tertiaryRed,
                          onTap: () => _remove(context, service),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// The proof of one service, new or already there.
class _ProofScreen extends StatefulWidget {
  final String name;
  final String? categoryId;
  final ProviderService? service;
  const _ProofScreen({required this.name, this.categoryId, this.service});

  @override
  State<_ProofScreen> createState() => _ProofScreenState();
}

class _ProofScreenState extends State<_ProofScreen> {
  late List<Proof> _proofs = [...?widget.service?.proofs];

  Future<void> _edit([int? index]) async {
    final proof = await showSheet<Proof>(
      context,
      title: index == null ? 'Add proof' : 'Change proof',
      builder: (_) => _ProofForm(index == null ? null : _proofs[index]),
    );
    if (proof == null || !mounted) return;
    setState(() {
      final proofs = [..._proofs];
      index == null ? proofs.add(proof) : proofs[index] = proof;
      _proofs = proofs;
    });
  }

  Future<void> _save() async {
    final market = context.read<Marketplace>();
    final service = widget.service;
    market.provider.show(
      service == null
          ? await market.providers.addService(widget.categoryId!, _proofs)
          : await market.providers.updateProof(service.id, _proofs),
    );
    showGlobalSnackBar('Saved');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: widget.name,
    bottom: AsyncButton(
      text: 'Save service',
      onPressed: _proofs.isEmpty ? null : _save,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        const Muted(
          'Show that you can do this work, with 1 to 5 documents. Only RAPID '
          'sees them.',
          size: 14.5,
        ),
        gap(16),
        for (final (index, proof) in _proofs.indexed)
          MarketCard(
            padding: EdgeInsets.fromLTRB(16.w, 8.h, 4.w, 8.h),
            onTap: () => _edit(index),
            child: Row(
              children: [
                const IconBadge(Icons.workspace_premium_outlined, size: 40),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt.strong(labelAt(proofTypes, proof.type) ?? 'Proof'),
                      if (proof.issuedBy != null) ...[
                        gap(3),
                        Muted(proof.issuedBy!),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () =>
                      setState(() => _proofs = [..._proofs]..removeAt(index)),
                  icon: Icon(
                    Icons.close_rounded,
                    color: context.mutedColor,
                    size: 20.w,
                  ),
                ),
              ],
            ),
          ),
        if (_proofs.length < 5)
          RapidButton(
            text: 'Add proof',
            isOutline: true,
            height: 48,
            icon: Icon(Icons.add_rounded, size: 18.w),
            onPressed: _edit,
          ),
      ],
    ),
  );
}

class _ProofForm extends StatefulWidget {
  final Proof? proof;
  const _ProofForm(this.proof);

  @override
  State<_ProofForm> createState() => _ProofFormState();
}

class _ProofFormState extends State<_ProofForm> {
  late int _type = widget.proof?.type ?? 0;
  late String? _file = widget.proof?.fileId;
  late DateTime? _issuedOn = widget.proof?.issuedOn;
  late DateTime? _expiresOn = widget.proof?.expiresOn;
  late final _issuedBy = TextEditingController(text: widget.proof?.issuedBy);

  @override
  void dispose() {
    _issuedBy.dispose();
    super.dispose();
  }

  Widget _day(
    String label,
    DateTime? value,
    bool isPast,
    ValueChanged<DateTime?> onChanged,
  ) => Field(
    label: label,
    optional: true,
    child: PickerField(
      value: value == null ? null : dateText(value),
      hint: 'Choose a date',
      icon: Icons.calendar_today_rounded,
      onClear: () => setState(() => onChanged(null)),
      onTap: () async {
        final day = await _pickDay(context, initial: value, isPast: isPast);
        if (day != null && mounted) setState(() => onChanged(day));
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Field(
        label: 'What is it?',
        child: ChoiceChips.indexed(
          labels: proofTypes,
          value: _type,
          onChanged: (v) => setState(() => _type = v),
        ),
      ),
      Field(
        label: 'Document',
        child: DocumentPicker(
          fileId: _file,
          label: 'Add a photo or PDF',
          purpose: FilePurpose.credential,
          onChanged: (id) => setState(() => _file = id),
        ),
      ),
      Field(
        label: 'Issued by',
        optional: true,
        child: Input(_issuedBy, hint: 'e.g. NABTEB', maxLength: 150),
      ),
      _day('Issued on', _issuedOn, true, (d) => _issuedOn = d),
      _day('Expires on', _expiresOn, false, (d) => _expiresOn = d),
      RapidButton(
        text: 'Done',
        onPressed: _file == null
            ? null
            : () => Navigator.pop(
                context,
                Proof(
                  type: _type,
                  fileId: _file!,
                  issuedBy: _issuedBy.text.trim().isEmpty
                      ? null
                      : _issuedBy.text.trim(),
                  issuedOn: _issuedOn,
                  expiresOn: _expiresOn,
                ),
              ),
      ),
    ],
  );
}
