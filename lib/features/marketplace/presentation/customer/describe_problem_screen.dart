import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/issue.dart';
import '../../data/models/json.dart';
import '../../data/models/service_request.dart';
import '../../data/services/file_service.dart';
import '../../data/services/location_service.dart';
import '../../state/marketplace.dart';
import '../widgets/files.dart';
import '../widgets/forms.dart';
import '../widgets/maps.dart';
import '../widgets/ui.dart';
import 'vehicles_screen.dart';

/// What is already known when the user starts.
class DescribeArgs {
  final String? vehicleId;

  // From a fault code lookup
  final String? faultCode;
  final String? decodeResultId;
  final CategorySuggestion? suggestion;

  /// Edits this problem instead of starting a new one.
  final Issue? issue;
  final int startStep;

  const DescribeArgs({
    this.vehicleId,
    this.faultCode,
    this.decodeResultId,
    this.suggestion,
    this.issue,
    this.startStep = 0,
  });
}

/// Four short steps: the problem, who can help, where and when, and photos.
class DescribeProblemScreen extends StatefulWidget {
  final DescribeArgs args;
  const DescribeProblemScreen({super.key, this.args = const DescribeArgs()});

  @override
  State<DescribeProblemScreen> createState() => _DescribeProblemScreenState();
}

class _DescribeProblemScreenState extends State<DescribeProblemScreen> {
  static const _titles = [
    "What's wrong?",
    'Who can help?',
    'Where and when?',
    'Photos',
  ];

  late final Marketplace _market = context.read<Marketplace>();
  late int _step = widget.args.startStep;

  final _description = TextEditingController();
  final _code = TextEditingController();
  final _landmark = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();

  List<Vehicle> _vehicles = [];
  List<CommonProblem> _problems = [];
  List<ServiceCategory> _categories = [];
  String? _catalogueError;

  String? _vehicleId;
  String? _commonProblemId;
  List<String> _codes = [];

  String? _categoryId;
  CategorySuggestion? _suggestion;
  bool _suggesting = false;

  /// What the last suggestion was for, so that it is not asked for twice.
  String? _suggestedFor;

  int _serviceMode = 0;
  bool _isNow = true;
  DateTime? _preferredAt;
  int? _canDrive;
  PickedPlace? _place;
  String _countryCode = 'NG';
  List<String> _photos = [];
  bool _shareDecode = false;

  Issue? get _issue => widget.args.issue;
  String? get _decodeResultId =>
      _issue?.decodeResultId ?? widget.args.decodeResultId;

  @override
  void initState() {
    super.initState();
    final args = widget.args;
    _vehicleId = args.vehicleId;
    if (args.faultCode != null) _codes = [args.faultCode!];
    if (args.suggestion != null) {
      _suggestion = args.suggestion;
      _categoryId = args.suggestion!.categoryId;
      _suggestedFor = _suggestionKey;
    }
    final issue = _issue;
    if (issue != null) _fill(issue);
    _loadCatalogue();
    _loadVehicles();
  }

  void _fill(Issue issue) {
    _vehicleId = issue.vehicleId;
    _commonProblemId = issue.commonProblemId;
    _codes = [...issue.faultCodes];
    _description.text = issue.description ?? '';
    _categoryId = issue.categoryId;
    _suggestedFor = _suggestionKey;
    _serviceMode = issue.serviceMode;
    _isNow = issue.isNow;
    _preferredAt = issue.preferredAt;
    _canDrive = issue.canDrive;
    _place = PickedPlace(
      issue.latitude,
      issue.longitude,
      AddressParts(city: issue.city, state: issue.state),
    );
    _landmark.text = issue.addressText ?? '';
    _city.text = issue.city ?? '';
    _state.text = issue.state ?? '';
    if (issue.countryCode.isNotEmpty) _countryCode = issue.countryCode;
    _photos = [...issue.photoFileIds];
    _shareDecode = issue.shareDecode;
  }

  @override
  void dispose() {
    for (final c in [_description, _code, _landmark, _city, _state]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCatalogue() async {
    setState(() => _catalogueError = null);
    try {
      final categories = await _market.catalogue.categories();
      if (mounted) setState(() => _categories = categories);
    } catch (e) {
      if (mounted) setState(() => _catalogueError = errorText(e));
    }
    try {
      final problems = await _market.catalogue.commonProblems();
      if (mounted) setState(() => _problems = problems);
    } catch (_) {
      // The user can describe it instead
    }
  }

  Future<void> _loadVehicles() async {
    try {
      final vehicles = await _market.vehicles.all();
      if (!mounted) return;
      setState(() {
        _vehicles = vehicles;
        if (vehicles.length == 1 && _issue == null) {
          _vehicleId ??= vehicles.single.id;
        }
      });
    } catch (_) {
      // A vehicle is optional
    }
  }

  // ── Step 1 ────────────────────────────────────────────────────────────────

  String get _suggestionKey => '${_codes.join(',')}|${_description.text.trim()}';

  void _chooseProblem(CommonProblem problem) {
    setState(() {
      if (_commonProblemId == problem.id) {
        _commonProblemId = null;
      } else {
        _commonProblemId = problem.id;
        if (problem.categoryId.isNotEmpty) _categoryId = problem.categoryId;
      }
    });
  }

  void _addCode() {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) return;
    if (!RegExp(r'^[PBCU][0-9A-F]{4}$').hasMatch(code)) {
      showGlobalSnackBar(
        'A fault code looks like P0300: one letter and four characters.',
        isError: true,
      );
      return;
    }
    setState(() {
      if (!_codes.contains(code)) _codes = [..._codes, code];
      _code.clear();
    });
  }

  /// Runs while the category list is already on screen, so nobody has to wait.
  Future<void> _suggest() async {
    final key = _suggestionKey;
    if (key == _suggestedFor || _commonProblemId != null) return;
    final description = _description.text.trim();
    final useCode = _codes.isNotEmpty;
    if (!useCode && description.length < 10) return;
    _suggestedFor = key;
    final before = _categoryId;
    setState(() => _suggesting = true);
    try {
      final suggestion = await _market.catalogue.suggest(
        code: useCode ? _codes.first : null,
        description: useCode ? null : description,
      );
      if (!mounted || _suggestedFor != key) return;
      setState(() {
        _suggestion = suggestion;
        // Leave a choice alone that was made in the meantime
        if (suggestion != null && _categoryId == before) {
          _categoryId = suggestion.categoryId;
        }
      });
    } catch (_) {
      // The list works without it
    } finally {
      if (mounted && _suggestedFor == key) {
        setState(() => _suggesting = false);
      }
    }
  }

  // ── Moving between steps ──────────────────────────────────────────────────

  String? _stepProblem() {
    switch (_step) {
      case 0:
        final hasText = _description.text.trim().length >= 10;
        if (_commonProblemId == null && _codes.isEmpty && !hasText) {
          return 'Choose a problem, add a code, or describe it in at least 10 '
              'characters.';
        }
      case 1:
        if (_categoryId == null) return 'Choose who should help.';
      case 2:
        if (_canDrive == null) return 'Tell us if the car can be driven.';
        if (!_isNow) {
          final at = _preferredAt;
          final now = DateTime.now();
          if (at == null) return 'Choose a date and time.';
          if (at.isBefore(now.add(const Duration(hours: 1)))) {
            return 'Choose a time at least 1 hour from now.';
          }
        }
        if (_place == null) return 'Set your location first.';
    }
    return null;
  }

  Future<void> _next() async {
    FocusScope.of(context).unfocus();
    if (_step == 0 && _code.text.trim().isNotEmpty) _addCode();
    final problem = _stepProblem();
    if (problem != null) return showGlobalSnackBar(problem, isError: true);
    if (_step == 0) _suggest();
    if (_step < 3) return setState(() => _step++);
    await _submit();
  }

  void _back() {
    if (_step > widget.args.startStep || (_issue == null && _step > 0)) {
      setState(() => _step--);
    } else {
      Navigator.pop(context);
    }
  }

  Json _body() {
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    return {
      'vehicleId': _vehicleId,
      'categoryId': _categoryId,
      'suggestedCategoryId': _suggestion?.categoryId,
      if (_suggestion != null) 'suggestionSource': _suggestion!.source,
      'commonProblemId': _commonProblemId,
      'description': text(_description),
      'faultCodes': _codes,
      'decodeResultId': _decodeResultId,
      'shareDecode': _decodeResultId != null && _shareDecode,
      'serviceMode': _serviceMode,
      'timing': _isNow ? 0 : 1,
      'preferredAt': _isNow ? null : momentToJson(_preferredAt!),
      'canDrive': _canDrive,
      'latitude': _place!.latitude,
      'longitude': _place!.longitude,
      'addressText': text(_landmark),
      'countryCode': _countryCode,
      'state': text(_state),
      'city': text(_city),
      'photoFileIds': _photos,
    };
  }

  Future<void> _submit() async {
    try {
      final issue = await _market.issues.save(_body(), id: _issue?.id);
      if (!mounted) return;
      if (_issue != null) {
        Navigator.pop(context, issue);
      } else {
        // Back from the matches should not lead into the finished form
        context.pushReplacementNamed(
          AppRoutes.problem,
          pathParameters: {'id': issue.id},
        );
      }
    } catch (e) {
      final code = ApiError.from(e).code;
      if (!mounted) return;
      if (code == ApiErrorCode.issueLimitReached) {
        final open = await confirm(
          context,
          title: 'You have 3 open problems',
          text: 'Close one of them first. Your description stays here.',
          yes: 'See my problems',
          no: 'Not now',
        );
        if (open && mounted) context.goNamed(AppRoutes.repairs);
        return;
      }
      if (code == ApiErrorCode.fileInvalid) setState(() => _photos = []);
      rethrow;
    }
  }

  // ── Screens ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step <= widget.args.startStep,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: MarketScaffold(
      title: _issue == null ? 'Get help' : 'Edit problem',
      bottom: AsyncButton(
        key: ValueKey(_step),
        text: _step < 3
            ? 'Continue'
            : _issue == null
            ? 'Find providers'
            : 'Save changes',
        onPressed: _next,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20.w, 4.h, 20.w, 12.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var i = 0; i < _titles.length; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: 4.h,
                          margin: EdgeInsets.only(right: i == 3 ? 0 : 6.w),
                          decoration: BoxDecoration(
                            color: i <= _step
                                ? AppColors.primary
                                : context.lineColor,
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                        ),
                      ),
                  ],
                ),
                gap(16),
                Txt(_titles[_step], size: 24, weight: FontWeight.w700),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              key: ValueKey(_step),
              padding: EdgeInsets.fromLTRB(20.w, 4.h, 20.w, 24.h),
              children: switch (_step) {
                0 => _problemStep(),
                1 => _categoryStep(),
                2 => _placeStep(),
                _ => _photoStep(),
              },
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _problemStep() => [
    Field(
      label: 'Which vehicle?',
      hint: 'Without one we cannot estimate the price.',
      optional: true,
      child: Wrap(
        spacing: 8.w,
        runSpacing: 8.h,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChoiceChips<String>(
            options: {for (final v in _vehicles) v.id: v.displayName},
            value: _vehicleId,
            onChanged: (id) =>
                setState(() => _vehicleId = id == _vehicleId ? null : id),
          ),
          TextButton.icon(
            onPressed: () async {
              if (await editVehicle(context) && mounted) await _loadVehicles();
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a vehicle'),
          ),
        ],
      ),
    ),
    if (_problems.isNotEmpty)
      Field(
        label: 'Common problems',
        child: Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: [
            ChoiceChips<String>(
              options: {for (final p in _problems) p.id: p.name},
              value: _commonProblemId,
              onChanged: (id) =>
                  _chooseProblem(_problems.firstWhere((p) => p.id == id)),
            ),
          ],
        ),
      ),
    Field(
      label: 'Describe it in your own words',
      hint:
          "What do you see, hear or smell? Please don't include personal "
          'details, because our AI reads this.',
      child: Input(
        _description,
        hint: 'e.g. The engine shakes when I stop at a light',
        maxLines: 6,
        maxLength: 1000,
      ),
    ),
    Field(
      label: 'Fault codes',
      optional: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Input(
                  _code,
                  hint: 'e.g. P0300',
                  capitalization: TextCapitalization.characters,
                  formatters: [LengthLimitingTextInputFormatter(5)],
                ),
              ),
              SizedBox(width: 10.w),
              RapidButton(
                text: 'Add',
                width: null,
                height: 50,
                isOutline: true,
                onPressed: _addCode,
              ),
            ],
          ),
          if (_codes.isNotEmpty) ...[
            gap(10),
            Wrap(
              spacing: 8.w,
              children: [
                for (final code in _codes)
                  InputChip(
                    label: Text(code),
                    onDeleted: () => setState(
                      () => _codes = _codes.where((c) => c != code).toList(),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  ];

  List<Widget> _categoryStep() => [
    if (_suggesting)
      Note(
        'You can already choose from the list.',
        title: 'Looking for the best match…',
        icon: Icons.auto_awesome_rounded,
      )
    else if (_suggestion != null)
      Note(
        'Based on what you told us, this looks like a job for: '
        '${_suggestion!.categoryName}. Change it if that is not right.',
        icon: Icons.auto_awesome_rounded,
      ),
    if (_catalogueError != null)
      ErrorView(message: _catalogueError!, onRetry: _loadCatalogue)
    else if (_categories.isEmpty)
      for (var i = 0; i < 4; i++) const Skeleton(76),
    for (final category in _categories)
      ChoiceTile(
        title: category.name,
        subtitle: category.description,
        selected: category.id == _categoryId,
        badge: category.id == _suggestion?.categoryId ? 'Suggested' : null,
        onTap: () => setState(() => _categoryId = category.id),
      ),
  ];

  List<Widget> _placeStep() => [
    ChoiceTile(
      icon: Icons.home_repair_service_rounded,
      title: 'Come to me',
      subtitle: 'A provider travels to your car',
      selected: _serviceMode == 0,
      onTap: () => setState(() => _serviceMode = 0),
    ),
    ChoiceTile(
      icon: Icons.garage_rounded,
      title: "I'll go to the workshop",
      subtitle: 'No call-out fee',
      selected: _serviceMode == 1,
      onTap: () => setState(() => _serviceMode = 1),
    ),
    gap(8),
    Field(
      label: 'Can the car be driven?',
      child: ChoiceChips.indexed(
        labels: const ['Yes', 'No', 'Not sure'],
        value: _canDrive,
        onChanged: (v) => setState(() => _canDrive = v),
      ),
    ),
    Field(
      label: 'When?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChoiceChips<bool>(
            options: const {true: 'As soon as possible', false: 'Later'},
            value: _isNow,
            onChanged: (v) => setState(() => _isNow = v),
          ),
          if (!_isNow) ...[
            gap(10),
            PickerField(
              value: _preferredAt == null ? null : dateTimeText(_preferredAt),
              hint: 'Choose a date and time',
              icon: Icons.calendar_today_rounded,
              onTap: () async {
                final now = DateTime.now();
                final picked = await pickDateTime(
                  context,
                  first: now.add(const Duration(hours: 1, minutes: 5)),
                  last: now.add(const Duration(days: 30)),
                  initial: _preferredAt,
                );
                if (picked != null && mounted) {
                  setState(() => _preferredAt = picked);
                }
              },
            ),
          ],
        ],
      ),
    ),
    Txt.strong(_serviceMode == 0 ? 'Where is the car?' : 'Where are you?'),
    gap(2),
    const Muted(
      'Providers only see the area until one accepts.',
      size: 13,
    ),
    gap(8),
    PlacePicker(
      value: _place,
      autoLocate: _issue == null,
      onChanged: (place) => setState(() {
        _place = place;
        final address = place.address;
        if (address?.city != null) _city.text = address!.city!;
        if (address?.state != null) _state.text = address!.state!;
        if (address?.countryCode != null) _countryCode = address!.countryCode!;
      }),
    ),
    gap(8),
    Field(
      label: 'Address or landmark',
      hint: 'Many addresses are not on the map, so this really helps.',
      child: Input(
        _landmark,
        hint: 'e.g. 4 Allen Avenue, opposite the blue church',
        maxLines: 3,
        maxLength: 300,
      ),
    ),
    Row(
      children: [
        Expanded(
          child: Field(
            label: 'City',
            child: Input(_city, capitalization: TextCapitalization.words),
          ),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Field(
            label: 'State',
            child: Input(_state, capitalization: TextCapitalization.words),
          ),
        ),
      ],
    ),
  ];

  List<Widget> _photoStep() => [
    const Muted(
      'A photo of the problem, a warning light or a leak helps a provider come '
      'prepared. You can also skip this.',
      size: 14.5,
    ),
    gap(16),
    PhotoPicker(
      fileIds: _photos,
      purpose: FilePurpose.issue,
      onChanged: (photos) => setState(() => _photos = photos),
    ),
    gap(24),
    if (_decodeResultId != null)
      MarketCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Txt.strong('Share the code result'),
                  gap(2),
                  const Muted(
                    'The provider sees the code and possible causes, never the '
                    'price range.',
                  ),
                ],
              ),
            ),
            Switch(
              value: _shareDecode,
              onChanged: (v) => setState(() => _shareDecode = v),
            ),
          ],
        ),
      ),
    const SectionTitle('Your request'),
    MarketCard(
      child: Column(
        children: [
          ValueRow(
            'Vehicle',
            _vehicles
                    .where((v) => v.id == _vehicleId)
                    .firstOrNull
                    ?.displayName ??
                'Not chosen',
          ),
          ValueRow(
            'Help from',
            _categories
                    .where((c) => c.id == _categoryId)
                    .firstOrNull
                    ?.name ??
                '',
          ),
          ValueRow(
            'Where',
            _serviceMode == 0 ? 'At my place' : 'At the workshop',
          ),
          ValueRow(
            'When',
            _isNow ? 'As soon as possible' : dateTimeText(_preferredAt),
          ),
          ValueRow('Car', canDriveLabels[_canDrive ?? 2]),
        ],
      ),
    ),
  ];
}
