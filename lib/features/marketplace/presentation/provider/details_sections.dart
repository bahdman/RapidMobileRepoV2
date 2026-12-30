import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../../data/models/json.dart';
import '../../data/models/provider_profile.dart';
import '../../data/models/service_request.dart';
import '../../data/models/social.dart';
import '../../data/services/file_service.dart';
import '../../data/services/location_service.dart';
import '../../marketplace_config.dart';
import '../../state/marketplace.dart';
import '../common/phone_sheet.dart';
import '../common/training_consent.dart';
import '../job/job_cards.dart' show weekDays;
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/maps.dart';
import '../widgets/ui.dart';
import 'sections.dart';

String? _orNull(TextEditingController c) =>
    c.text.trim().isEmpty ? null : c.text.trim();

class AboutSection extends StatefulWidget {
  final ProviderProfile profile;
  const AboutSection(this.profile, {super.key});

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  late final _first = TextEditingController(text: widget.profile.legalFirstName);
  late final _last = TextEditingController(text: widget.profile.legalLastName);
  late final _business = TextEditingController(
    text: widget.profile.businessName,
  );
  late final _phone = TextEditingController(text: widget.profile.phoneNumber);
  late final _bio = TextEditingController(text: widget.profile.bio);
  late final _years = TextEditingController(
    text: widget.profile.yearsOfExperience?.toString(),
  );
  late String? _face = widget.profile.facePhotoFileId;
  bool _uploading = false;

  @override
  void dispose() {
    for (final c in [_first, _last, _business, _phone, _bio, _years]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _takePhoto() async {
    final id = await pickAndUpload(
      context,
      FilePurpose.providerPhoto,
      preferFrontCamera: true,
      onUploading: () {
        if (mounted) setState(() => _uploading = true);
      },
    );
    if (!mounted) return;
    setState(() {
      _uploading = false;
      _face = id ?? _face;
    });
  }

  Future<void> _save() async {
    final typed = _phone.text.trim();
    final phone = typed.isEmpty ? null : normalisePhone(typed);
    if (typed.isNotEmpty && phone == null) {
      return showGlobalSnackBar('Enter a valid phone number.', isError: true);
    }
    final p = widget.profile;
    await saveProfile(
      context,
      changedOnly(
        {
          'legalFirstName': p.legalFirstName,
          'legalLastName': p.legalLastName,
          'businessName': p.businessName ?? '',
          'phoneNumber': p.phoneNumber,
          'facePhotoFileId': p.facePhotoFileId,
          'bio': p.bio ?? '',
          'yearsOfExperience': p.yearsOfExperience,
        },
        {
          // Leaving a field out keeps it. Only these two can be cleared.
          'legalFirstName': _orNull(_first) ?? p.legalFirstName,
          'legalLastName': _orNull(_last) ?? p.legalLastName,
          'businessName': _business.text.trim(),
          'phoneNumber': phone ?? p.phoneNumber,
          'facePhotoFileId': _face,
          'bio': _bio.text.trim(),
          'yearsOfExperience':
              int.tryParse(_years.text) ?? p.yearsOfExperience,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.about.title,
    bottom: AsyncButton(
      text: 'Save',
      onPressed: widget.profile.canEdit && !_uploading ? _save : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        EditNotice(widget.profile, isReviewed: true),
        Center(
          child: GestureDetector(
            onTap: _uploading || !widget.profile.canEdit ? null : _takePhoto,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Face(_face, size: 112),
                if (_uploading) const CircularProgressIndicator(),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 18.w,
                    backgroundColor: AppColors.primary,
                    child: Icon(
                      Icons.photo_camera_rounded,
                      color: Colors.white,
                      size: 18.w,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        gap(8),
        const Muted(
          'A clear photo of your face. Customers use it to recognise you.',
          align: TextAlign.center,
        ),
        gap(24),
        Field(
          label: 'Legal first name',
          hint: 'As written on your ID. Customers see only your first name.',
          child: Input(
            _first,
            maxLength: 100,
            capitalization: TextCapitalization.words,
          ),
        ),
        Field(
          label: 'Legal last name',
          child: Input(
            _last,
            maxLength: 100,
            capitalization: TextCapitalization.words,
          ),
        ),
        Field(
          label: 'Phone number',
          hint: 'A customer gets it only while you have a job together.',
          child: PhoneInput(_phone),
        ),
        Field(
          label: 'Business name',
          optional: true,
          child: Input(
            _business,
            maxLength: 150,
            capitalization: TextCapitalization.words,
          ),
        ),
        Field(
          label: 'Years of experience',
          optional: true,
          child: Input.number(_years, maxLength: 2),
        ),
        Field(
          label: 'About your work',
          optional: true,
          child: Input(
            _bio,
            hint: 'e.g. Toyota and Honda specialist',
            maxLines: 5,
            maxLength: 500,
          ),
        ),
      ],
    ),
  );
}

class WorkSection extends StatefulWidget {
  final ProviderProfile profile;
  const WorkSection(this.profile, {super.key});

  @override
  State<WorkSection> createState() => _WorkSectionState();
}

class _WorkSectionState extends State<WorkSection> {
  late int? _mode = widget.profile.workMode;
  late double _radius = (widget.profile.serviceRadiusKm ?? 15).toDouble();
  late final _fee = TextEditingController(
    text: widget.profile.callOutFee?.toStringAsFixed(0),
  );
  late final _address = TextEditingController(text: widget.profile.addressLine);
  late final _city = TextEditingController(text: widget.profile.city);
  late final _state = TextEditingController(text: widget.profile.state);
  late String _country = widget.profile.countryCode ?? 'NG';
  late PickedPlace? _place = widget.profile.latitude == null
      ? null
      : PickedPlace(
          widget.profile.latitude!,
          widget.profile.longitude!,
          AddressParts(
            street: widget.profile.addressLine,
            city: widget.profile.city,
          ),
        );
  bool _moved = false;

  bool get _travels => _mode == 1 || _mode == 2;

  @override
  void dispose() {
    for (final c in [_fee, _address, _city, _state]) {
      c.dispose();
    }
    super.dispose();
  }

  void _usePlace(PickedPlace place) => setState(() {
    _place = place;
    _moved = true;
    final parts = place.address;
    if (parts == null) return;
    // What the user typed is better than what the phone guesses
    if (_address.text.trim().isEmpty) _address.text = parts.street ?? '';
    if (_city.text.trim().isEmpty) _city.text = parts.city ?? '';
    if (_state.text.trim().isEmpty) _state.text = parts.state ?? '';
    _country = parts.countryCode ?? _country;
  });

  Future<void> _save() async {
    if (_mode == null) {
      return showGlobalSnackBar('Choose where you work.', isError: true);
    }
    final p = widget.profile;
    final place = _place;
    final changes = changedOnly(
      {
        'workMode': p.workMode,
        'serviceRadiusKm': p.serviceRadiusKm,
        'callOutFee': p.callOutFee,
        'currency': p.currency,
        'addressLine': p.addressLine,
        'city': p.city,
        'state': p.state,
        'countryCode': p.countryCode,
      },
      {
        'workMode': _mode,
        if (_travels) ...{
          'serviceRadiusKm': _radius.round(),
          'callOutFee': double.tryParse(_fee.text) ?? 0,
          'currency': p.currency ?? 'NGN',
        },
        'addressLine': _orNull(_address) ?? p.addressLine,
        'city': _orNull(_city) ?? p.city,
        'state': _orNull(_state) ?? p.state,
        'countryCode': _country,
      },
    );
    if (place != null && (_moved || p.latitude == null)) {
      changes
        ..['latitude'] = place.latitude
        ..['longitude'] = place.longitude
        ..['timeZone'] = (await FlutterTimezone.getLocalTimezone()).identifier;
    }
    if (mounted) await saveProfile(context, changes);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.work.title,
    bottom: AsyncButton(
      text: 'Save',
      onPressed: widget.profile.canEdit ? _save : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        EditNotice(widget.profile, isReviewed: true),
        const Txt.strong('Where do you work?'),
        gap(8),
        for (final (index, icon) in const [
          Icons.garage_outlined,
          Icons.navigation_outlined,
          Icons.swap_horiz_rounded,
        ].indexed)
          ChoiceTile(
            icon: icon,
            title: workModes[index],
            selected: _mode == index,
            onTap: () => setState(() => _mode = index),
          ),
        gap(10),
        if (_travels) ...[
          Field(
            label: 'How far do you travel?  ${_radius.round()} km',
            child: Slider(
              value: _radius.clamp(1, 50),
              min: 1,
              max: 50,
              divisions: 49,
              label: '${_radius.round()} km',
              onChanged: (v) => setState(() => _radius = v),
            ),
          ),
          Field(
            label: 'Call-out fee',
            hint:
                'What a customer owes you once you arrive, even without a '
                'repair. Use 0 for none.',
            child: Input.number(
              _fee,
              suffix: widget.profile.currency ?? 'NGN',
              maxLength: 9,
            ),
          ),
        ],
        Field(
          label: 'Position',
          hint: _travels && _mode == 1
              ? 'Where you usually start from.'
              : 'Stand at your workshop and use GPS, or move the pin.',
          child: PlacePicker(value: _place, onChanged: _usePlace),
        ),
        Field(
          label: 'Address',
          hint: 'Customers see it only after you accept their job.',
          child: Input(
            _address,
            hint: 'e.g. 1 Allen Avenue',
            maxLength: 250,
            capitalization: TextCapitalization.words,
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Field(
                label: 'City',
                child: Input(
                  _city,
                  hint: 'e.g. Ikeja',
                  capitalization: TextCapitalization.words,
                ),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Field(
                label: 'State',
                child: Input(
                  _state,
                  hint: 'e.g. Lagos',
                  capitalization: TextCapitalization.words,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class HoursSection extends StatefulWidget {
  final ProviderProfile profile;
  const HoursSection(this.profile, {super.key});

  @override
  State<HoursSection> createState() => _HoursSectionState();
}

class _HoursSectionState extends State<HoursSection> {
  late Map<int, WorkingHours> _days = {
    for (final hours in widget.profile.workingHours) hours.day: hours,
  };

  static String _json(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}:00';

  static TimeOfDay _time(String value) => TimeOfDay(
    hour: int.tryParse(value.split(':').first) ?? 8,
    minute: int.tryParse(value.split(':').elementAtOrNull(1) ?? '') ?? 0,
  );

  void _toggle(int day, bool isOpen) => setState(() {
    final days = {..._days};
    if (isOpen) {
      // Most days are alike, so start from one that was set
      final like = _days.values.firstOrNull;
      days[day] = WorkingHours(
        day,
        like?.opensAt ?? '08:00:00',
        like?.closesAt ?? '18:00:00',
      );
    } else {
      days.remove(day);
    }
    _days = days;
  });

  Future<void> _pick(int day, bool opens) async {
    final hours = _days[day]!;
    final picked = await showTimePicker(
      context: context,
      initialTime: _time(opens ? hours.opensAt : hours.closesAt),
      helpText: opens ? 'Opens at' : 'Closes at',
    );
    if (picked == null || !mounted) return;
    final next = opens
        ? WorkingHours(day, _json(picked), hours.closesAt)
        : WorkingHours(day, hours.opensAt, _json(picked));
    if (next.opensAt.compareTo(next.closesAt) >= 0) {
      return showGlobalSnackBar(
        'The closing time has to be after the opening time.',
        isError: true,
      );
    }
    setState(() => _days = {..._days, day: next});
  }

  Future<void> _save() async {
    final market = context.read<Marketplace>();
    final profile = await market.providers.setWorkingHours(
      _days.values.toList()..sort((a, b) => a.day.compareTo(b.day)),
    );
    market.provider.show(profile);
    showGlobalSnackBar('Saved');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.hours.title,
    bottom: AsyncButton(
      text: 'Save',
      onPressed: widget.profile.canEdit ? _save : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        EditNotice(widget.profile),
        const Muted('Customers see these once you accept their job.', size: 14),
        gap(12),
        for (final day in const [1, 2, 3, 4, 5, 6, 0])
          MarketCard(
            padding: EdgeInsets.fromLTRB(16.w, 6.h, 8.w, 6.h),
            child: Row(
              children: [
                Expanded(child: Txt.strong(weekDays[day])),
                if (_days[day] case final hours?) ...[
                  _timeButton(clockText(hours.opensAt), () => _pick(day, true)),
                  const Muted('–'),
                  _timeButton(
                    clockText(hours.closesAt),
                    () => _pick(day, false),
                  ),
                ] else
                  const Muted('Closed'),
                SizedBox(width: 6.w),
                Switch(
                  value: _days.containsKey(day),
                  onChanged: (isOpen) => _toggle(day, isOpen),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _timeButton(String text, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: Size(56.w, 40.h),
      padding: EdgeInsets.zero,
    ),
    child: Txt.strong(text, color: AppColors.primary),
  );
}

class TermsSection extends StatefulWidget {
  final ProviderProfile profile;
  const TermsSection(this.profile, {super.key});

  @override
  State<TermsSection> createState() => _TermsSectionState();
}

class _TermsSectionState extends State<TermsSection> {
  late bool _accepts = widget.profile.termsVersion != null;
  TrainingConsent? _before;
  bool? _training;

  bool get _hasAccepted =>
      widget.profile.termsVersion == MarketplaceConfig.providerTermsVersion;

  @override
  void initState() {
    super.initState();
    _loadConsent();
  }

  Future<void> _loadConsent() async {
    try {
      final consent = await context.read<Marketplace>().preferences.consent(
        Actor.provider,
      );
      if (!mounted) return;
      setState(() {
        _before = consent;
        _training ??= consent?.granted;
      });
    } catch (_) {
      // They can still answer
    }
  }

  Future<void> _save() async {
    final market = context.read<Marketplace>();
    if (_training != _before?.granted) {
      await market.preferences.setConsent(Actor.provider, _training!);
    }
    if (!_hasAccepted) {
      final Json changes = {
        'acceptedTermsVersion': MarketplaceConfig.providerTermsVersion,
      };
      market.provider.show((await market.providers.update(changes)).profile);
    } else {
      await market.provider.load();
    }
    showGlobalSnackBar('Saved');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: ProviderSection.terms.title,
    bottom: AsyncButton(
      text: 'Save',
      onPressed: _accepts && _training != null ? _save : null,
    ),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        const Txt.title('Provider terms'),
        gap(8),
        for (final rule in const [
          'My details and documents are real and belong to me.',
          'I send a quote before I start, and never charge more than the '
              'accepted quote.',
          'I ask for the arrival code only when I am with the customer.',
          "I use a customer's contact details only for their job.",
          'RAPID does not handle payments between me and the customer, and can '
              'suspend my profile when these terms are broken.',
        ])
          Padding(
            padding: EdgeInsets.symmetric(vertical: 4.h),
            child: Txt('•  $rule', height: 1.4),
          ),
        if (MarketplaceConfig.providerTermsUrl.isNotEmpty)
          TextButton(
            onPressed: () => openLink(MarketplaceConfig.providerTermsUrl),
            child: const Text('Read the full terms'),
          ),
        gap(12),
        ConsentCheckbox(
          value: _accepts,
          label: 'I accept the provider terms',
          onChanged: (value) {
            if (!_hasAccepted) setState(() => _accepts = value);
          },
        ),
        gap(16),
        const Txt.title(consentTitle),
        gap(8),
        const Muted(consentText, size: 14.5),
        gap(12),
        ChoiceChips<bool>(
          options: const {true: 'Yes, I agree', false: 'No, thanks'},
          value: _training,
          onChanged: (value) => setState(() => _training = value),
        ),
        gap(8),
        const Muted('We need an answer, but no is fine.'),
        if (_before?.granted == true && _training == false) ...[
          gap(12),
          const Note(consentWithdrawalText),
        ],
      ],
    ),
  );
}
