import 'json.dart';

const fuelTypes = ['Petrol', 'Diesel', 'Hybrid', 'Electric', 'CNG', 'LPG'];
const transmissions = ['Automatic', 'Manual', 'CVT'];

/// `0` means unknown, so it is never offered.
const vehicleSegments = {
  1: 'Car',
  2: 'Truck or commercial',
  3: 'Heavy duty',
  4: 'Hybrid or electric',
  5: 'Marine',
  6: 'Motorcycle',
};

String? labelAt(List<String> labels, int? index) =>
    index != null && index >= 0 && index < labels.length ? labels[index] : null;

class Vehicle {
  final String id;
  final String? makeId;
  final String? modelId;
  final String make;
  final String model;
  final int year;
  final int? fuelType;
  final int? transmission;
  final double? engineSizeLitres;
  final int? segment;
  final String? nickname;
  final String? colour;
  final String? plateNumber;
  final int? mileageKm;

  /// Set when the vehicle was saved with something the user should check.
  final String? warning;

  Vehicle.fromJson(Json json)
    : id = json.text('id'),
      makeId = json.str('makeId'),
      modelId = json.str('modelId'),
      make = json.text('make'),
      model = json.text('model'),
      year = json.count('year'),
      fuelType = json.integer('fuelType'),
      transmission = json.integer('transmission'),
      engineSizeLitres = json.decimal('engineSizeLitres'),
      segment = json.integer('segment'),
      nickname = json.str('nickname'),
      colour = json.str('colour'),
      plateNumber = json.str('plateNumber'),
      mileageKm = json.integer('currentMileageKm'),
      warning = json.str('warning');

  bool get mileageLooksLow => warning == 'MILEAGE_LOWER_THAN_LAST';

  /// "Toyota Corolla 2015"
  String get fullName => '$make $model $year'.trim();

  String get displayName => nickname ?? fullName;
}

/// A make, a model or a car part.
class NamedItem {
  final String id;
  final String name;

  const NamedItem(this.id, this.name);

  NamedItem.fromJson(Json json) : id = json.text('id'), name = json.text('name');
}

class ServiceCategory {
  final String id;
  final String code;
  final String name;
  final String? description;
  final int sortOrder;

  ServiceCategory.fromJson(Json json)
    : id = json.text('id'),
      code = json.text('code'),
      name = json.text('name'),
      description = json.str('description'),
      sortOrder = json.count('sortOrder');
}

class CommonProblem {
  final String id;
  final String name;
  final String categoryId;
  final int sortOrder;

  CommonProblem.fromJson(Json json)
    : id = json.text('id'),
      name = json.text('name'),
      categoryId = json.text('categoryId'),
      sortOrder = json.count('sortOrder');
}

class CategorySuggestion {
  final String categoryId;
  final String categoryName;
  final String? commonProblemId;

  /// `1` code, `2` rule, `3` AI.
  final int source;

  CategorySuggestion.fromJson(Json json)
    : categoryId = json.text('categoryId'),
      categoryName = json.text('categoryName'),
      commonProblemId = json.str('commonProblemId'),
      source = json.count('source');
}
