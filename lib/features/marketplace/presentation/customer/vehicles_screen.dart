import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/service_request.dart';
import '../../marketplace_navigation.dart';
import '../../state/marketplace.dart';
import '../common/training_consent.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'describe_problem_screen.dart';

class VehiclesScreen extends StatelessWidget {
  const VehiclesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const MarketScaffold(title: 'My vehicles', body: VehicleList());
}

/// The user's vehicles. Also a tab on the home page.
class VehicleList extends StatefulWidget {
  const VehicleList({super.key});

  @override
  State<VehicleList> createState() => _VehicleListState();
}

class _VehicleListState extends State<VehicleList> {
  List<Vehicle>? _vehicles;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final vehicles = await context.read<Marketplace>().vehicles.all();
      if (!mounted) return;
      setState(() {
        _vehicles = vehicles;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_vehicles == null) {
        setState(() => _error = errorText(e));
      } else {
        showGlobalSnackBar(errorText(e), isError: true);
      }
    }
  }

  Future<void> _edit([Vehicle? vehicle]) async {
    final changed = await editVehicle(context, vehicle: vehicle);
    if (changed && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = _vehicles;
    if (vehicles == null) {
      return _error == null
          ? const Loading()
          : ErrorView(
              message: _error!,
              onRetry: () {
                setState(() => _error = null);
                _load();
              },
            );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 32.h),
        children: [
          if (vehicles.isEmpty)
            EmptyView(
              icon: Icons.directions_car_rounded,
              title: 'Add your first vehicle',
              text:
                  'Get price estimates, and let providers know what they will '
                  'be working on.',
              action: 'Add a vehicle',
              onAction: _edit,
            )
          else ...[
            for (final vehicle in vehicles)
              _VehicleCard(vehicle, onEdit: () => _edit(vehicle)),
            if (vehicles.length < 10)
              RapidButton(
                text: 'Add a vehicle',
                isOutline: true,
                height: 50,
                icon: Icon(Icons.add_rounded, size: 20.w),
                onPressed: _edit,
              ),
          ],
        ],
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;
  final VoidCallback onEdit;
  const _VehicleCard(this.vehicle, {required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final details = [
      vehicle.plateNumber,
      labelAt(fuelTypes, vehicle.fuelType),
      labelAt(transmissions, vehicle.transmission),
      vehicle.colour,
    ].nonNulls.join(' · ');
    return MarketCard(
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                vehicle.segment == 6
                    ? Icons.two_wheeler_rounded
                    : vehicle.segment == 2 || vehicle.segment == 3
                    ? Icons.local_shipping_rounded
                    : Icons.directions_car_rounded,
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.strong(vehicle.displayName, size: 16, maxLines: 1),
                    if (vehicle.nickname != null) ...[
                      gap(3),
                      Muted(vehicle.fullName),
                    ],
                    if (details.isNotEmpty) ...[
                      gap(3),
                      Muted(details, maxLines: 2),
                    ],
                  ],
                ),
              ),
              Icon(Icons.edit_outlined, color: context.mutedColor, size: 20.w),
            ],
          ),
          gap(12),
          RapidButton(
            text: 'Get help with this car',
            height: 42,
            fontSize: 14.sp,
            backgroundColor: context.tint(AppColors.primary),
            textColor: AppColors.primary,
            onPressed: () => context.pushNamed(
              AppRoutes.describeProblem,
              extra: DescribeArgs(vehicleId: vehicle.id),
            ),
          ),
        ],
      ),
    );
  }
}

/// Adds or changes a vehicle. True when something was saved or deleted.
Future<bool> editVehicle(BuildContext context, {Vehicle? vehicle}) async {
  final changed = await openPage<bool>(context, VehicleFormScreen(vehicle));
  if (changed == true && vehicle == null && context.mounted) {
    // The moment to ask, because now there is something to agree to
    await askForTrainingConsent(context, Actor.customer);
  }
  return changed ?? false;
}

class VehicleFormScreen extends StatefulWidget {
  final Vehicle? vehicle;
  const VehicleFormScreen(this.vehicle, {super.key});

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  late Vehicle? _vehicle = widget.vehicle;
  late final Marketplace _market = context.read<Marketplace>();

  final _otherMake = TextEditingController();
  final _otherModel = TextEditingController();
  final _year = TextEditingController();
  final _engine = TextEditingController();
  final _nickname = TextEditingController();
  final _colour = TextEditingController();
  final _plate = TextEditingController();
  final _mileage = TextEditingController();

  /// The make and model are typed instead of chosen.
  bool _typed = false;
  NamedItem? _make;
  NamedItem? _model;
  int? _segment;
  int? _fuel;
  int? _transmission;

  @override
  void initState() {
    super.initState();
    _fill();
  }

  void _fill() {
    final v = _vehicle;
    if (v == null) return;
    _typed = v.makeId == null || v.modelId == null;
    if (_typed) {
      _otherMake.text = v.make;
      _otherModel.text = v.model;
      _segment = v.segment;
    } else {
      _make = NamedItem(v.makeId!, v.make);
      _model = NamedItem(v.modelId!, v.model);
    }
    _year.text = v.year == 0 ? '' : '${v.year}';
    _engine.text = v.engineSizeLitres?.toString() ?? '';
    _nickname.text = v.nickname ?? '';
    _colour.text = v.colour ?? '';
    _plate.text = v.plateNumber ?? '';
    _mileage.text = v.mileageKm?.toString() ?? '';
    _fuel = v.fuelType;
    _transmission = v.transmission;
  }

  @override
  void dispose() {
    for (final controller in [
      _otherMake,
      _otherModel,
      _year,
      _engine,
      _nickname,
      _colour,
      _plate,
      _mileage,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickMake() async {
    final make = await pickNamedItem(
      context,
      title: 'Choose the make',
      load: _market.vehicles.makes,
      notListed: 'My car is not listed',
    );
    if (make == null || !mounted) return;
    if (make.id.isEmpty) return setState(() => _typed = true);
    setState(() {
      _make = make;
      _model = null;
    });
    await _pickModel();
  }

  Future<void> _pickModel() async {
    final make = _make;
    if (make == null) return _pickMake();
    final model = await pickNamedItem(
      context,
      title: '${make.name} models',
      canSearch: false,
      load: (_, skip) => _market.vehicles.models(make.id, skip),
      notListed: 'My model is not listed',
    );
    if (model == null || !mounted) return;
    setState(() {
      if (model.id.isEmpty) {
        // Both have to be typed then
        _typed = true;
        _otherMake.text = make.name;
      } else {
        _model = model;
      }
    });
  }

  String? _problem() {
    if (_typed) {
      if (_otherMake.text.trim().isEmpty) return 'Enter the make.';
      if (_otherModel.text.trim().isEmpty) return 'Enter the model.';
      if (_segment == null) return 'Choose the kind of vehicle.';
    } else if (_make == null || _model == null) {
      return 'Choose the make and model.';
    }
    final year = int.tryParse(_year.text) ?? 0;
    final last = DateTime.now().year + 1;
    if (year < 1950 || year > last) {
      return 'Enter a year between 1950 and $last.';
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) return showGlobalSnackBar(problem, isError: true);
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    try {
      final saved = await _market.vehicles.save({
        if (_typed) ...{
          'otherMake': text(_otherMake),
          'otherModel': text(_otherModel),
          'segment': _segment,
        } else ...{
          'makeId': _make!.id,
          'modelId': _model!.id,
        },
        'year': int.parse(_year.text),
        'fuelType': _fuel,
        'transmission': _transmission,
        'engineSizeLitres': double.tryParse(_engine.text),
        'nickname': text(_nickname),
        'colour': text(_colour),
        'plateNumber': text(_plate)?.toUpperCase(),
        'currentMileageKm': int.tryParse(_mileage.text),
      }, id: _vehicle?.id);
      if (!mounted) return;
      if (saved.mileageLooksLow) {
        final fix = await confirm(
          context,
          title: 'Check the mileage',
          text:
              'It is lower than the last one you entered. We saved it, but '
              'please make sure it is right.',
          yes: 'Change it',
          no: "It's right",
        );
        if (!mounted) return;
        if (fix) return setState(() => _vehicle = saved);
      }
      showGlobalSnackBar('Vehicle saved');
      Navigator.pop(context, true);
    } catch (e) {
      final error = ApiError.from(e);
      final id = _vehicle?.id;
      if (error.statusCode != 409 || error.code != null || id == null) rethrow;
      // Changed on another phone at the same moment
      final latest = await _market.vehicles.one(id);
      if (!mounted) return;
      setState(() {
        _vehicle = latest;
        _fill();
      });
      showGlobalSnackBar(
        'This vehicle was changed elsewhere. Check it and save again.',
        isError: true,
      );
    }
  }

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: 'Delete ${_vehicle!.displayName}?',
      text: 'You can add it again later.',
      yes: 'Delete vehicle',
      danger: true,
    );
    if (!sure) return;
    await _market.vehicles.delete(_vehicle!.id);
    if (!mounted) return;
    showGlobalSnackBar('Vehicle deleted');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => MarketScaffold(
    title: _vehicle == null ? 'Add a vehicle' : 'Edit vehicle',
    bottom: AsyncButton(text: 'Save vehicle', onPressed: _save),
    body: ListView(
      padding: EdgeInsets.all(20.w),
      children: [
        if (_typed) ...[
          Field(
            label: 'Make',
            child: Input(
              _otherMake,
              hint: 'e.g. Innoson',
              capitalization: TextCapitalization.words,
            ),
          ),
          Field(
            label: 'Model',
            child: Input(
              _otherModel,
              hint: 'e.g. Caris',
              capitalization: TextCapitalization.words,
            ),
          ),
          Field(
            label: 'Kind of vehicle',
            child: ChoiceChips<int>(
              options: vehicleSegments,
              value: _segment,
              onChanged: (v) => setState(() => _segment = v),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _typed = false),
              child: const Text('Choose from the list instead'),
            ),
          ),
          gap(8),
        ] else ...[
          Field(
            label: 'Make',
            child: PickerField(
              value: _make?.name,
              hint: 'Choose the make',
              onTap: _pickMake,
            ),
          ),
          Field(
            label: 'Model',
            child: PickerField(
              value: _model?.name,
              hint: 'Choose the model',
              onTap: _pickModel,
            ),
          ),
        ],
        Field(
          label: 'Year',
          child: Input.number(_year, hint: 'e.g. 2015', maxLength: 4),
        ),
        Field(
          label: 'Fuel',
          optional: true,
          child: ChoiceChips.indexed(
            labels: fuelTypes,
            value: _fuel,
            onChanged: (v) => setState(() => _fuel = v == _fuel ? null : v),
          ),
        ),
        Field(
          label: 'Gearbox',
          optional: true,
          child: ChoiceChips.indexed(
            labels: transmissions,
            value: _transmission,
            onChanged: (v) =>
                setState(() => _transmission = v == _transmission ? null : v),
          ),
        ),
        Field(
          label: 'Plate number',
          optional: true,
          hint: 'A provider only sees it after they accept your job.',
          child: Input(
            _plate,
            hint: 'e.g. LAG 123 XY',
            capitalization: TextCapitalization.characters,
          ),
        ),
        Field(
          label: 'Mileage',
          optional: true,
          child: Input.number(_mileage, suffix: 'km', maxLength: 7),
        ),
        Field(
          label: 'Engine size',
          optional: true,
          child: Input.number(_engine, suffix: 'litres', decimals: true),
        ),
        Field(
          label: 'Colour',
          optional: true,
          child: Input(_colour, hint: 'e.g. Silver'),
        ),
        Field(
          label: 'Nickname',
          optional: true,
          child: Input(_nickname, hint: 'e.g. Daily car'),
        ),
        if (_vehicle != null)
          AsyncButton(
            text: 'Delete vehicle',
            outline: true,
            color: AppColors.tertiaryRed,
            onPressed: _delete,
          ),
      ],
    ),
  );
}
